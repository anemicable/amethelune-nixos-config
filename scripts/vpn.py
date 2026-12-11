#!/usr/bin/env python3
"""Interactive WireGuard VPN manager for Amethelune NixOS (NetworkManager + SOPS).

Manages system-wide WireGuard profiles via `nmcli` (persisted across reboots in
`/etc/NetworkManager/system-connections`), with optional SOPS-encrypted GitHub
backups under `secrets/vpn/<name>.json` for syncing across hosts.

Usage:
  ./scripts/vpn.py                 # Interactive menu
  ./scripts/vpn.py add [FILE]      # Add a WireGuard .conf (and optionally back up via SOPS)
  ./scripts/vpn.py sync            # Decrypt secrets/vpn/*.json via SOPS and import into NM
  ./scripts/vpn.py up [NAME]       # Connect (auto-disconnects other WG tunnels)
  ./scripts/vpn.py down [NAME]     # Disconnect active WireGuard tunnel(s)
  ./scripts/vpn.py status          # Show profiles, active tunnel, and stats
  ./scripts/vpn.py remove [NAME]   # Delete a saved WireGuard profile
  ./scripts/vpn.py autoconnect [NAME] [on|off]
  ./scripts/vpn.py ip              # Check current external IP & country
"""

from __future__ import annotations

import argparse
import getpass
import json
import os
import re
import shutil
import subprocess
import sys
import tempfile
import urllib.error
import urllib.request
from dataclasses import dataclass
from pathlib import Path
from typing import Sequence


# ---------------------------------------------------------------------------
# Paths & Constants
# ---------------------------------------------------------------------------

REPO_ROOT = Path(__file__).resolve().parent.parent
SOPS_CONFIG = REPO_ROOT / ".sops.yaml"
SOPS_VPN_DIR = REPO_ROOT / "secrets" / "vpn"

# Keys supported by wg-quick that NetworkManager's `nmcli connection import`
# rejects if left inside the .conf file.
WG_QUICK_ONLY_KEYS = frozenset(
    {
        "saveconfig",
        "preup",
        "postup",
        "predown",
        "postdown",
    }
)

IFACE_RE = re.compile(r"^[a-zA-Z0-9._-]{1,15}$")


# ---------------------------------------------------------------------------
# Styling
# ---------------------------------------------------------------------------


class Theme:
    def __init__(self, use_color: bool) -> None:
        if use_color:
            self.BOLD = "\033[1m"
            self.DIM = "\033[2m"
            self.RESET = "\033[0m"
            self.CYAN = "\033[38;5;87m"
            self.BLUE = "\033[38;5;75m"
            self.GREEN = "\033[38;5;114m"
            self.YELLOW = "\033[38;5;221m"
            self.RED = "\033[38;5;203m"
            self.GRAY = "\033[38;5;244m"
            self.MAGENTA = "\033[38;5;177m"
        else:
            self.BOLD = self.DIM = self.RESET = ""
            self.CYAN = self.BLUE = self.GREEN = ""
            self.YELLOW = self.RED = self.GRAY = self.MAGENTA = ""


T = Theme(sys.stdout.isatty() and os.environ.get("NO_COLOR") is None)


# ---------------------------------------------------------------------------
# Data structures
# ---------------------------------------------------------------------------


@dataclass
class VpnProfile:
    name: str
    uuid: str
    device: str
    active: bool
    autoconnect: bool
    endpoint: str = ""
    dns: str = ""


@dataclass
class ParsedWgConfig:
    cleaned_text: str
    has_ipv6: bool
    has_dns: bool
    endpoints: list[str]
    allowed_ips: list[str]
    stripped_keys: list[str]


# ---------------------------------------------------------------------------
# Helpers
# ---------------------------------------------------------------------------


def info(msg: str) -> None:
    print(f"{T.CYAN}->{T.RESET} {msg}")


def ok(msg: str) -> None:
    print(f"{T.GREEN}ok{T.RESET} {msg}")


def warn(msg: str) -> None:
    print(f"{T.YELLOW}warn{T.RESET} {msg}")


def err(msg: str) -> None:
    print(f"{T.RED}error{T.RESET} {msg}", file=sys.stderr)


def run_cmd(
    args: Sequence[str],
    *,
    check: bool = False,
    env: dict[str, str] | None = None,
    cwd: Path | None = None,
) -> subprocess.CompletedProcess[str]:
    return subprocess.run(
        list(args),
        text=True,
        capture_output=True,
        check=check,
        env=env,
        cwd=str(cwd) if cwd else None,
    )


