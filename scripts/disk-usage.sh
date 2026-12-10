#!/usr/bin/env bash
# Categorized disk usage overview for Amethelune NixOS hosts.
# Usage:
#   ./scripts/disk-usage.sh [--details|-d] [--home-only] [--sudo] [--no-color]
set -euo pipefail

SHOW_DETAILS=false
HOME_ONLY=false
USE_SUDO=false
USE_COLOR=true
PASSTHROUGH_ARGS=()

if [[ ! -t 1 ]]; then
  USE_COLOR=false
fi

while [[ $# -gt 0 ]]; do
  case "$1" in
    -d|--details)
      SHOW_DETAILS=true
      PASSTHROUGH_ARGS+=("$1")
      shift
      ;;
    --home-only)
      HOME_ONLY=true
      PASSTHROUGH_ARGS+=("$1")
      shift
      ;;
    --sudo)
      USE_SUDO=true
      shift
      ;;
    --no-color)
      USE_COLOR=false
      PASSTHROUGH_ARGS+=("$1")
      shift
      ;;
    -h|--help)
      cat <<'EOF'
Usage: disk-usage.sh [OPTIONS]

Show disk usage grouped by category (Gaming, AI Models, Dev, Downloads, etc.),
sorted from largest to smallest.

Options:
  -d, --details    Show individual path breakdown under each category
  --home-only      Only scan user home categories (skip /nix/store, /var/lib, /swap)
  --sudo           Re-run with sudo to include root-only paths (ollama, docker, borg)
  --no-color       Disable ANSI colors
  -h, --help       Show this help message
EOF
      exit 0
      ;;
    *)
      echo "Unknown argument: $1" >&2
      exit 1
      ;;
  esac
done

if [[ "$USE_SUDO" == true && "$EUID" -ne 0 ]]; then
  exec sudo --preserve-env=TERM bash "$0" "${PASSTHROUGH_ARGS[@]}"
fi

# Resolve target user's home directory even when invoked via sudo
TARGET_USER="${SUDO_USER:-${USER:-$(id -un)}}"
TARGET_HOME="$(getent passwd "$TARGET_USER" 2>/dev/null | cut -d: -f6 || true)"
if [[ -z "$TARGET_HOME" ]]; then
  TARGET_HOME="$HOME"
fi

# Colors
if [[ "$USE_COLOR" == true ]]; then
  BOLD=$'\033[1m'
  DIM=$'\033[2m'
  CYAN=$'\033[36m'
  BLUE=$'\033[34m'
  GREEN=$'\033[32m'
  YELLOW=$'\033[33m'
  RED=$'\033[31m'
  MAGENTA=$'\033[35m'
  RESET=$'\033[0m'
else
  BOLD="" DIM="" CYAN="" BLUE="" GREEN="" YELLOW="" RED="" MAGENTA="" RESET=""
fi

human_bytes() {
  local bytes="$1"
  if command -v numfmt >/dev/null 2>&1; then
    numfmt --to=iec-i --suffix=B --format="%.1f" "$bytes" 2>/dev/null || echo "${bytes}B"
  else
    awk -v b="$bytes" 'BEGIN {
      split("B KiB MiB GiB TiB", u, " ")
      i = 1
      while (b >= 1024 && i < 5) { b /= 1024; i++ }
      printf "%.1f%s", b, u[i]
    }'
  fi
}

draw_bar() {
  local pct="$1"
  local width="${2:-22}"
  local filled=$(( (pct * width + 50) / 100 ))
  (( filled > width )) && filled=$width
  (( filled < 0 )) && filled=0
  local empty=$(( width - filled ))
  local bar=""
  local i
  for (( i = 0; i < filled; i++ )); do bar+="█"; done
  for (( i = 0; i < empty; i++ )); do bar+="░"; done
  printf '%s' "$bar"
}

# Detect primary persistent filesystem (/persist on impermanence hosts, else /)
DISK_TARGET="/"
if [[ -d /persist ]] && ! df -T /persist 2>/dev/null | awk 'NR==2 {exit ($2=="tmpfs"?0:1)}'; then
  DISK_TARGET="/persist"
fi

read -r FS_DEV FS_TOTAL FS_USED FS_AVAIL FS_PCT <<< "$(
  df -B1 --output=source,size,used,avail,pcent "$DISK_TARGET" 2>/dev/null | awk 'NR==2 { gsub(/%/, "", $5); print $1, $2, $3, $4, $5 }'
)"

# Track visited realpaths so we never double-count
declare -A SEEN_PATHS=()
declare -A CAT_BYTES=()
declare -A CAT_DETAILS=()
declare -A CAT_PARTIAL=()
SKIPPED_SUDO=()
CATEGORIES=()

