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

## AI System

Amethelune includes a hardware-aware, modular AI stack under `modules/nixos/features/ai/` with two ready-made profiles under `profiles/ai/`:

- **`studio.nix`** (home AI provider, e.g. `moonbox`): runs local **Ollama** (`text`), **Open WebUI + SearXNG** (`chat`), **SillyTavern** (`roleplay`), **Speaches** STT/TTS (`voice`), and **ComfyUI** (`image` / `video`), exposed only over Tailscale when `tailscale.expose = true`.
- **`client.nix`** (thin client, e.g. `bluebird`): disables local inference, points `OLLAMA_HOST` at `client.remoteHost`, and forwards `ai` CLI commands to the provider over Tailscale/SSH.

Modes set to `"auto"` resolve automatically from `amethelune.host.specs` (GPU vendor, VRAM, RAM, and `unifiedMemory`) into a hardware tier (`cpu-tiny`, `compact`, `standard`, `heavy`, or `unified-max`) and compute backend (`rocm`, `cuda`, `vulkan`, or `cpu`).

### Running & Managing AI Services

Models are **not** downloaded during `nixos-rebuild` (`autoPullModels` defaults to `false`). Pull the curated Ollama models on demand, and switch workflows at runtime with the `ai` CLI:

```bash
# Download the spec-curated Ollama models for this host
ai pull

# Show active services and URLs (`ai urls` on client hosts)
ai status

# Switch active workflow at runtime (frees VRAM from unused services)
ai mode code       # text + chat (Open WebUI + SearXNG)
ai mode roleplay   # text + roleplay (SillyTavern) + voice + image
ai mode image      # ComfyUI only
ai mode studio     # all enabled AI services
ai mode off        # stop all AI services (e.g. for gaming)

# Start or stop a single category
ai start <text|chat|roleplay|voice|image|all>
ai stop  <text|chat|roleplay|voice|image|all>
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
    # rocmOverrideGfx = "11.5.1"; # if needed for AMD ROCm GPUs/APUs
  };
  ```

- **Edit the default model catalog**: update `modelsForSet` in `modules/nixos/features/ai/lib.nix`.
- **Swap service modes or ports**: configure `amethelune.features.ai.{text,chat,roleplay,voice,image,video}` (see `modules/nixos/features/ai/options.nix` for all options).
- **Storage & backups**: data lives under `amethelune.features.ai.storageDir` (`/var/lib/ai` by default). Heavy re-downloadable assets (ComfyUI `models/` & `storage/`, Speaches HuggingFace cache, and `/var/lib/ollama`) are excluded from Borg backups, while Open WebUI data, SillyTavern configs, and ComfyUI `user/` workflows & `output/` are preserved.