def ensure_nmcli() -> None:
    if shutil.which("nmcli") is None:
        err("`nmcli` not found. Ensure NetworkManager is enabled.")
        sys.exit(1)


def prompt(label: str, default: str | None = None) -> str:
    suffix = f" {T.DIM}[{default}]{T.RESET}" if default else ""
    try:
        raw = input(f"{T.BOLD}{label}{T.RESET}{suffix}: ").strip()
    except (EOFError, KeyboardInterrupt):
        print()
        raise KeyboardInterrupt
    return raw if raw else (default or "")


def prompt_yn(label: str, *, default: bool = False) -> bool:
    hint = "Y/n" if default else "y/N"
    while True:
        ans = prompt(f"{label} ({hint})").lower()
        if not ans:
            return default
        if ans in ("y", "yes"):
            return True
        if ans in ("n", "no"):
            return False
        warn("Please answer y or n.")


def sanitize_name(raw: str) -> str:
    cleaned = re.sub(r"[^a-zA-Z0-9._-]+", "-", raw.strip()).strip("-.")
    if not cleaned:
        cleaned = "wg0"
    return cleaned[:15]


# ---------------------------------------------------------------------------
# SOPS encrypted backup helpers (`secrets/vpn/<name>.json`)
# ---------------------------------------------------------------------------


def sops_env() -> dict[str, str]:
    env = os.environ.copy()
    if "SOPS_AGE_KEY_FILE" not in env:
        user = getpass.getuser()
        candidates = [
            Path.home() / ".config" / "sops" / "age" / "keys.txt",
            Path(f"/persist/home/{user}/.config/sops/age/keys.txt"),
        ]
        for cand in candidates:
            if cand.is_file():
                env["SOPS_AGE_KEY_FILE"] = str(cand)
                break
    return env


def list_sops_backups() -> dict[str, Path]:
    if not SOPS_VPN_DIR.is_dir():
        return {}
    return {p.stem: p for p in sorted(SOPS_VPN_DIR.glob("*.json"))}


def save_sops_backup(conn_name: str, cleaned_conf: str, autoconnect: bool) -> bool:
    if shutil.which("sops") is None:
        err("`sops` not found on PATH. Enter `nix develop` or rebuild with core packages.")
        return False
    if not SOPS_CONFIG.is_file():
        err(f"Missing SOPS config: {SOPS_CONFIG}")
        return False

    SOPS_VPN_DIR.mkdir(parents=True, exist_ok=True)
    target = SOPS_VPN_DIR / f"{conn_name}.json"
    rel_target = target.relative_to(REPO_ROOT).as_posix()

    payload = json.dumps(
        {
            "name": conn_name,
            "autoconnect": autoconnect,
            "config": cleaned_conf,
        },
        indent=2,
    )

    with tempfile.TemporaryDirectory(prefix="amethelune-sops-") as tmpdir:
        os.chmod(tmpdir, 0o700)
        plain_path = Path(tmpdir) / f"{conn_name}.json"
        plain_path.write_text(payload, encoding="utf-8")
        os.chmod(plain_path, 0o600)

        res = run_cmd(
            [
                "sops",
                "--config",
                str(SOPS_CONFIG),
                "--encrypt",
                "--input-type",
                "json",
                "--output-type",
                "json",
                "--filename-override",
                rel_target,
                str(plain_path),
            ],
            env=sops_env(),
            cwd=REPO_ROOT,
        )
        if res.returncode != 0:
            err(f"SOPS encryption failed: {res.stderr.strip()}")
            return False

        target.write_text(res.stdout, encoding="utf-8")

    ok(f"Encrypted backup saved to {T.BOLD}{rel_target}{T.RESET} (safe to commit to GitHub).")
    return True


def load_sops_backup(path: Path) -> tuple[str, str, bool]:
    res = run_cmd(
        [
            "sops",
            "--decrypt",
            "--input-type",
            "json",
            "--output-type",
            "json",
            str(path),
        ],
        env=sops_env(),
        cwd=REPO_ROOT,
    )
    if res.returncode != 0:
        raise RuntimeError(res.stderr.strip() or f"Failed to decrypt {path.name}")

    data = json.loads(res.stdout)
    conn_name = str(data.get("name") or path.stem)
    conf_text = str(data.get("config") or "")
    autoconnect = bool(data.get("autoconnect", False))
    if not conf_text.strip():
        raise ValueError(f"{path.name} has an empty 'config' field")
    return conn_name, conf_text, autoconnect