register_category() {
  local cat="$1"
  CATEGORIES+=("$cat")
  CAT_BYTES["$cat"]=0
  CAT_DETAILS["$cat"]=""
  CAT_PARTIAL["$cat"]=0
}

# Measure a path and add to a category.
# Optional extra arguments are passed as --exclude=<pattern> to du.
add_path() {
  local cat="$1"
  local raw_path="$2"
  shift 2
  local excludes=("$@")

  # Check existence or restricted symlink (e.g. /var/lib/ollama -> private/ollama)
  if [[ ! -e "$raw_path" && ! -L "$raw_path" ]]; then
    return 0
  fi

  local resolved rp_err
  rp_err="$(mktemp)"
  if ! resolved="$(realpath -e "$raw_path" 2>"$rp_err")"; then
    if [[ -L "$raw_path" ]] && grep -qi "permission denied" "$rp_err"; then
      SKIPPED_SUDO+=("$raw_path")
      CAT_PARTIAL["$cat"]=1
    fi
    rm -f "$rp_err"
    return 0
  fi
  rm -f "$rp_err"

  if [[ -n "${SEEN_PATHS[$resolved]+x}" ]]; then
    return 0
  fi
  SEEN_PATHS["$resolved"]=1

  if [[ ! -r "$resolved" ]] || [[ -d "$resolved" && ! -x "$resolved" ]]; then
    SKIPPED_SUDO+=("$raw_path")
    CAT_PARTIAL["$cat"]=1
    return 0
  fi

  local du_args=(-sB1)
  local ex
  for ex in "${excludes[@]}"; do
    du_args+=(--exclude="$ex")
  done

  local out err_file bytes rc
  err_file="$(mktemp)"
  rc=0
  out="$(du "${du_args[@]}" "$resolved" 2>"$err_file")" || rc=$?
  bytes="$(awk '{ print $1; exit }' <<< "$out")"
  bytes="${bytes:-0}"

  if [[ "$rc" -ne 0 ]] && grep -qi "permission denied" "$err_file"; then
    SKIPPED_SUDO+=("$raw_path")
    CAT_PARTIAL["$cat"]=1
  fi
  rm -f "$err_file"

  if [[ "$bytes" =~ ^[0-9]+$ ]] && (( bytes > 0 )); then
    CAT_BYTES["$cat"]=$(( CAT_BYTES["$cat"] + bytes ))
    local display_path="${raw_path/#$TARGET_HOME/\~}"
    CAT_DETAILS["$cat"]+="${bytes}"$'\t'"${display_path}"$'\n'
  fi
}

status_msg() {
  if [[ -t 2 ]]; then
    printf '\r\033[K%sScanning %s...%s' "$DIM" "$1" "$RESET" >&2
  fi
}

# --- Define Categories ---

register_category "Gaming"
status_msg "Gaming"
add_path "Gaming" "$TARGET_HOME/Gaming"
add_path "Gaming" "$TARGET_HOME/Games"
add_path "Gaming" "$TARGET_HOME/.local/share/Steam"
add_path "Gaming" "$TARGET_HOME/.steam"
add_path "Gaming" "$TARGET_HOME/.local/share/lutris"
add_path "Gaming" "$TARGET_HOME/.local/share/umu"
add_path "Gaming" "$TARGET_HOME/.local/share/Paradox Interactive"
add_path "Gaming" "$TARGET_HOME/.paradoxlauncher"
add_path "Gaming" "$TARGET_HOME/.wine"

register_category "AI Models"
status_msg "AI Models"
if [[ "$HOME_ONLY" == false ]]; then
  add_path "AI Models" "/var/lib/ai"
  add_path "AI Models" "/var/lib/ollama"
  add_path "AI Models" "/var/lib/comfyui"
fi
add_path "AI Models" "$TARGET_HOME/.ollama"
add_path "AI Models" "$TARGET_HOME/.lmstudio"
add_path "AI Models" "$TARGET_HOME/.cache/huggingface"
add_path "AI Models" "$TARGET_HOME/.local/share/open-webui"

