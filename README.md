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
│   ├── desktop.nix          # Shared Wayland desktop defaults
│   ├── workstation.nix      # Desktop + full AI + gaming
│   └── laptop.nix           # Desktop + laptop power management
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