# ---------------------------------------------------------------------------
# NetworkManager inspection & import
# ---------------------------------------------------------------------------


def _nmcli_field(uuid: str, field: str) -> str:
    res = run_cmd(["nmcli", "-g", field, "connection", "show", uuid])
    if res.returncode != 0:
        return ""
    return res.stdout.strip()


def _nmcli_endpoint(uuid: str) -> str:
    res = run_cmd(["nmcli", "-t", "connection", "show", uuid])
    if res.returncode != 0:
        return ""
    for line in res.stdout.splitlines():
        if "endpoint=" in line:
            match = re.search(r"endpoint=([^\s,]+)", line)
            if match:
                return match.group(1)
    return ""


def list_profiles() -> list[VpnProfile]:
    res = run_cmd(
        [
            "nmcli",
            "-t",
            "-f",
            "NAME,UUID,TYPE,DEVICE,ACTIVE,AUTOCONNECT",
            "connection",
            "show",
        ]
    )
    if res.returncode != 0:
        err(f"Failed to query NetworkManager: {res.stderr.strip()}")
        return []

    profiles: list[VpnProfile] = []
    for line in res.stdout.splitlines():
        if not line.strip():
            continue
        # nmcli -t escapes literal colons with backslash
        parts = re.split(r"(?<!\\):", line)
        if len(parts) < 6:
            continue
        name, uuid, conn_type, device, active, autoconnect = [
            p.replace(r"\:", ":") for p in parts[:6]
        ]
        if conn_type != "wireguard":
            continue
        profiles.append(
            VpnProfile(
                name=name,
                uuid=uuid,
                device=device if device != "--" else "",
                active=active.lower() == "yes",
                autoconnect=autoconnect.lower() == "yes",
                endpoint=_nmcli_endpoint(uuid),
                dns=_nmcli_field(uuid, "ipv4.dns"),
            )
        )

    profiles.sort(key=lambda p: (not p.active, p.name.lower()))
    return profiles


def import_profile_to_nm(
    conn_name: str,
    parsed: ParsedWgConfig,
    *,
    autoconnect: bool,
) -> bool:
    """Import a validated WireGuard config into NetworkManager and tune DNS/IPv6."""
    # Write cleaned config to a private 0700 temp dir as `<conn_name>.conf`
    # so `nmcli connection import` sets both the profile ID and interface name cleanly.
    with tempfile.TemporaryDirectory(prefix="amethelune-wg-") as tmpdir:
        os.chmod(tmpdir, 0o700)
        conf_path = Path(tmpdir) / f"{conn_name}.conf"
        conf_path.write_text(parsed.cleaned_text, encoding="utf-8")
        os.chmod(conf_path, 0o600)

        res = run_cmd(
            ["nmcli", "connection", "import", "type", "wireguard", "file", str(conf_path)]
        )
        if res.returncode != 0:
            err(f"nmcli import failed for '{conn_name}': {res.stderr.strip()}")
            return False

    # Post-import tuning: autoconnect, DNS priority (avoid ISP DNS leaks), IPv6 handling
    mod_args = [
        "nmcli",
        "connection",
        "modify",
        conn_name,
        "connection.autoconnect",
        "yes" if autoconnect else "no",
    ]
    if parsed.has_dns:
        mod_args.extend(["ipv4.dns-priority", "-50"])
        if parsed.has_ipv6:
            mod_args.extend(["ipv6.dns-priority", "-50"])
    if not parsed.has_ipv6:
        mod_args.extend(["ipv6.method", "ignore"])

    mod_res = run_cmd(mod_args)
    if mod_res.returncode != 0:
        warn(f"Imported '{conn_name}', but failed to apply tuning options: {mod_res.stderr.strip()}")

    return True


def pick_profile(
    profiles: list[VpnProfile],
    prompt_text: str,
    *,
    only_active: bool = False,
) -> VpnProfile | None:
    pool = [p for p in profiles if p.active] if only_active else profiles
    if not pool:
        warn("No matching WireGuard profiles found.")
        return None

    if len(pool) == 1 and only_active:
        return pool[0]

    print()
    for idx, prof in enumerate(pool, start=1):
        badge = f"{T.GREEN}ACTIVE{T.RESET}" if prof.active else f"{T.GRAY}idle{T.RESET}"
        auto = f" {T.DIM}(boot){T.RESET}" if prof.autoconnect else ""
        ep = f" {T.DIM}{prof.endpoint}{T.RESET}" if prof.endpoint else ""
        print(f"  {T.CYAN}{idx}{T.RESET}) {T.BOLD}{prof.name}{T.RESET} [{badge}]{auto}{ep}")
    print()

    while True:
        choice = prompt(prompt_text)
        if not choice or choice.lower() in ("q", "cancel"):
            return None
        if choice.isdigit():
            i = int(choice)
            if 1 <= i <= len(pool):
                return pool[i - 1]
        for prof in pool:
            if prof.name == choice:
                return prof
        warn(f"Invalid selection: {choice!r}")


