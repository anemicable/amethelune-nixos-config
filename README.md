# Amethelune NixOS Configuration (Prototype)

A clean, modular, performance-tuned NixOS configuration architecture built on **`flake-parts`**, **`disko`**, **`preservation`**, **`lanzaboote`**, **`sops-nix`**, and **`nh`**.

## Architecture

```text
.
├── flake.nix                # Minimal entrypoint (flake-parts)
├── justfile                 # Ergonomic task runner (`just switch`, `just vm`, `just iso`, ...)
├── flake/
│   ├── devshell.nix         # Dev shell with nh, just, nixd, sops, age, statix, deadnix
│   ├── formatter.nix        # treefmt-nix (nixfmt + deadnix + statix) + `nix flake check`
│   ├── hosts.nix            # Host registry (moonbox, bluebird)
│   └── iso.nix              # Custom minimal installer ISO with disko + sops
├── lib/
│   └── mkHost.nix           # Zero-boilerplate host constructor
├── overlays/
│   └── default.nix          # Centralized, documented overlays
├── modules/
│   ├── nixos/
│   │   ├── core/            # options, nix, boot, performance, networking, preservation, disko
│   │   └── features/        # gui, ai, gaming, security, tailscale
│   └── home/                # Feature-aware Home Manager modules (reads `osConfig.amethelune.*`)
├── profiles/
│   ├── roles/               # desktop, workstation, laptop
│   └── hardware/            # amd-gpu
└── hosts/
    ├── moonbox/             # ~25-line declarative host spec
    └── bluebird/            # ~25-line declarative host spec
```

## Quick Start

```bash
# Enter dev shell
nix develop

# Format & lint
just fmt
just check

# Test a host in an isolated QEMU VM
just vm moonbox

# Build a custom installer ISO
just iso

# Apply to current host (with clean package diff via nh)
just switch
```

## Command Reference

> **Tip:** The `just` wrapper in `modules/home/cli/terminal.nix` automatically falls back to this repo's `justfile` from **any directory** (when no local `justfile` is present). Run `just` with no arguments to list all recipes, or `ai help` for AI commands.

### System & Flake (`just` / `nh`)

| Command | Description |
| :--- | :--- |
| `just` | List all available `justfile` recipes |
| `just switch [host]` | Rebuild and switch host via `nh` (alias: `rebuild`) |
| `just test [host]` | Apply config temporarily without adding a boot entry |
| `just build [host]` | Build system config without switching |
| `just update` / `just bump <input>` | Update all flake inputs or a single input (e.g. `nixpkgs`) |
| `just fmt` / `just check` | Format (`treefmt`) and run full flake checks (`statix`, `deadnix`, eval) |
| `just clean` | Prune old generations (`nh clean all --keep 5`) |
| `just vm [host]` | Build a throwaway QEMU VM to test changes safely |
| `just iso` | Build the custom installer ISO (`disko` + `sops`) |

### Hardware & Utilities

| Command | Description |
| :--- | :--- |
| `just detect-specs [host]` | Detect GPU/RAM/VRAM and write `hosts/<host>/specs.nix` (`detect-specs-dry` to preview) |
| `just disk-usage [--details] [--sudo]` | Show categorized disk usage |
| `just software [-i] [--gui]` | Explore installed packages by category & source |
| `just sync-wallpapers` | Clone or pull `~/Pictures/Wallpapers` |
| `scrub-torrents [-n] [-v]` | Move `.torrent` files out of `~/Downloads` (also runs automatically via systemd) |

### VPN (WireGuard via NetworkManager)

| Command | Description |
| :--- | :--- |
| `just vpn` | Interactive WireGuard VPN manager |
| `just vpn-add <file.conf>` | Import a WireGuard `.conf` profile |
| `just vpn-sync [--force]` | Decrypt `secrets/vpn/*.json` via SOPS and sync into NetworkManager |
| `just vpn-up [profile]` | Connect or switch VPN profile (interactive picker if omitted) |
| `just vpn-down` | Disconnect active WireGuard tunnel(s) |
| `just vpn-status` | Show saved profiles and active tunnel status |

### AI Stack (`ai` CLI)

| Command | Description |
| :--- | :--- |
| `ai status` / `ai urls` | Show active AI services & URLs (`urls` on remote client hosts) |
| `ai mode <code\|roleplay\|image\|studio\|off>` | Switch active AI workflow at runtime to free/allocate VRAM |
| `ai start\|stop <text\|chat\|roleplay\|voice\|image\|video\|all>` | Start or stop an individual AI service group |
| `ai pull` | Pull spec-curated Ollama models |
| `ai pull-voices [pack\|model...]` | Download curated Speaches TTS voice packs (`--list` to inspect packs) |
| `ai pull-video [pack...]` | Download curated ComfyUI video packs (`--list` to inspect packs) |
| `ai help` | Show CLI help in the terminal |