register_category "Dev"
status_msg "Dev"
add_path "Dev" "$TARGET_HOME/Dev"
add_path "Dev" "$TARGET_HOME/Projects"
add_path "Dev" "$TARGET_HOME/.cargo"
add_path "Dev" "$TARGET_HOME/.rustup"
add_path "Dev" "$TARGET_HOME/.npm"
add_path "Dev" "$TARGET_HOME/.pnpm-store"
add_path "Dev" "$TARGET_HOME/.dotnet"
add_path "Dev" "$TARGET_HOME/.java"
add_path "Dev" "$TARGET_HOME/.local/share/JetBrains"
add_path "Dev" "$TARGET_HOME/.vscode"
add_path "Dev" "$TARGET_HOME/.vscode-oss"
add_path "Dev" "$TARGET_HOME/.vscode-shared"
add_path "Dev" "$TARGET_HOME/.vscode-oss-shared"
add_path "Dev" "$TARGET_HOME/.gemini"
add_path "Dev" "$TARGET_HOME/.copilot"
add_path "Dev" "$TARGET_HOME/.continue"
add_path "Dev" "$TARGET_HOME/.cline"
add_path "Dev" "$TARGET_HOME/.altimate"
add_path "Dev" "$TARGET_HOME/.dbt"

register_category "Downloads"
status_msg "Downloads"
add_path "Downloads" "$TARGET_HOME/Downloads"
if [[ "$HOME_ONLY" == false ]]; then
  add_path "Downloads" "/srv/torrents"
fi

register_category "Media & Docs"
status_msg "Media & Docs"
add_path "Media & Docs" "$TARGET_HOME/Videos"
add_path "Media & Docs" "$TARGET_HOME/Pictures"
add_path "Media & Docs" "$TARGET_HOME/Music"
add_path "Media & Docs" "$TARGET_HOME/Books"
add_path "Media & Docs" "$TARGET_HOME/Documents"
add_path "Media & Docs" "$TARGET_HOME/Data"
add_path "Media & Docs" "$TARGET_HOME/Desktop"
add_path "Media & Docs" "$TARGET_HOME/GoogleDrive"
add_path "Media & Docs" "$TARGET_HOME/.Vault"
add_path "Media & Docs" "$TARGET_HOME/.wraith-vault-cipher"
add_path "Media & Docs" "$TARGET_HOME/.db-storage"

register_category "Containers & Apps"
status_msg "Containers & Apps"
if [[ "$HOME_ONLY" == false ]]; then
  add_path "Containers & Apps" "/var/lib/docker"
  add_path "Containers & Apps" "/var/lib/containers"
  add_path "Containers & Apps" "/var/lib/flatpak"
fi
add_path "Containers & Apps" "$TARGET_HOME/.local/share/docker"
add_path "Containers & Apps" "$TARGET_HOME/.local/share/containers"
add_path "Containers & Apps" "$TARGET_HOME/.local/share/flatpak"
add_path "Containers & Apps" "$TARGET_HOME/.var/app"

register_category "Caches & Trash"
status_msg "Caches & Trash"
add_path "Caches & Trash" "$TARGET_HOME/.cache" "$TARGET_HOME/.cache/huggingface"
add_path "Caches & Trash" "$TARGET_HOME/.local/share/Trash"

if [[ "$HOME_ONLY" == false ]]; then
  register_category "Nix Store"
  status_msg "Nix Store"
  add_path "Nix Store" "/nix/store"

  register_category "System & Swap"
  status_msg "System & Swap"
  add_path "System & Swap" "/swap"
  add_path "System & Swap" "/var/lib/borg"
  add_path "System & Swap" "/var/log"
fi