# ---------------------------------------------------------------------------
# WireGuard .conf parsing & validation
# ---------------------------------------------------------------------------


def parse_wg_config(raw_text: str) -> ParsedWgConfig:
    text = raw_text.replace("\r\n", "\n").replace("\r", "\n")
    section = ""
    cleaned_lines: list[str] = []
    stripped_keys: list[str] = []

    has_private_key = False
    has_address = False
    has_public_key = False
    has_ipv6 = False
    has_dns = False
    endpoints: list[str] = []
    allowed_ips: list[str] = []

    for line in text.splitlines():
        stripped = line.strip()
        if not stripped or stripped.startswith("#"):
            cleaned_lines.append(line)
            continue

        if stripped.startswith("[") and stripped.endswith("]"):
            section = stripped[1:-1].strip().lower()
            cleaned_lines.append(stripped)
            continue

        if "=" not in line:
            cleaned_lines.append(line)
            continue

        key_raw, val_raw = line.split("=", 1)
        key = key_raw.strip()
        val = val_raw.strip()
        key_lower = key.lower()

        if section == "interface":
            if key_lower in WG_QUICK_ONLY_KEYS:
                stripped_keys.append(key)
                continue
            if key_lower == "privatekey" and val:
                has_private_key = True
            elif key_lower == "address" and val:
                has_address = True
                if ":" in val:
                    has_ipv6 = True
            elif key_lower == "dns" and val:
                has_dns = True
        elif section == "peer":
            if key_lower == "publickey" and val:
                has_public_key = True
            elif key_lower == "endpoint" and val:
                endpoints.append(val)
            elif key_lower == "allowedips" and val:
                allowed_ips.append(val)

        cleaned_lines.append(f"{key} = {val}")

    missing: list[str] = []
    if not has_private_key:
        missing.append("[Interface] PrivateKey")
    if not has_address:
        missing.append("[Interface] Address")
    if not has_public_key:
        missing.append("[Peer] PublicKey")
    if not endpoints:
        missing.append("[Peer] Endpoint")

    if missing:
        raise ValueError(
            "Invalid WireGuard config — missing required field(s): "
            + ", ".join(missing)
        )

    cleaned_text = "\n".join(cleaned_lines).strip() + "\n"
    return ParsedWgConfig(
        cleaned_text=cleaned_text,
        has_ipv6=has_ipv6,
        has_dns=has_dns,
        endpoints=endpoints,
        allowed_ips=allowed_ips,
        stripped_keys=stripped_keys,
    )


def read_pasted_config() -> str:
    print(
        f"\n{T.DIM}Paste your WireGuard .conf below. "
        f"Type END on its own line (or press Ctrl-D) when done:{T.RESET}"
    )
    lines: list[str] = []
    while True:
        try:
            line = input()
        except EOFError:
            break
        if line.strip() == "END":
            break
        lines.append(line)
    return "\n".join(lines)


# ---------------------------------------------------------------------------
# Commands
# ---------------------------------------------------------------------------


def cmd_ip() -> int:
    info("Checking external IP & location...")
    try:
        req = urllib.request.Request(
            "https://ipinfo.io/json",
            headers={"User-Agent": "amethelune-vpn/1.0"},
        )
        with urllib.request.urlopen(req, timeout=6) as resp:
            data = json.loads(resp.read().decode("utf-8"))
        ip = data.get("ip", "?")
        city = data.get("city", "")
        region = data.get("region", "")
        country = data.get("country", "")
        org = data.get("org", "")
        loc = ", ".join(x for x in (city, region, country) if x)
        ok(f"IP: {T.BOLD}{ip}{T.RESET}  |  Location: {T.CYAN}{loc}{T.RESET}  |  {T.DIM}{org}{T.RESET}")
        return 0
    except (urllib.error.URLError, TimeoutError, json.JSONDecodeError) as exc:
        warn(f"Could not reach ipinfo.io: {exc}")
        return 1