### Backups & Cloud

| Command | Description |
| :--- | :--- |
| `borg-backup` | Trigger an immediate encrypted Borg backup of `/persist` |
| `borg-backup-log` | Tail live logs of the Borg backup systemd job |
| `systemctl --user status rclone-gdrive` | Check the Google Drive FUSE mount (`~/GoogleDrive`) |

## AI System

Amethelune includes a hardware-aware, modular AI stack under `modules/nixos/features/ai/` with two ready-made profiles under `profiles/ai/`:

- **`studio.nix`** (home AI provider, e.g. `moonbox`): runs local **Ollama** (`text`), **Open WebUI + SearXNG** (`chat`), **SillyTavern** (`roleplay`), **Speaches** STT/TTS (`voice`), and **ComfyUI** (`image` / `video`), exposed only over Tailscale when `tailscale.expose = true`.
- **`client.nix`** (thin client, e.g. `bluebird`): disables local inference, points `OLLAMA_HOST` at `client.remoteHost`, and forwards `ai` CLI commands to the provider over Tailscale/SSH.

Modes set to `"auto"` resolve automatically from `amethelune.host.specs` (GPU vendor, VRAM, RAM, and `unifiedMemory`) into a hardware tier (`cpu-tiny`, `compact`, `standard`, `heavy`, or `unified-max`) and compute backend (`rocm`, `cuda`, `vulkan`, or `cpu`).

### Running & Managing AI Services

Models are **not** downloaded during `nixos-rebuild` (`autoPullModels` defaults to `false`). Pull curated Ollama or ComfyUI video models on demand, and switch workflows at runtime with the `ai` CLI (run `ai help` or `ai pull-video --help` anytime in the terminal):

```bash
# Download the spec-curated Ollama models for this host
ai pull

# Download curated Speaches TTS voice packs (defaults: kokoro + piper-all)
ai pull-voices
ai pull-voices --list         # list available packs & defaults
ai pull-voices piper-en       # pull only English Piper voices

# Download curated ComfyUI video model packs (defaults: ltx-video + wan22-5b)
ai pull-video
ai pull-video --list          # list available packs & defaults
ai pull-video wan22-14b       # pull a specific pack on demand

# Show active services and URLs (`ai urls` on client hosts)
ai status

# Switch active workflow at runtime (frees VRAM from unused services)
ai mode code       # text + chat (Open WebUI + SearXNG)
ai mode roleplay   # text + roleplay (SillyTavern) + voice + image
ai mode image      # ComfyUI only (image & video)
ai mode studio     # all enabled AI services
ai mode off        # stop all AI services (e.g. for gaming)

# Start or stop a single category
ai start <text|chat|roleplay|voice|image|video|all>
ai stop  <text|chat|roleplay|voice|image|video|all>
```

### Customizing the AI Config

- **Add models per host** in `hosts/<host>/default.nix` without modifying shared modules:

  ```nix
  amethelune.features.ai = {
    text = {
      modelSets = [ "general" "coding" "embeddings" ]; # or include "roleplay"
      extraModels = [ "deepseek-r1:32b" ];
      # autoPullModels = true; # pull via systemd instead of `ai pull`
      # keepAlive = "15m";
    };
    voice = {
      voicePacks = [ "kokoro" "piper-all" ]; # or "piper-en" for English only
      # extraModels = [ "speaches-ai/piper-en_US-lessac-medium" ];
    };
    video = {
      modelPacks = [ "ltx-video" "wan22-5b" ]; # or include "wan22-14b"
    };
    # rocmOverrideGfx = "11.5.1"; # if needed for AMD ROCm GPUs/APUs
  };
  ```

- **Edit the default model catalog**: update `modelsForSet` in `modules/nixos/features/ai/lib.nix`.
- **Swap service modes or ports**: configure `amethelune.features.ai.{text,chat,roleplay,voice,image,video}` (see `modules/nixos/features/ai/options.nix` for all options).
- **Storage & backups**: data lives under `amethelune.features.ai.storageDir` (`/var/lib/ai` by default). Heavy re-downloadable assets (ComfyUI `models/` & `storage/`, Speaches HuggingFace cache, and `/var/lib/ollama`) are excluded from Borg backups, while Open WebUI data, SillyTavern configs, and ComfyUI `user/` workflows & `output/` are preserved.