# Catch-all for remaining directories in $TARGET_HOME (so nothing large hides)
register_category "Other (~)"
status_msg "Other (~)"
shopt -s dotglob nullglob
for entry in "$TARGET_HOME"/*; do
  base="$(basename "$entry")"
  [[ "$base" == "." || "$base" == ".." ]] && continue
  # Skip .local itself (we scan its uncounted children below)
  if [[ "$base" == ".local" ]]; then
    continue
  fi
  if [[ "$base" == ".var" ]]; then
    add_path "Other (~)" "$entry" "$TARGET_HOME/.var/app"
    continue
  fi
  add_path "Other (~)" "$entry"
done
for entry in "$TARGET_HOME"/.local/*; do
  base="$(basename "$entry")"
  [[ "$base" == "." || "$base" == ".." ]] && continue
  if [[ "$base" == "share" ]]; then
    for sub in "$entry"/*; do
      add_path "Other (~)" "$sub"
    done
  else
    add_path "Other (~)" "$entry"
  fi
done
shopt -u dotglob nullglob

# Clear progress line
if [[ -t 2 ]]; then
  printf '\r\033[K' >&2
fi

# --- Render Output ---

echo ""
echo "${BOLD}${CYAN}Disk Usage Summary${RESET} ${DIM}(${FS_DEV} mounted at ${DISK_TARGET})${RESET}"
if [[ -n "$FS_TOTAL" && "$FS_TOTAL" -gt 0 ]]; then
  fs_bar="$(draw_bar "$FS_PCT" 28)"
  bar_color="$GREEN"
  (( FS_PCT >= 70 )) && bar_color="$YELLOW"
  (( FS_PCT >= 85 )) && bar_color="$RED"
  printf '  %s[%s]%s %s%d%%%s  %s used / %s total  (%s%s free%s)\n' \
    "$bar_color" "$fs_bar" "$RESET" \
    "$BOLD" "$FS_PCT" "$RESET" \
    "$(human_bytes "$FS_USED")" "$(human_bytes "$FS_TOTAL")" \
    "$GREEN" "$(human_bytes "$FS_AVAIL")" "$RESET"
fi
echo ""

# Compute total across categories
TOTAL_CAT_BYTES=0
for cat in "${CATEGORIES[@]}"; do
  TOTAL_CAT_BYTES=$(( TOTAL_CAT_BYTES + CAT_BYTES["$cat"] ))
done

# Denominator for percentage: total disk used (unless --home-only or TOTAL_CAT_BYTES > FS_USED)
DENOM="${FS_USED:-$TOTAL_CAT_BYTES}"
if [[ "$HOME_ONLY" == true ]] || (( DENOM <= 0 )) || (( TOTAL_CAT_BYTES > DENOM )); then
  DENOM="$TOTAL_CAT_BYTES"
fi
(( DENOM <= 0 )) && DENOM=1

# Sort categories by bytes descending
SORTED_CATS=()
while IFS=$'\t' read -r _bytes cat_name; do
  [[ -n "$cat_name" ]] && SORTED_CATS+=("$cat_name")
done < <(
  for cat in "${CATEGORIES[@]}"; do
    printf '%s\t%s\n' "${CAT_BYTES[$cat]}" "$cat"
  done | sort -t$'\t' -k1,1nr
)

printf '  %s%-20s %10s %7s   %-22s%s\n' "$BOLD" "Category" "Size" "Share" "Usage" "$RESET"
printf '  %s\n' "-----------------------------------------------------------------"

for cat in "${SORTED_CATS[@]}"; do
  bytes="${CAT_BYTES[$cat]}"
  partial="${CAT_PARTIAL[$cat]}"

  # Skip completely empty categories unless they had skipped sudo paths
  if (( bytes == 0 && partial == 0 )); then
    continue
  fi

  pct_int=$(( (bytes * 100 + DENOM / 2) / DENOM ))
  pct_str="$(awk -v b="$bytes" -v d="$DENOM" 'BEGIN { printf "%.1f%%", (b * 100.0) / d }')"
  bar="$(draw_bar "$pct_int" 22)"
  size_str="$(human_bytes "$bytes")"

  suffix=""
  if (( partial == 1 )); then
    suffix=" ${YELLOW}*${RESET}"
  fi

  color="$BLUE"
  (( pct_int >= 20 )) && color="$MAGENTA"
  (( pct_int >= 35 )) && color="$YELLOW"
  (( pct_int >= 50 )) && color="$RED"

  printf '  %-20s %s%10s%s %7s   %s%s%s%s\n' \
    "$cat" "$BOLD" "$size_str" "$RESET" "$pct_str" "$color" "$bar" "$RESET" "$suffix"

  if [[ "$SHOW_DETAILS" == true && -n "${CAT_DETAILS[$cat]}" ]]; then
    while IFS=$'\t' read -r sub_bytes sub_path; do
      [[ -z "$sub_path" ]] && continue
      # Only show entries >= 10 MiB in details unless category is small
      if (( sub_bytes < 10485760 && bytes >= 104857600 )); then
        continue
      fi
      printf '    %s├─ %-32s %10s%s\n' "$DIM" "$sub_path" "$(human_bytes "$sub_bytes")" "$RESET"
    done < <(printf '%s' "${CAT_DETAILS[$cat]}" | sort -t$'\t' -k1,1nr | head -n 10)
  fi
done

printf '  %s\n' "-----------------------------------------------------------------"
printf '  %s%-20s %10s%s\n' "$BOLD" "Total Measured" "$(human_bytes "$TOTAL_CAT_BYTES")" "$RESET"

if (( ${#SKIPPED_SUDO[@]} > 0 )); then
  echo ""
  echo "  ${YELLOW}* Some root-owned paths were skipped/partial:${RESET} ${DIM}$(printf '%s ' "${SKIPPED_SUDO[@]}")${RESET}"
  echo "    ${DIM}Run with ${RESET}${BOLD}just disk-usage --sudo${RESET}${DIM} for full visibility.${RESET}"
fi

if [[ "$SHOW_DETAILS" == false ]]; then
  echo ""
  echo "  ${DIM}Tip: pass ${RESET}${BOLD}--details${RESET}${DIM} (or ${RESET}${BOLD}-d${RESET}${DIM}) to see per-folder breakdown.${RESET}"
fi
echo ""