def cmd_status() -> int:
    profiles = list_profiles()
    backups = list_sops_backups()
    installed_names = {p.name for p in profiles}

    print(f"\n{T.BOLD}{T.CYAN}WireGuard VPN Profiles{T.RESET}")
    print(f"{T.DIM}{'─' * 56}{T.RESET}")

    if not profiles:
        print(f"  {T.DIM}No WireGuard connections imported in NetworkManager yet.{T.RESET}")
        if backups:
            print(f"  Run {T.BOLD}just vpn-sync{T.RESET} to import {len(backups)} encrypted profile(s) from secrets/vpn/.")
        else:
            print(f"  Run {T.BOLD}just vpn-add{T.RESET} to import a .conf file.")
        print()
        return 0

    for prof in profiles:
        if prof.active:
            dot = f"{T.GREEN}●{T.RESET}"
            state = f"{T.GREEN}connected{T.RESET} ({prof.device})"
        else:
            dot = f"{T.GRAY}○{T.RESET}"
            state = f"{T.GRAY}disconnected{T.RESET}"

        auto = f"{T.YELLOW}autoconnect{T.RESET}" if prof.autoconnect else f"{T.DIM}manual{T.RESET}"
        sops_tag = f" {T.MAGENTA}[sops]{T.RESET}" if prof.name in backups else ""
        print(f"  {dot} {T.BOLD}{prof.name:<15}{T.RESET} {state}  [{auto}]{sops_tag}")
        if prof.endpoint:
            print(f"      {T.DIM}endpoint:{T.RESET} {prof.endpoint}")
        if prof.dns:
            print(f"      {T.DIM}dns:{T.RESET}      {prof.dns}")

    unsynced = sorted(set(backups.keys()) - installed_names)
    if unsynced:
        print(
            f"\n  {T.MAGENTA}SOPS backups not yet imported:{T.RESET} {', '.join(unsynced)}"
            f"  {T.DIM}(run `just vpn-sync`){T.RESET}"
        )

    print()

    active_profiles = [p for p in profiles if p.active]
    if active_profiles and shutil.which("wg"):
        res = run_cmd(["wg", "show"])
        if res.returncode == 0 and res.stdout.strip():
            print(f"{T.BOLD}Active WireGuard kernel state:{T.RESET}")
            for line in res.stdout.splitlines():
                if "private key" in line.lower():
                    continue
                print(f"  {T.DIM}{line}{T.RESET}")
            print()

    return 0


def cmd_down(name: str | None = None, *, quiet: bool = False) -> int:
    profiles = list_profiles()
    active = [p for p in profiles if p.active]

    if not active:
        if not quiet:
            info("No active WireGuard tunnel to disconnect.")
        return 0

    targets: list[VpnProfile]
    if name:
        targets = [p for p in active if p.name == name]
        if not targets:
            warn(f"WireGuard profile {name!r} is not currently active.")
            return 1
    else:
        targets = active

    rc = 0
    for prof in targets:
        res = run_cmd(["nmcli", "connection", "down", prof.uuid])
        if res.returncode == 0:
            ok(f"Disconnected {T.BOLD}{prof.name}{T.RESET}")
        else:
            err(f"Failed to disconnect {prof.name}: {res.stderr.strip()}")
            rc = 1
    return rc


def cmd_up(name: str | None = None) -> int:
    profiles = list_profiles()
    if not profiles:
        warn("No WireGuard profiles saved. Run `just vpn-add` or `just vpn-sync` first.")
        return 1

    target: VpnProfile | None = None
    if name:
        for prof in profiles:
            if prof.name == name:
                target = prof
                break
        if target is None:
            err(f"WireGuard profile {name!r} not found.")
            return 1
    else:
        target = pick_profile(profiles, "Select profile to connect")
        if target is None:
            return 0

    if target.active:
        ok(f"{T.BOLD}{target.name}{T.RESET} is already connected.")
        return 0

    # Disconnect any other active WireGuard tunnel first so full-tunnel routes don't collide
    for other in profiles:
        if other.active and other.uuid != target.uuid:
            info(f"Disconnecting previous tunnel {T.BOLD}{other.name}{T.RESET}...")
            run_cmd(["nmcli", "connection", "down", other.uuid])

    info(f"Connecting to {T.BOLD}{target.name}{T.RESET}...")
    res = run_cmd(["nmcli", "connection", "up", target.uuid])
    if res.returncode != 0:
        err(f"Failed to connect {target.name}: {res.stderr.strip()}")
        return 1

    ok(f"Connected to {T.BOLD}{target.name}{T.RESET}!")
    cmd_ip()
    return 0


def cmd_add(file_arg: str | None = None) -> int:
    print(f"\n{T.BOLD}{T.CYAN}Add WireGuard VPN Connection{T.RESET}")
    print(f"{T.DIM}{'─' * 56}{T.RESET}")

    default_name = "wg-vpn"
    raw_text = ""

    if file_arg:
        path = Path(file_arg).expanduser()
        if not path.is_absolute() and not path.is_file():
            caller_pwd = os.environ.get("JUST_CALLER_PWD")
            if caller_pwd:
                alt = Path(caller_pwd) / path
                if alt.is_file():
                    path = alt
        if not path.is_file():
            err(f"File not found: {path}")
            return 1
        raw_text = path.read_text(encoding="utf-8")
        default_name = sanitize_name(path.stem)
    else:
        print(f"  {T.CYAN}1{T.RESET}) Import from a .conf file path")
        print(f"  {T.CYAN}2{T.RESET}) Paste raw WireGuard .conf text\n")
        mode = prompt("Choose input method (1 or 2)", default="1")
        if mode == "2":
            raw_text = read_pasted_config()
            if not raw_text.strip():
                warn("Empty config — cancelled.")
                return 0
        else:
            raw_path = prompt("Path to WireGuard .conf file")
            # Strip quotes if user dragged-and-dropped the file into terminal
            raw_path = raw_path.strip().strip("'\"")
            if not raw_path:
                warn("Cancelled.")
                return 0
            path = Path(raw_path).expanduser()
            if not path.is_absolute() and not path.is_file():
                caller_pwd = os.environ.get("JUST_CALLER_PWD")
                if caller_pwd:
                    alt = Path(caller_pwd) / path
                    if alt.is_file():
                        path = alt
            if not path.is_file():
                err(f"File not found: {path}")
                return 1
            raw_text = path.read_text(encoding="utf-8")
            default_name = sanitize_name(path.stem)

    try:
        parsed = parse_wg_config(raw_text)
    except ValueError as exc:
        err(str(exc))
        return 1

    if parsed.stripped_keys:
        warn(
            "Stripped wg-quick-only key(s) unsupported by NetworkManager: "
            + ", ".join(parsed.stripped_keys)
        )

    info(f"Endpoint: {', '.join(parsed.endpoints)}")
    if parsed.allowed_ips:
        info(f"AllowedIPs: {', '.join(parsed.allowed_ips)}")
    else:
        warn("No AllowedIPs found in [Peer]; traffic may not route through the tunnel.")

    # Choose connection/interface name (Linux IFNAMSIZ max 15 chars)
    while True:
        conn_name = prompt(
            "Connection name (max 15 chars, letters/digits/._-)",
            default=default_name,
        )
        if IFACE_RE.match(conn_name):
            break
        warn("Name must be 1–15 characters using only letters, digits, '.', '_', or '-'.")

    existing = [p for p in list_profiles() if p.name == conn_name]
    if existing:
        if not prompt_yn(
            f"Profile '{conn_name}' already exists in NetworkManager. Replace it?",
            default=False,
        ):
            warn("Cancelled.")
            return 0
        for prof in existing:
            run_cmd(["nmcli", "connection", "delete", prof.uuid])

    autoconnect = prompt_yn("Auto-connect at boot?", default=False)

    if not import_profile_to_nm(conn_name, parsed, autoconnect=autoconnect):
        return 1

    ok(
        f"Saved WireGuard profile {T.BOLD}{conn_name}{T.RESET} "
        f"(persisted in /etc/NetworkManager/system-connections)."
    )

    if prompt_yn(
        f"Save SOPS-encrypted backup to secrets/vpn/{conn_name}.json (safe for GitHub)?",
        default=True,
    ):
        save_sops_backup(conn_name, parsed.cleaned_text, autoconnect)

    if prompt_yn(f"Connect to '{conn_name}' now?", default=True):
        return cmd_up(conn_name)

    return 0


def cmd_sync(*, force: bool = False) -> int:
    if shutil.which("sops") is None:
        err("`sops` not found on PATH.")
        return 1

    backups = list_sops_backups()
    if not backups:
        warn(f"No encrypted VPN backups found in {SOPS_VPN_DIR.relative_to(REPO_ROOT)}/.")
        info("Add a profile with `just vpn-add` and choose to save a SOPS backup.")
        return 0

    existing_by_name = {p.name: p for p in list_profiles()}
    print(f"\n{T.BOLD}{T.CYAN}Sync WireGuard Profiles from secrets/vpn/ (SOPS){T.RESET}")
    print(f"{T.DIM}{'─' * 56}{T.RESET}")

    imported = 0
    skipped = 0
    failed = 0

    for stem, path in backups.items():
        try:
            conn_name, conf_text, autoconnect = load_sops_backup(path)
            parsed = parse_wg_config(conf_text)
        except (RuntimeError, ValueError, json.JSONDecodeError) as exc:
            err(f"{path.name}: {exc}")
            failed += 1
            continue

        if not IFACE_RE.match(conn_name):
            conn_name = sanitize_name(conn_name)

        existing = existing_by_name.get(conn_name)
        if existing:
            if not force:
                info(f"Skipping {T.BOLD}{conn_name}{T.RESET} (already in NetworkManager; use `--force` to overwrite)")
                skipped += 1
                continue
            if existing.active:
                run_cmd(["nmcli", "connection", "down", existing.uuid])
            run_cmd(["nmcli", "connection", "delete", existing.uuid])

        if import_profile_to_nm(conn_name, parsed, autoconnect=autoconnect):
            ok(f"Imported {T.BOLD}{conn_name}{T.RESET} from {path.relative_to(REPO_ROOT)}")
            imported += 1
        else:
            failed += 1

    print()
    info(f"Sync complete: {imported} imported, {skipped} skipped, {failed} failed.")
    return 1 if failed else 0


def cmd_remove(name: str | None = None) -> int:
    profiles = list_profiles()
    backups = list_sops_backups()

    if not profiles:
        warn("No WireGuard profiles in NetworkManager to remove.")
        return 0

    target: VpnProfile | None = None
    if name:
        for prof in profiles:
            if prof.name == name:
                target = prof
                break
        if target is None:
            err(f"WireGuard profile {name!r} not found.")
            return 1
    else:
        target = pick_profile(profiles, "Select profile to delete")
        if target is None:
            return 0

    if not prompt_yn(f"Permanently delete WireGuard profile '{target.name}'?", default=False):
        warn("Cancelled.")
        return 0

    if target.active:
        run_cmd(["nmcli", "connection", "down", target.uuid])

    res = run_cmd(["nmcli", "connection", "delete", target.uuid])
    if res.returncode != 0:
        err(f"Failed to delete {target.name}: {res.stderr.strip()}")
        return 1

    ok(f"Deleted WireGuard profile {T.BOLD}{target.name}{T.RESET} from NetworkManager.")

    backup_path = backups.get(target.name)
    if backup_path and backup_path.is_file():
        rel = backup_path.relative_to(REPO_ROOT)
        if prompt_yn(f"Also delete encrypted backup {rel}?", default=False):
            backup_path.unlink()
            ok(f"Deleted {rel}.")

    return 0


def cmd_autoconnect(name: str | None = None, state: str | None = None) -> int:
    profiles = list_profiles()
    if not profiles:
        warn("No WireGuard profiles saved.")
        return 1

    target: VpnProfile | None = None
    if name:
        for prof in profiles:
            if prof.name == name:
                target = prof
                break
        if target is None:
            err(f"WireGuard profile {name!r} not found.")
            return 1
    else:
        target = pick_profile(profiles, "Select profile to configure autoconnect")
        if target is None:
            return 0

    if state in ("on", "yes", "true", "1"):
        enable = True
    elif state in ("off", "no", "false", "0"):
        enable = False
    else:
        enable = not target.autoconnect

    res = run_cmd(
        [
            "nmcli",
            "connection",
            "modify",
            target.uuid,
            "connection.autoconnect",
            "yes" if enable else "no",
        ]
    )
    if res.returncode != 0:
        err(f"Failed to update autoconnect: {res.stderr.strip()}")
        return 1

    label = f"{T.GREEN}enabled{T.RESET}" if enable else f"{T.GRAY}disabled{T.RESET}"
    ok(f"Autoconnect on boot {label} for {T.BOLD}{target.name}{T.RESET}.")
    return 0


def interactive_menu() -> int:
    while True:
        profiles = list_profiles()
        backups = list_sops_backups()
        active = [p for p in profiles if p.active]

        print(f"\n{T.BOLD}{T.CYAN}Amethelune WireGuard VPN Manager{T.RESET}")
        print(f"{T.DIM}{'─' * 56}{T.RESET}")
        if active:
            names = ", ".join(p.name for p in active)
            print(f"  Status: {T.GREEN}● Connected{T.RESET} ({T.BOLD}{names}{T.RESET})")
        else:
            print(
                f"  Status: {T.GRAY}○ Disconnected{T.RESET} "
                f"({len(profiles)} NM profile(s), {len(backups)} SOPS backup(s))"
            )
        print()
        print(f"  {T.CYAN}1{T.RESET}) Connect / Switch VPN")
        print(f"  {T.CYAN}2{T.RESET}) Disconnect VPN")
        print(f"  {T.CYAN}3{T.RESET}) Add new WireGuard connection (.conf or paste)")
        print(f"  {T.CYAN}4{T.RESET}) Sync profiles from secrets/vpn/ (SOPS)")
        print(f"  {T.CYAN}5{T.RESET}) Show detailed status & profiles")
        print(f"  {T.CYAN}6{T.RESET}) Toggle autoconnect on boot")
        print(f"  {T.CYAN}7{T.RESET}) Remove a saved connection")
        print(f"  {T.CYAN}8{T.RESET}) Check current external IP / country")
        print(f"  {T.CYAN}q{T.RESET}) Quit\n")

        choice = prompt("Action").lower()
        if choice in ("q", "quit", "exit"):
            return 0
        elif choice == "1":
            cmd_up()
        elif choice == "2":
            cmd_down()
        elif choice == "3":
            cmd_add()
        elif choice == "4":
            cmd_sync()
        elif choice == "5":
            cmd_status()
        elif choice == "6":
            cmd_autoconnect()
        elif choice == "7":
            cmd_remove()
        elif choice == "8":
            cmd_ip()
        else:
            warn(f"Unknown choice: {choice!r}")


# ---------------------------------------------------------------------------
# Entrypoint
# ---------------------------------------------------------------------------


def build_parser() -> argparse.ArgumentParser:
    parser = argparse.ArgumentParser(
        prog="vpn",
        description="Interactive WireGuard VPN manager for Amethelune NixOS.",
    )
    sub = parser.add_subparsers(dest="command")

    p_add = sub.add_parser("add", help="Add a WireGuard .conf file (or paste)")
    p_add.add_argument("file", nargs="?", help="Optional path to a WireGuard .conf file")

    p_sync = sub.add_parser("sync", help="Decrypt secrets/vpn/*.json via SOPS and import into NM")
    p_sync.add_argument(
        "--force",
        "-f",
        action="store_true",
        help="Overwrite existing NetworkManager profiles with SOPS backups",
    )

    p_up = sub.add_parser("up", help="Connect to a WireGuard profile")
    p_up.add_argument("name", nargs="?", help="Profile name (interactive picker if omitted)")

    p_down = sub.add_parser("down", help="Disconnect active WireGuard tunnel(s)")
    p_down.add_argument("name", nargs="?", help="Optional profile name")

    sub.add_parser("status", aliases=["list", "ls"], help="Show WireGuard profiles & status")

    p_rm = sub.add_parser("remove", aliases=["rm", "delete"], help="Remove a WireGuard profile")
    p_rm.add_argument("name", nargs="?", help="Profile name (interactive picker if omitted)")

    p_auto = sub.add_parser("autoconnect", help="Toggle or set autoconnect on boot")
    p_auto.add_argument("name", nargs="?", help="Profile name")
    p_auto.add_argument("state", nargs="?", choices=["on", "off"], help="on or off")

    sub.add_parser("ip", help="Check current external IP & country")

    return parser


def main(argv: Sequence[str] | None = None) -> int:
    ensure_nmcli()
    parser = build_parser()
    args = parser.parse_args(argv)

    try:
        if args.command is None:
            return interactive_menu()
        if args.command == "add":
            return cmd_add(args.file)
        if args.command == "sync":
            return cmd_sync(force=args.force)
        if args.command == "up":
            return cmd_up(args.name)
        if args.command == "down":
            return cmd_down(args.name)
        if args.command in ("status", "list", "ls"):
            return cmd_status()
        if args.command in ("remove", "rm", "delete"):
            return cmd_remove(args.name)
        if args.command == "autoconnect":
            return cmd_autoconnect(args.name, args.state)
        if args.command == "ip":
            return cmd_ip()
    except KeyboardInterrupt:
        print()
        return 130

    return 0


if __name__ == "__main__":
    sys.exit(main())
