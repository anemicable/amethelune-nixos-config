#!/usr/bin/env python3
"""Modern, categorized CLI software inventory explorer for Amethelune NixOS.

Discovers software across NixOS system packages, Home Manager, nix profile,
Flatpak, user binaries (~/.local/bin), language tools (uv, pipx, cargo, npm),
AppImages, Docker/Podman images, and Ollama models.

Usage:
  ./scripts/software.py [OPTIONS]
  just software [OPTIONS]
"""

from __future__ import annotations

import argparse
import concurrent.futures
import dataclasses
import json
import os
import re
import shutil
import signal
import socket
import subprocess
import sys
import tempfile
from collections import defaultdict
from pathlib import Path
from typing import Any


# ---------------------------------------------------------------------------
# Styling & Theme
# ---------------------------------------------------------------------------


class Theme:
    def __init__(self, use_color: bool, use_icons: bool) -> None:
        self.use_color = use_color
        self.use_icons = use_icons

        if use_color:
            self.BOLD = "\033[1m"
            self.DIM = "\033[2m"
            self.ITALIC = "\033[3m"
            self.RESET = "\033[0m"
            # Vibrant modern palette (works great on dark terminals like Ghostty)
            self.CYAN = "\033[38;5;87m"
            self.BLUE = "\033[38;5;75m"
            self.INDIGO = "\033[38;5;111m"
            self.MAGENTA = "\033[38;5;177m"
            self.PINK = "\033[38;5;212m"
            self.GREEN = "\033[38;5;114m"
            self.TEAL = "\033[38;5;80m"
            self.YELLOW = "\033[38;5;221m"
            self.ORANGE = "\033[38;5;215m"
            self.RED = "\033[38;5;203m"
            self.GRAY = "\033[38;5;244m"
            self.WHITE = "\033[38;5;255m"
        else:
            self.BOLD = self.DIM = self.ITALIC = self.RESET = ""
            self.CYAN = self.BLUE = self.INDIGO = self.MAGENTA = ""
            self.PINK = self.GREEN = self.TEAL = self.YELLOW = ""
            self.ORANGE = self.RED = self.GRAY = self.WHITE = ""

    def icon(self, glyph: str, fallback: str = "") -> str:
        return glyph if self.use_icons else fallback


# ---------------------------------------------------------------------------
# Data Model
# ---------------------------------------------------------------------------


@dataclasses.dataclass
class SoftwareItem:
    name: str
    version: str
    source: str  # sys, hm, nix-profile, flatpak, local, uv, cargo, npm, appimage, docker, ollama
    category: str
    kind: str  # GUI, CLI, MODEL, IMAGE, ASSET
    path: str = ""
    extra: str = ""  # e.g. flathub app id, file size, origin
    bins: list[str] = dataclasses.field(default_factory=list)
    desktop_name: str = ""
    desktop_comment: str = ""
    description: str = ""


SOURCE_META: dict[str, tuple[str, str, str]] = {
    # key: (Display Label, Nerd Icon, Color attr name)
    "hm": ("Home Manager", "󰋜", "MAGENTA"),
    "sys": ("NixOS System", "", "BLUE"),
    "nix-profile": ("Nix Profile", "󱄅", "CYAN"),
    "flatpak": ("Flatpak", "", "TEAL"),
    "local": ("Local Bin", "󰆍", "GREEN"),
    "uv": ("uv Tools", "󰌠", "YELLOW"),
    "pipx": ("pipx", "󰌠", "YELLOW"),
    "cargo": ("Cargo", "󱘗", "ORANGE"),
    "npm": ("npm Global", "", "RED"),
    "appimage": ("AppImage", "󰣆", "PINK"),
    "ollama": ("Ollama Models", "󰚩", "INDIGO"),
    "docker": ("Docker Images", "", "CYAN"),
}

CATEGORY_META: dict[str, tuple[str, str]] = {
    # Category: (Nerd Icon, Color attr name)
    "Browsers": ("󰖟", "CYAN"),
    "IDEs & Editors": ("", "MAGENTA"),
    "CLI & Shell": ("", "GREEN"),
    "Dev & Runtimes": ("󰅩", "BLUE"),
    "Gaming": ("󰊗", "PINK"),
    "AI & ML": ("󰚩", "INDIGO"),
    "Media & Office": ("󰎁", "ORANGE"),
    "Communication": ("󰭹", "TEAL"),
    "Desktop & GUI": ("󰍹", "MAGENTA"),
    "Containers & Cloud": ("", "CYAN"),
    "Security & Net": ("󰒃", "YELLOW"),
    "System & Nix": ("", "BLUE"),
    "Fonts & Themes": ("󰛖", "GRAY"),
    "Other": ("󰏗", "GRAY"),
}

# Ordered keyword/pattern rules for categorizing packages
CATEGORY_RULES: list[tuple[str, tuple[str, ...]]] = [
    (
        "Browsers",
        (
            "firefox",
            "brave",
            "vivaldi",
            "chrome",
            "chromium",
            "helium",
            "librewolf",
            "zen-browser",
            "qutebrowser",
            "tor-browser",
            "epiphany",
            "midori",
        ),
    ),
    (
        "IDEs & Editors",
        (
            "neovim",
            "nvim",
            "vim",
            "vscode",
            "code",
            "vscodium",
            "pycharm",
            "intellij",
            "jetbrains",
            "android-studio",
            "dbeaver",
            "zed",
            "helix",
            "emacs",
            "nano",
            "micro",
            "kate",
            "sublime",
            "cursor",
            "antigravity",
        ),
    ),
    (
        "Gaming",
        (
            "steam",
            "lutris",
            "mangohud",
            "gamescope",
            "gamemode",
            "wine",
            "proton",
            "umu-",
            "heroic",
            "bottles",
            "retroarch",
            "vkbasalt",
            "dxvk",
            "prism-launcher",
            "prismlauncher",
            "minecraft",
        ),
    ),
    (
        "AI & ML",
        (
            "ollama",
            "comfyui",
            "open-webui",
            "lmstudio",
            "llama",
            "whisper",
            "pytorch",
            "cuda",
            "rocm",
            "huggingface",
            "aichat",
            "aider",
            "claude",
            "ai",
            "ai-pull-models",
        ),
    ),
    (
        "Communication",
        (
            "discord",
            "vesktop",
            "telegram",
            "signal",
            "slack",
            "element",
            "thunderbird",
            "zoom",
            "teams",
            "matrix",
            "weechat",
            "irssi",
        ),
    ),
    (
        "Media & Office",
        (
            "vlc",
            "mpv",
            "feh",
            "imv",
            "sxiv",
            "libreoffice",
            "obsidian",
            "ffmpeg",
            "obs-studio",
            "gimp",
            "inkscape",
            "blender",
            "kdenlive",
            "audacity",
            "spotify",
            "yt-dlp",
            "imagemagick",
            "zathura",
            "evince",
            "calibre",
            "loupe",
            "swappy",
            "grim",
            "slurp",
            "wl-clipboard",
            "playerctl",
            "pavucontrol",
            "easyeffects",
            "cava",
        ),
    ),
    (
        "Containers & Cloud",
        (
            "docker",
            "podman",
            "containerd",
            "buildah",
            "skopeo",
            "kubectl",
            "helm",
            "k9s",
            "rclone",
            "awscli",
            "gcloud",
            "terraform",
            "ansible",
            "tailscale",
            "vagrant",
            "qemu",
            "libvirt",
            "virt-manager",
            "distrobox",
        ),
    ),
    (
        "Security & Net",
        (
            "sops",
            "age",
            "openssl",
            "gnupg",
            "gpg",
            "bitwarden",
            "keepass",
            "1password",
            "nmap",
            "tcpdump",
            "wireshark",
            "dig",
            "bind",
            "whois",
            "curl",
            "wget",
            "openssh",
            "ssh",
            "wireguard",
            "nftables",
            "iptables",
            "firewall",
            "cryptsetup",
            "sbctl",
            "lanzaboote",
            "speedtest",
            "iperf",
            "netcat",
            "socat",
            "mtr",
            "traceroute",
            "iproute",
            "ethtool",
            "networkmanager",
            "wpa_supplicant",
            "iwd",
            "qbittorrent",
            "transmission",
            "aria2",
            "rsync",
            "borg",
            "borgbackup",
            "restic",
            "iputils",
            "libressl",
            "mkpasswd",
            "hostname",
        ),
    ),
    (
        "Dev & Runtimes",
        (
            "python",
            "uv",
            "poetry",
            "ruff",
            "pip",
            "dbt",
            "rust",
            "cargo",
            "rustc",
            "node",
            "npm",
            "pnpm",
            "yarn",
            "bun",
            "deno",
            "go-",
            "golang",
            "gcc",
            "clang",
            "llvm",
            "cmake",
            "meson",
            "ninja",
            "gnumake",
            "make",
            "pkg-config",
            "jdk",
            "openjdk",
            "dotnet",
            "sqlite",
            "postgresql",
            "mysql",
            "redis",
            "duckdb",
            "git",
            "gh",
            "glab",
            "lazygit",
            "delta",
            "difftastic",
            "just",
            "direnv",
            "nix-direnv",
            "devenv",
            "pre-commit",
            "shellcheck",
            "shfmt",
            "statix",
            "deadnix",
            "nixfmt",
            "herdr",
            "adb",
            "android-tools",
            "perl",
        ),
    ),
    (
        "CLI & Shell",
        (
            "zsh",
            "bash",
            "fish",
            "nushell",
            "tmux",
            "zellij",
            "screen",
            "ripgrep",
            "fd",
            "bat",
            "eza",
            "lsd",
            "fzf",
            "jq",
            "yq",
            "atuin",
            "zoxide",
            "starship",
            "powerlevel10k",
            "tree",
            "unzip",
            "zip",
            "p7zip",
            "zstd",
            "gzip",
            "xz",
            "tar",
            "gnutar",
            "gnused",
            "gawk",
            "gnugrep",
            "findutils",
            "coreutils",
            "diffutils",
            "patch",
            "less",
            "file",
            "which",
            "man-db",
            "tldr",
            "tealdeer",
            "fastfetch",
            "neofetch",
            "khal",
            "yazi",
            "ranger",
            "lf",
            "mc",
            "scrub-torrents",
            "killall",
            "psmisc",
            "procps",
            "bc",
            "pv",
            "entr",
            "watchexec",
            "hyperfine",
            "dust",
            "duf",
            "ncdu",
        ),
    ),
    (
        "Desktop & GUI",
        (
            "niri",
            "hyprland",
            "sway",
            "ghostty",
            "alacritty",
            "kitty",
            "wezterm",
            "foot",
            "quickshell",
            "dms",
            "dank",
            "matugen",
            "waybar",
            "rofi",
            "fuzzel",
            "wofi",
            "dunst",
            "mako",
            "swaync",
            "swww",
            "hyprpaper",
            "flatseal",
            "libnotify",
            "xdg-",
            "xwayland",
            "wayland",
            "wlroots",
            "nautilus",
            "thunar",
            "dolphin",
            "nemo",
            "pcmanfm",
            "gparted",
            "blueman",
            "polkit",
            "gnome-",
            "kde-",
            "qt",
            "gtk",
            "dconf",
            "gsettings",
            "cliphist",
            "wlogout",
            "swaylock",
            "hyprlock",
            "brightnessctl",
            "dux-greeter",
            "plymouth",
        ),
    ),
    (
        "Fonts & Themes",
        (
            "font",
            "nerd-font",
            "noto-",
            "jetbrains-mono",
            "fira-",
            "hack-",
            "inter-",
            "icon-theme",
            "sound-theme",
            "cursor",
            "papirus",
            "bibata",
            "catppuccin",
            "adwaita",
            "breeze",
            "arc-theme",
            "colloid",
        ),
    ),
    (
        "System & Nix",
        (
            "btop",
            "htop",
            "nvtop",
            "iotop",
            "lsof",
            "strace",
            "ltrace",
            "pciutils",
            "usbutils",
            "lm-sensors",
            "lm_sensors",
            "smartmontools",
            "nvme-cli",
            "hdparm",
            "btrfs-progs",
            "e2fsprogs",
            "dosfstools",
            "ntfs3g",
            "parted",
            "util-linux",
            "kmod",
            "systemd",
            "dbus",
            "udev",
            "nix",
            "nix-",
            "nixos-",
            "nh",
            "nvd",
            "home-manager",
            "flatpak",
            "kexec",
            "efibootmgr",
            "grub",
            "fwupd",
            "pipewire",
            "wireplumber",
            "alsa",
            "pulseaudio",
            "bluez",
            "cups",
            "sudo",
            "shadow",
            "pam",
            "glibc",
            "acl",
            "attr",
            "kbd",
            "tzdata",
            "mesa",
            "vulkan",
            "amdgpu",
            "lact",
            "corectrl",
            "lvm2",
            "fuse",
            "udisks",
            "scx-loader",
            "rtkit",
            "bolt",
            "clinfo",
            "libva-utils",
            "accountsservice",
            "mtools",
        ),
    ),
]

# Curated short explanations for common NixOS / Linux packages
PACKAGE_DESCRIPTIONS: dict[str, str] = {
    # Browsers
    "firefox": "Open-source web browser by Mozilla",
    "brave": "Privacy-focused Chromium web browser with built-in ad blocker",
    "vivaldi": "Power-user customizable Chromium web browser",
    "google chrome": "Google's Chromium-based web browser",
    "chromium": "Open-source web browser project",
    # IDEs & Editors
    "neovim": "Hyperextensible Vim-based terminal text editor",
    "vim": "Classic modal terminal text editor",
    "code": "Visual Studio Code IDE",
    "vscode": "Visual Studio Code IDE",
    "vscodium": "Telemetry-free build of VS Code",
    "pycharm": "JetBrains Python IDE",
    "android-studio": "Official IDE for Android app development",
    "dbeaver-bin": "Universal SQL & database GUI client",
    "antigravity-hub": "Antigravity AI development hub",
    "zed": "High-performance GPU-accelerated code editor",
    "helix": "Post-modern modal terminal text editor",
    "nano": "Simple terminal text editor",
    # Gaming
    "steam": "PC gaming storefront, launcher & Proton runtime",
    "steam-run": "FHS compatibility wrapper for running Linux binaries/games",
    "lutris": "Open-source game manager for Wine, Proton & emulators",
    "mangohud": "Vulkan/OpenGL performance & FPS overlay",
    "gamescope": "SteamOS micro-compositor for upscaling & frame pacing",
    "gamemode": "Daemon to optimize Linux performance during gameplay",
    "wine": "Compatibility layer for running Windows applications",
    "umu-launcher": "Unified launcher for running non-Steam games with Proton",
    # AI & ML
    "ollama": "Local LLM runner and model server",
    "ai": "Local AI helper CLI wrapper",
    "ai-pull-models": "Script to pull configured local AI models",
    "comfyui": "Node-based Stable Diffusion / image generation UI",
    "open-webui": "Self-hosted web interface for local LLMs",
    # Communication
    "discord": "Voice, video, and text chat platform",
    "telegram-desktop": "Fast, cloud-based messaging desktop app",
    "signal-desktop": "End-to-end encrypted messaging app",
    "slack": "Team messaging and collaboration app",
    # Media & Office
    "vlc": "Versatile cross-platform media player",
    "mpv": "Minimalist, scriptable video player",
    "feh": "Fast, lightweight image viewer for X11/Wayland",
    "libreoffice": "Full open-source office suite (Docs, Sheets, Slides)",
    "cava": "Cross-platform terminal audio visualizer",
    "ffmpeg": "Swiss-army knife CLI for audio/video conversion",
    "obs-studio": "Screen recording and live streaming studio",
    "pavucontrol": "PulseAudio / PipeWire volume control GUI",
    "playerctl": "CLI controller for MPRIS media players",
    # Desktop & GUI
    "niri": "Scrollable-tiling Wayland compositor",
    "ghostty": "Fast, GPU-accelerated native terminal emulator",
    "quickshell": "QtQuick-based toolkit for building custom Wayland shells",
    "dms-shell": "DankMaterialShell desktop shell for Wayland",
    "matugen": "Material You dynamic color palette generator from wallpapers",
    "flatseal": "GUI permission manager for Flatpak apps",
    "nautilus": "GNOME Files graphical file manager",
    "blueman": "GTK Bluetooth device manager",
    "fcitx5-with-addons": "Flexible input method framework (multilingual/IME)",
    "libnotify": "Desktop notification sender (notify-send)",
    "xdg-user-dirs": "Manages standard user directories (Downloads, Documents, etc.)",
    "xdg-utils": "Desktop integration CLI tools (xdg-open, xdg-mime)",
    "xwayland-satellite": "Rootless XWayland support for Wayland compositors",
    "wl-clipboard": "Wayland clipboard CLI utilities (wl-copy / wl-paste)",
    "cliphist": "Wayland clipboard history manager",
    "dux-greeter": "Graphical login greeter",
    "plymouth": "Graphical boot splash screen",
    "brightnessctl": "CLI tool for display & keyboard backlight control",
    # Containers & Cloud
    "docker": "Container engine for building and running OCI containers",
    "docker-compose": "Multi-container Docker application orchestrator",
    "podman": "Daemonless OCI container engine",
    "rclone": "CLI tool to sync & mount cloud storage (Google Drive, S3, etc.)",
    "tailscale": "Zero-config WireGuard mesh VPN",
    "kubectl": "Kubernetes cluster command-line tool",
    # Dev & Runtimes
    "git": "Distributed version control system",
    "python3": "Python programming language runtime",
    "uv": "Ultra-fast Python package & project manager (by Astral)",
    "poetry": "Python dependency & packaging manager",
    "ruff": "Extremely fast Python linter and formatter",
    "dbt": "Data build tool for SQL analytics transformations",
    "just": "Modern command runner (alternative to Make)",
    "direnv": "Auto-loads per-directory shell environments & Nix devShells",
    "nix-direnv": "Fast, persistent Nix integration for direnv",
    "herdr-core": "Herdr core CLI runtime",
    "herdr-app": "Herdr desktop application",
    "android-tools": "Android CLI tools (adb, fastboot)",
    "perl": "Perl scripting language runtime",
    # CLI & Shell
    "zsh": "Extensible interactive Unix shell",
    "bash": "GNU Bourne-Again Shell",
    "tmux": "Terminal multiplexer for persistent split sessions",
    "ripgrep": "Blazing-fast recursive regex search (rg)",
    "fd": "Fast, user-friendly alternative to find",
    "bat": "cat clone with syntax highlighting & Git integration",
    "eza": "Modern, colorful replacement for ls",
    "fzf": "General-purpose interactive fuzzy finder",
    "jq": "Lightweight CLI JSON processor",
    "atuin": "Encrypted, searchable shell history (Ctrl-R)",
    "fastfetch": "Fast system information display tool",
    "tree": "Displays directory contents as an indented tree",
    "khal": "CLI & TUI calendar application",
    "scrub-torrents": "Auto-moves .torrent files from Downloads to Torrent-Files",
    "unzip": "ZIP archive extractor",
    "p7zip": "7-Zip high-compression archive utility",
    "zstd": "Fast lossless compression utility",
    "gzip": "GNU zip compression utility",
    "xz": "LZMA/XZ compression utility",
    "gnutar": "GNU tar archiving utility",
    "gnused": "GNU stream editor for text filtering",
    "gawk": "GNU awk pattern scanning & text processing language",
    "gnugrep": "GNU pattern search utility",
    "findutils": "GNU file search utilities (find, xargs)",
    "coreutils": "Core GNU file, shell & text utilities",
    "coreutils-full": "Full suite of GNU core utilities",
    "diffutils": "File comparison utilities (diff, cmp)",
    "less": "Terminal text pager",
    "file": "Detects file types via magic numbers",
    "which": "Locates executables in PATH",
    "man-db": "Manual page reader (man)",
    "psmisc": "Process utilities (killall, fuser, pstree)",
    "procps": "Process monitoring tools (ps, top, free, pgrep)",
    # Security & Net
    "sops": "Secrets encryption tool for YAML/JSON/ENV files",
    "age": "Modern, simple file encryption tool",
    "openssl": "TLS/SSL cryptography toolkit & CLI",
    "gnupg": "GNU Privacy Guard for OpenPGP encryption & signing",
    "openssh": "SSH client and server for secure remote access",
    "nmap": "Network discovery and security port scanner",
    "tcpdump": "CLI network packet capture analyzer",
    "bind": "DNS lookup utilities (dig, host, nslookup)",
    "whois": "Domain & IP registration lookup tool",
    "curl": "CLI tool for transferring data over HTTP/URLs",
    "wget": "Non-interactive CLI file downloader",
    "speedtest-cli": "CLI internet bandwidth speed test",
    "nftables": "Modern Linux packet filtering & firewall CLI",
    "cryptsetup": "LUKS disk encryption management tool",
    "sbctl": "Secure Boot key manager",
    "networkmanager": "Network connection manager daemon & nmcli",
    "qbittorrent": "Open-source BitTorrent client",
    "rsync": "Fast incremental file transfer & sync tool",
    "borgbackup": "Deduplicating, encrypted backup program",
    "iproute2": "Modern Linux networking tools (ip, ss)",
    "iputils": "Basic networking utilities (ping, tracepath)",
    "libressl": "OpenBSD TLS/crypto utilities (nc)",
    "mkpasswd": "Password hash generator",
    # System & Nix
    "btop": "Modern, visual resource monitor (CPU, RAM, GPU, disk)",
    "htop": "Interactive terminal process viewer",
    "lsof": "Lists open files and network sockets",
    "strace": "System call tracer for debugging binaries",
    "ltrace": "Shared library call tracer",
    "pciutils": "PCI hardware inspection tools (lspci)",
    "usbutils": "USB device inspection tools (lsusb)",
    "lm-sensors": "Hardware temperature, fan & voltage monitor",
    "lm_sensors": "Hardware temperature, fan & voltage monitor",
    "nh": "Yet another Nix CLI helper (pretty diffs & GC)",
    "nix": "Nix declarative package manager",
    "nix-tree": "Interactive TUI to inspect Nix store closure sizes",
    "nix-output-monitor": "Pretty build tree & progress monitor for Nix (nom)",
    "flatpak": "Sandboxed Linux desktop application manager",
    "btrfs-progs": "Btrfs filesystem administration utilities",
    "e2fsprogs": "ext2/3/4 filesystem utilities",
    "dosfstools": "FAT/vFAT filesystem utilities",
    "util-linux": "Essential Linux system utilities (lsblk, mount, fdisk)",
    "systemd": "System and service manager (systemctl, journalctl)",
    "kmod": "Linux kernel module utilities (lsmod, modprobe)",
    "efibootmgr": "UEFI boot entry manager",
    "kexec-tools": "Fast kernel reboot without BIOS/UEFI reset",
    "pipewire": "Modern Linux audio & video routing daemon",
    "wireplumber": "Session & policy manager for PipeWire",
    "bluez": "Official Linux Bluetooth protocol stack",
    "sudo": "Execute commands with elevated privileges",
    "lvm2": "Logical Volume Manager utilities",
    "fuse": "Filesystem in Userspace utilities",
    "udisks": "Disk & removable media management daemon",
    "scx-loader": "sched_ext BPF CPU scheduler loader",
    "clinfo": "OpenCL platform & GPU capability inspector",
    "libva-utils": "VA-API hardware video acceleration info (vainfo)",
    "bolt": "Thunderbolt 3/4 device security manager",
    "glibc": "GNU C standard library",
}

# Nix store derivations that are internal plumbing rather than user software
NIX_SKIP_PATTERNS = (
    re.compile(r"\.desktop$"),
    re.compile(r"^nixos-system-"),
    re.compile(r"^system-path$"),
    re.compile(r"^user-environment$"),
    re.compile(r"^home-manager-path$"),
    re.compile(r"^hm_"),
    re.compile(r"^hm-session-vars"),
    re.compile(r"^home-configuration-reference"),
    re.compile(r"^ld-library-path$"),
    re.compile(r"^etc-"),
    re.compile(r"^unit-"),
    re.compile(r"^X-Restart-Triggers"),
    re.compile(r"^activation-"),
    re.compile(r"^set-environment$"),
    re.compile(r"^nixos-help"),
    re.compile(r"^nixos-version$"),
    re.compile(r"^source$"),
    re.compile(r"^desktops$"),
    re.compile(r"^mime-types$"),
    re.compile(r"^shared-mime-info"),
    re.compile(r"^hicolor-icon-theme"),
    re.compile(r"^gsettings-desktop-schemas"),
    re.compile(r"^tzdata-"),
    re.compile(r"^iana-etc-"),
    re.compile(r"^mailcap-"),
    re.compile(r"^cacert-"),
    re.compile(r"^nss-cacert-"),
)

# Split-output suffixes to strip when normalizing Nix package names
NIX_OUTPUT_SUFFIXES = (
    "-man",
    "-info",
    "-doc",
    "-devdoc",
    "-dev",
    "-bin",
    "-lib",
    "-out",
    "-wrapped",
    "-unwrapped",
    "-static",
    "-debug",
    "-data",
    "-common",
    "-bash-completion",
    "-zsh-completion",
    "-fish-completion",
    "-completions",
    "-py",
    "-s",
)


# ---------------------------------------------------------------------------
# Helpers
# ---------------------------------------------------------------------------


def run_cmd(cmd: list[str], timeout: float = 3.0) -> str | None:
    try:
        proc = subprocess.run(
            cmd,
            stdout=subprocess.PIPE,
            stderr=subprocess.DEVNULL,
            text=True,
            timeout=timeout,
            check=False,
        )
        if proc.returncode == 0:
            return proc.stdout
    except (FileNotFoundError, subprocess.TimeoutExpired, OSError):
        pass
    return None


def human_bytes(num_bytes: int) -> str:
    val = float(num_bytes)
    for unit in ("B", "KiB", "MiB", "GiB", "TiB"):
        if val < 1024.0 or unit == "TiB":
            if unit == "B":
                return f"{int(val)}B"
            return f"{val:.1f} {unit}"
        val /= 1024.0
    return f"{num_bytes}B"


def classify_category(name: str, desktop_categories: str = "") -> str:
    lower = name.lower()
    # Split into identifier tokens (e.g. "com.github.tchx84.Flatseal" -> {"com", "github", "tchx84", "flatseal"})
    tokens = set(re.split(r"[^a-z0-9]+", lower)) - {""}

    for cat, keywords in CATEGORY_RULES:
        for kw in keywords:
            if kw.endswith("-"):
                if lower.startswith(kw) or f"-{kw}" in lower or f"_{kw}" in lower:
                    return cat
            elif len(kw) <= 4 or "-" not in kw and len(kw) <= 5:
                # Short keywords require exact token or exact name match to avoid
                # false positives like "gh" in "ghostty", "git" in "github", "age" in "manpage"
                if kw == lower or kw in tokens:
                    return cat
            else:
                if kw == lower or kw in lower:
                    return cat

    # Fallback: check Freedesktop Categories= from .desktop file
    if desktop_categories:
        dcat = desktop_categories.lower()
        if "game" in dcat:
            return "Gaming"
        if "webbrowser" in dcat:
            return "Browsers"
        if "development" in dcat or "ide" in dcat:
            return "IDEs & Editors"
        if "audiovideo" in dcat or "graphics" in dcat or "office" in dcat:
            return "Media & Office"
        if "network" in dcat or "chat" in dcat or "instantmessaging" in dcat:
            return "Communication"
        if "system" in dcat or "settings" in dcat:
            return "Desktop & GUI"

    return "Other"


def parse_nix_store_name(store_path: str) -> tuple[str, str, bool]:
    """Return (name, version, is_secondary_output) from /nix/store/<hash>-<drv>."""
    base = os.path.basename(store_path.rstrip("/"))
    # Strip 32-char Nix base32 hash prefix + '-'
    if len(base) > 33 and base[32] == "-":
        drv = base[33:]
    else:
        drv = base

    is_secondary = False
    # Repeatedly peel off split-output suffixes
    changed = True
    while changed:
        changed = False
        for suffix in NIX_OUTPUT_SUFFIXES:
            if drv.endswith(suffix) and len(drv) > len(suffix) + 1:
                if suffix in ("-man", "-info", "-doc", "-devdoc", "-dev", "-debug", "-completions", "-bash-completion", "-zsh-completion", "-fish-completion"):
                    is_secondary = True
                drv = drv[: -len(suffix)]
                changed = True
                break

    # Split name and version at first "-<digit>"
    m = re.match(r"^(.+?)-(\d[0-9a-zA-Z._+=-]*)$", drv)
    if m:
        name, version = m.group(1), m.group(2)
    else:
        name, version = drv, ""

    return name, version, is_secondary


def inspect_nix_store_dir(store_path: str) -> tuple[list[str], str, str, str, bool]:
    """Return (bins, desktop_name, desktop_comment, desktop_categories, desktop_is_terminal)."""
    p = Path(store_path)
    bins: list[str] = []
    bin_dir = p / "bin"
    if bin_dir.is_dir():
        try:
            bins = sorted(
                entry.name
                for entry in bin_dir.iterdir()
                if not entry.name.startswith(".")
            )[:12]
        except OSError:
            pass

    desktop_name = ""
    desktop_comment = ""
    desktop_cats = ""
    desktop_is_terminal = False
    apps_dir = p / "share" / "applications"
    if apps_dir.is_dir():
        try:
            for dfile in sorted(apps_dir.glob("*.desktop")):
                text = dfile.read_text(errors="ignore")
                if "NoDisplay=true" in text:
                    continue
                is_term = False
                for line in text.splitlines():
                    if line.startswith("Name=") and not desktop_name:
                        desktop_name = line.split("=", 1)[1].strip()
                    elif line.startswith("Comment=") and not desktop_comment:
                        desktop_comment = line.split("=", 1)[1].strip()
                    elif line.startswith("Categories=") and not desktop_cats:
                        desktop_cats = line.split("=", 1)[1].strip()
                    elif line.strip().lower() == "terminal=true":
                        is_term = True
                if desktop_name:
                    desktop_is_terminal = is_term
                    break
        except OSError:
            pass

    return bins, desktop_name, desktop_comment, desktop_cats, desktop_is_terminal


# ---------------------------------------------------------------------------
# Collectors
# ---------------------------------------------------------------------------


def collect_nix_refs(target_path: str, source: str) -> list[SoftwareItem]:
    if not os.path.exists(target_path):
        return []
    out = run_cmd(["nix-store", "-q", "--references", target_path], timeout=5.0)
    if not out:
        return []

    # Deduplicate by normalized name, preferring primary outputs over -man/-doc
    best: dict[str, tuple[bool, str, str, str]] = {}
    for line in out.splitlines():
        sp = line.strip()
        if not sp.startswith("/nix/store/"):
            continue
        base = os.path.basename(sp)
        drv = base[33:] if len(base) > 33 and base[32] == "-" else base
        if any(pat.search(drv) for pat in NIX_SKIP_PATTERNS):
            continue

        name, version, is_secondary = parse_nix_store_name(sp)
        if not name or any(pat.search(name) for pat in NIX_SKIP_PATTERNS):
            continue

        prev = best.get(name)
        if prev is None:
            best[name] = (is_secondary, sp, version, name)
        else:
            prev_secondary, prev_sp, _, _ = prev
            # Prefer non-secondary, or one that has bin/ or share/applications
            if prev_secondary and not is_secondary:
                best[name] = (is_secondary, sp, version, name)
            elif prev_secondary == is_secondary:
                has_bin_new = os.path.isdir(os.path.join(sp, "bin"))
                has_bin_old = os.path.isdir(os.path.join(prev_sp, "bin"))
                if has_bin_new and not has_bin_old:
                    best[name] = (is_secondary, sp, version, name)

    items: list[SoftwareItem] = []
    for name, (is_secondary, sp, version, _) in best.items():
        # Skip pure docs/manpages if no primary derivation exists
        if is_secondary and not os.path.isdir(os.path.join(sp, "bin")) and not os.path.isdir(os.path.join(sp, "share", "applications")):
            continue

        bins, d_name, d_comment, d_cats, d_is_term = inspect_nix_store_dir(sp)
        cat = classify_category(name, d_cats)

        if d_name and not d_is_term:
            kind = "GUI"
        elif cat == "Fonts & Themes":
            kind = "ASSET"
        elif bins or d_is_term:
            kind = "CLI"
        else:
            kind = "ASSET"

        items.append(
            SoftwareItem(
                name=name,
                version=version,
                source=source,
                category=cat,
                kind=kind,
                path=sp,
                bins=bins,
                desktop_name=d_name,
                desktop_comment=d_comment,
            )
        )
    return items


def collect_home_manager() -> list[SoftwareItem]:
    user = os.environ.get("USER", "")
    candidates = [
        f"/etc/profiles/per-user/{user}",
        os.path.expanduser("~/.nix-profile"),
    ]
    for cand in candidates:
        if not os.path.exists(cand):
            continue
        refs = run_cmd(["nix-store", "-q", "--references", cand], timeout=4.0)
        if not refs:
            continue
        for line in refs.splitlines():
            if "home-manager-path" in line:
                return collect_nix_refs(line.strip(), "hm")
    return []


def collect_nixos_system() -> list[SoftwareItem]:
    return collect_nix_refs("/run/current-system/sw", "sys")


def collect_nix_profile() -> list[SoftwareItem]:
    out = run_cmd(["nix", "profile", "list", "--json"], timeout=4.0)
    if not out:
        return []
    try:
        data = json.loads(out)
    except json.JSONDecodeError:
        return []

    elements = data.get("elements", {})
    items: list[SoftwareItem] = []
    if isinstance(elements, dict):
        entries = elements.items()
    elif isinstance(elements, list):
        entries = [(str(i), el) for i, el in enumerate(elements)]
    else:
        return []

    for key, el in entries:
        if not isinstance(el, dict):
            continue
        store_paths = el.get("storePaths", [])
        sp = store_paths[0] if store_paths else ""
        if sp:
            name, version, _ = parse_nix_store_name(sp)
            bins, d_name, d_comment, d_cats, d_is_term = inspect_nix_store_dir(sp)
        else:
            name, version = key, ""
            bins, d_name, d_comment, d_cats, d_is_term = [], "", "", "", False

        cat = classify_category(name, d_cats)
        kind = "GUI" if (d_name and not d_is_term) else ("CLI" if (bins or d_is_term) else "ASSET")
        items.append(
            SoftwareItem(
                name=name,
                version=version,
                source="nix-profile",
                category=cat,
                kind=kind,
                path=sp,
                extra=el.get("originalUrl", ""),
                bins=bins,
                desktop_name=d_name,
                desktop_comment=d_comment,
            )
        )
    return items


def collect_flatpak() -> list[SoftwareItem]:
    out = run_cmd(
        ["flatpak", "list", "--app", "--columns=name,application,version,origin,description"],
        timeout=4.0,
    )
    if not out:
        return []

    items: list[SoftwareItem] = []
    for line in out.splitlines():
        parts = line.split("\t")
        if len(parts) < 2:
            continue
        display_name = parts[0].strip()
        app_id = parts[1].strip()
        version = parts[2].strip() if len(parts) > 2 else ""
        origin = parts[3].strip() if len(parts) > 3 else ""
        desc = parts[4].strip() if len(parts) > 4 else ""
        if not display_name:
            continue
        cat = classify_category(f"{display_name} {app_id}")
        items.append(
            SoftwareItem(
                name=display_name,
                version=version,
                source="flatpak",
                category=cat,
                kind="GUI",
                path=app_id,
                extra=origin,
                desktop_name=display_name,
                desktop_comment=desc,
                description=desc,
            )
        )
    return items


def collect_local_bins() -> list[SoftwareItem]:
    local_bin = Path.home() / ".local" / "bin"
    if not local_bin.is_dir():
        return []

    items: list[SoftwareItem] = []
    try:
        for entry in sorted(local_bin.iterdir()):
            if entry.name.startswith("."):
                continue
            if entry.is_dir():
                continue
            if not os.access(entry, os.X_OK):
                continue
            try:
                size_str = human_bytes(entry.stat().st_size)
            except OSError:
                size_str = ""
            is_appimage = entry.name.lower().endswith(".appimage")
            src = "appimage" if is_appimage else "local"
            kind = "GUI" if is_appimage else "CLI"
            items.append(
                SoftwareItem(
                    name=entry.name,
                    version="",
                    source=src,
                    category=classify_category(entry.name),
                    kind=kind,
                    path=str(entry),
                    extra=size_str,
                    bins=[entry.name],
                )
            )
    except OSError:
        pass
    return items


def collect_appimages() -> list[SoftwareItem]:
    dirs = [Path.home() / "Applications", Path.home() / "Downloads"]
    items: list[SoftwareItem] = []
    for d in dirs:
        if not d.is_dir():
            continue
        try:
            for entry in sorted(d.iterdir()):
                if entry.is_file() and entry.name.lower().endswith(".appimage"):
                    size_str = human_bytes(entry.stat().st_size)
                    clean_name = re.sub(r"\.AppImage$", "", entry.name, flags=re.IGNORECASE)
                    items.append(
                        SoftwareItem(
                            name=clean_name,
                            version="",
                            source="appimage",
                            category=classify_category(clean_name),
                            kind="GUI",
                            path=str(entry),
                            extra=size_str,
                        )
                    )
        except OSError:
            pass
    return items


def collect_uv_tools() -> list[SoftwareItem]:
    if not shutil.which("uv"):
        return []
    out = run_cmd(["uv", "tool", "list"], timeout=3.0)
    if not out:
        return []
    items: list[SoftwareItem] = []
    for line in out.splitlines():
        if not line or line.startswith("-") or line.startswith(" ") or line.startswith("No tools"):
            continue
        m = re.match(r"^([^\s]+)\s+v?([0-9][^\s]*)", line.strip())
        if m:
            name, ver = m.group(1), m.group(2)
            items.append(
                SoftwareItem(
                    name=name,
                    version=ver,
                    source="uv",
                    category=classify_category(name),
                    kind="CLI",
                )
            )
    return items


def collect_cargo() -> list[SoftwareItem]:
    if not shutil.which("cargo"):
        return []
    out = run_cmd(["cargo", "install", "--list"], timeout=3.0)
    if not out:
        return []
    items: list[SoftwareItem] = []
    for line in out.splitlines():
        if line.startswith(" "):
            continue
        m = re.match(r"^([^\s]+)\s+v([^:\s]+):", line.strip())
        if m:
            name, ver = m.group(1), m.group(2)
            items.append(
                SoftwareItem(
                    name=name,
                    version=ver,
                    source="cargo",
                    category=classify_category(name),
                    kind="CLI",
                )
            )
    return items


def collect_npm() -> list[SoftwareItem]:
    if not shutil.which("npm"):
        return []
    out = run_cmd(["npm", "list", "-g", "--depth=0", "--json"], timeout=3.0)
    if not out:
        return []
    try:
        data = json.loads(out)
    except json.JSONDecodeError:
        return []
    deps = data.get("dependencies", {})
    items: list[SoftwareItem] = []
    for name, info in deps.items():
        ver = info.get("version", "") if isinstance(info, dict) else ""
        items.append(
            SoftwareItem(
                name=name,
                version=ver,
                source="npm",
                category=classify_category(name),
                kind="CLI",
            )
        )
    return items


def collect_ollama() -> list[SoftwareItem]:
    if not shutil.which("ollama"):
        return []
    out = run_cmd(["ollama", "list"], timeout=2.0)
    if not out:
        return []
    items: list[SoftwareItem] = []
    lines = out.splitlines()
    for line in lines[1:]:
        parts = re.split(r"\s{2,}", line.strip())
        if len(parts) >= 3:
            name = parts[0]
            size = parts[2]
            items.append(
                SoftwareItem(
                    name=name,
                    version="",
                    source="ollama",
                    category="AI & ML",
                    kind="MODEL",
                    extra=size,
                )
            )
    return items


def collect_docker() -> list[SoftwareItem]:
    if not shutil.which("docker"):
        return []
    out = run_cmd(
        ["docker", "images", "--format", "{{.Repository}}\t{{.Tag}}\t{{.Size}}"],
        timeout=2.0,
    )
    if not out:
        return []
    items: list[SoftwareItem] = []
    for line in out.splitlines():
        parts = line.split("\t")
        if len(parts) >= 3:
            repo, tag, size = parts[0], parts[1], parts[2]
            if repo == "<none>":
                continue
            items.append(
                SoftwareItem(
                    name=repo,
                    version=tag if tag != "<none>" else "",
                    source="docker",
                    category="Containers & Cloud",
                    kind="IMAGE",
                    extra=size,
                )
            )
    return items


def resolve_description(item: SoftwareItem) -> str:
    lower = item.name.lower()

    # 1. Exact curated description
    if lower in PACKAGE_DESCRIPTIONS:
        return PACKAGE_DESCRIPTIONS[lower]

    # 2. Prefix/variant match in curated descriptions (e.g. "borg-job-..." -> "borgbackup")
    if lower.startswith("borg-job-"):
        return "Automated BorgBackup system backup job wrapper"
    if lower.startswith("nixos-"):
        return "NixOS system management utility"
    if lower.startswith("nix-"):
        return "Nix ecosystem CLI tool"
    for key, desc in PACKAGE_DESCRIPTIONS.items():
        if len(key) >= 4 and (lower.startswith(f"{key}-") or lower.startswith(f"{key}_")):
            return desc

    # 3. Desktop comment or Flatpak description
    if item.description:
        return item.description
    if item.desktop_comment:
        return item.desktop_comment

    # 4. Source/kind-aware smart fallback
    if item.source == "ollama":
        size = f" ({item.extra})" if item.extra else ""
        return f"Local Ollama LLM model{size}"
    if item.source == "docker":
        ver = f":{item.version}" if item.version else ""
        size = f" ({item.extra})" if item.extra else ""
        return f"Docker container image{ver}{size}"
    if item.source == "local":
        size = f" ({item.extra})" if item.extra else ""
        return f"User binary in ~/.local/bin{size}"
    if item.source == "appimage":
        size = f" ({item.extra})" if item.extra else ""
        return f"Standalone AppImage bundle{size}"
    if item.category == "Fonts & Themes":
        if "icon" in lower:
            return "Desktop icon theme"
        if "cursor" in lower:
            return "Mouse cursor theme"
        if "sound" in lower:
            return "Desktop notification & event sound theme"
        return "System font / visual theme asset"
    if item.bins:
        preview = ", ".join(item.bins[:3])
        if len(item.bins) > 3:
            preview += ", …"
        return f"CLI tool providing: {preview}"
    if item.kind == "GUI":
        return f"{item.category} desktop application"
    return f"{item.category} library / system component"


def gather_all(include_extras: bool = True) -> list[SoftwareItem]:
    collectors = [
        collect_home_manager,
        collect_nixos_system,
        collect_nix_profile,
        collect_flatpak,
        collect_local_bins,
        collect_appimages,
        collect_uv_tools,
        collect_cargo,
        collect_npm,
    ]
    if include_extras:
        collectors.extend([collect_ollama, collect_docker])

    all_items: list[SoftwareItem] = []
    with concurrent.futures.ThreadPoolExecutor(max_workers=len(collectors)) as pool:
        futures = [pool.submit(fn) for fn in collectors]
        for fut in concurrent.futures.as_completed(futures):
            try:
                all_items.extend(fut.result())
            except Exception:
                pass

    for it in all_items:
        it.description = resolve_description(it)

    all_items.sort(key=lambda x: (x.category.lower(), x.name.lower(), x.source))
    return all_items


# ---------------------------------------------------------------------------
# Rendering
# ---------------------------------------------------------------------------


def draw_bar(pct: float, width: int = 20) -> str:
    filled = int(round((pct / 100.0) * width))
    filled = max(0, min(width, filled))
    return "█" * filled + "░" * (width - filled)


def source_badge(source: str, t: Theme) -> str:
    label, glyph, color_name = SOURCE_META.get(source, (source, "󰏗", "GRAY"))
    color = getattr(t, color_name, t.GRAY)
    short = {
        "hm": "hm",
        "sys": "sys",
        "nix-profile": "nix",
        "flatpak": "flatpak",
        "local": "local",
        "uv": "uv",
        "pipx": "pipx",
        "cargo": "cargo",
        "npm": "npm",
        "appimage": "appimg",
        "ollama": "ollama",
        "docker": "docker",
    }.get(source, source)
    icon = t.icon(f"{glyph} ", "")
    return f"{color}[{icon}{short}]{t.RESET}"


def kind_badge(kind: str, t: Theme) -> str:
    if kind == "GUI":
        return f"{t.PINK}GUI{t.RESET}"
    if kind == "CLI":
        return f"{t.GREEN}CLI{t.RESET}"
    if kind == "MODEL":
        return f"{t.INDIGO}LLM{t.RESET}"
    if kind == "IMAGE":
        return f"{t.CYAN}IMG{t.RESET}"
    return f"{t.GRAY}LIB{t.RESET}"


def render_header(items: list[SoftwareItem], total_unfiltered: int, t: Theme) -> None:
    host = socket.gethostname()
    title_icon = t.icon("󰏖 ", "")

    # Source breakdown counts
    src_counts: dict[str, int] = defaultdict(int)
    kind_counts: dict[str, int] = defaultdict(int)
    for it in items:
        src_counts[it.source] += 1
        kind_counts[it.kind] += 1

    print()
    print(f"  {t.CYAN}╭─{t.RESET} {t.BOLD}{t.WHITE}{title_icon}Software Inventory{t.RESET} {t.DIM}· {host}{t.RESET}   {t.DIM}│{t.RESET}  {t.BOLD}{t.CYAN}{len(items)}{t.RESET} {t.DIM}items{t.RESET}" + (f" {t.DIM}(of {total_unfiltered}){t.RESET}" if len(items) != total_unfiltered else ""))

    # Source pills line
    pills: list[str] = []
    for src_key in SOURCE_META:
        cnt = src_counts.get(src_key, 0)
        if cnt == 0:
            continue
        label, glyph, color_name = SOURCE_META[src_key]
        color = getattr(t, color_name, t.GRAY)
        icon = t.icon(f"{glyph} ", "")
        pills.append(f"{color}{icon}{label}:{t.RESET} {t.BOLD}{cnt}{t.RESET}")

    if pills:
        # Wrap pills cleanly at 3 per line
        for i in range(0, len(pills), 3):
            chunk = f"  {t.DIM}·{t.RESET}  ".join(pills[i : i + 3])
            print(f"  {t.CYAN}│{t.RESET}  {chunk}")

    # GUI / CLI split
    gui_c = kind_counts.get("GUI", 0)
    cli_c = kind_counts.get("CLI", 0)
    other_c = len(items) - gui_c - cli_c
    split_parts = []
    if gui_c:
        split_parts.append(f"{t.PINK}{t.icon('󰍹 ', '')}GUI:{t.RESET} {gui_c}")
    if cli_c:
        split_parts.append(f"{t.GREEN}{t.icon(' ', '')}CLI:{t.RESET} {cli_c}")
    if other_c:
        split_parts.append(f"{t.GRAY}{t.icon('󰏗 ', '')}Libs/Assets/Models:{t.RESET} {other_c}")
    if split_parts:
        print(f"  {t.CYAN}│{t.RESET}  " + f"   {t.DIM}·{t.RESET}   ".join(split_parts))

    print(f"  {t.CYAN}╰──────────────────────────────────────────────────────────────────────{t.RESET}")
    print()


def render_summary(items: list[SoftwareItem], t: Theme, show_details: bool = False) -> None:
    if not items:
        print(f"  {t.YELLOW}No matching software found.{t.RESET}\n")
        return

    by_cat: dict[str, list[SoftwareItem]] = defaultdict(list)
    for it in items:
        by_cat[it.category].append(it)

    sorted_cats = sorted(by_cat.items(), key=lambda kv: (-len(kv[1]), kv[0]))
    total = len(items)

    if show_details:
        print(f"  {t.BOLD}{'Category':<22} {'Count':>5}  {'Share':>6}   {'Distribution'}{t.RESET}")
    else:
        print(f"  {t.BOLD}{'Category':<22} {'Count':>5}  {'Share':>6}   {'Distribution':<20}  {'Highlights'}{t.RESET}")
    print(f"  {t.DIM}{'─' * 86}{t.RESET}")

    priority = {"flatpak": 0, "hm": 1, "local": 2, "appimage": 2, "uv": 2, "nix-profile": 2, "ollama": 1, "docker": 1, "sys": 3}

    for cat, cat_items in sorted_cats:
        glyph, color_name = CATEGORY_META.get(cat, ("󰏗", "GRAY"))
        color = getattr(t, color_name, t.GRAY)
        icon = t.icon(f"{glyph} ", "")
        cnt = len(cat_items)
        pct = (cnt / total) * 100.0
        bar = draw_bar(pct, 20)

        # Account for visual width of Nerd Font glyph (1-2 cols)
        cat_label = f"{icon}{cat}"
        pad = max(1, 22 - len(cat) - (2 if t.use_icons else 0))

        if show_details:
            print(
                f"  {t.BOLD}{color}{cat_label}{t.RESET}{' ' * pad}"
                f"{t.BOLD}{cnt:>5}{t.RESET}  "
                f"{t.DIM}{pct:>5.1f}%{t.RESET}   "
                f"{color}{bar}{t.RESET}"
            )
            # Deduplicate by package name within category (keeping highest-priority source)
            dedup: dict[str, SoftwareItem] = {}
            for it in sorted(
                cat_items,
                key=lambda x: (0 if x.kind == "GUI" else 1, priority.get(x.source, 9), x.name.lower()),
            ):
                key = it.name.lower()
                if key not in dedup:
                    dedup[key] = it
            dedup_list = list(dedup.values())
            for idx, it in enumerate(dedup_list):
                branch = "└─" if idx == len(dedup_list) - 1 else "├─"
                disp_name = it.name if len(it.name) <= 26 else it.name[:25] + "…"
                desc = it.description or ""
                if len(desc) > 58:
                    desc = desc[:57] + "…"
                print(
                    f"    {t.DIM}{branch}{t.RESET} "
                    f"{t.WHITE}{disp_name:<26}{t.RESET} "
                    f"{kind_badge(it.kind, t)}  "
                    f"{t.DIM}{desc}{t.RESET}"
                )
            print()
        else:
            highlights_sorted = sorted(
                cat_items,
                key=lambda x: (0 if x.kind == "GUI" else 1, priority.get(x.source, 9), x.name.lower()),
            )
            seen_names: list[str] = []
            for h in highlights_sorted:
                if h.name not in seen_names:
                    seen_names.append(h.name)
                if len(seen_names) >= 4:
                    break
            extra_cnt = len({x.name for x in cat_items}) - len(seen_names)
            hl_str = ", ".join(seen_names)
            if extra_cnt > 0:
                hl_str += f" +{extra_cnt}"

            print(
                f"  {color}{cat_label}{t.RESET}{' ' * pad}"
                f"{t.BOLD}{cnt:>5}{t.RESET}  "
                f"{t.DIM}{pct:>5.1f}%{t.RESET}   "
                f"{color}{bar}{t.RESET}  "
                f"{t.DIM}{hl_str}{t.RESET}"
            )

    if not show_details:
        print(f"  {t.DIM}{'─' * 86}{t.RESET}")
        print()
        print(
            f"  {t.DIM}Tips:{t.RESET} "
            f"{t.BOLD}-d{t.RESET} {t.DIM}details + explanations  ·  {t.RESET}"
            f"{t.BOLD}-i{t.RESET} {t.DIM}fuzzy explorer  ·  {t.RESET}"
            f"{t.BOLD}-a{t.RESET} {t.DIM}full table  ·  {t.RESET}"
            f"{t.BOLD}-c <cat>{t.RESET} {t.DIM}filter{t.RESET}"
        )
        print()


def render_detailed(items: list[SoftwareItem], t: Theme) -> None:
    if not items:
        print(f"  {t.YELLOW}No matching software found.{t.RESET}\n")
        return

    by_cat: dict[str, list[SoftwareItem]] = defaultdict(list)
    for it in items:
        by_cat[it.category].append(it)

    sorted_cats = sorted(by_cat.items(), key=lambda kv: (-len(kv[1]), kv[0]))

    for cat, cat_items in sorted_cats:
        glyph, color_name = CATEGORY_META.get(cat, ("󰏗", "GRAY"))
        color = getattr(t, color_name, t.GRAY)
        icon = t.icon(f"{glyph} ", "")
        print(f"  {t.BOLD}{color}{icon}{cat}{t.RESET} {t.DIM}({len(cat_items)}){t.RESET}")
        print(f"  {t.DIM}{'─' * 72}{t.RESET}")

        for idx, it in enumerate(sorted(cat_items, key=lambda x: x.name.lower())):
            branch = "└─" if idx == len(cat_items) - 1 else "├─"
            ver = f"{t.DIM}{it.version}{t.RESET}" if it.version else f"{t.DIM}—{t.RESET}"
            extra = f"  {t.DIM}({it.extra}){t.RESET}" if it.extra else ""
            # Truncate very long package names gently
            disp_name = it.name if len(it.name) <= 30 else it.name[:29] + "…"
            disp_ver = it.version if len(it.version) <= 16 else it.version[:15] + "…"
            ver_col = f"{t.DIM}{disp_ver:<16}{t.RESET}" if disp_ver else f"{t.DIM}{'—':<16}{t.RESET}"
            print(
                f"  {t.DIM}{branch}{t.RESET} "
                f"{t.BOLD}{t.WHITE}{disp_name:<30}{t.RESET} "
                f"{ver_col} "
                f"{kind_badge(it.kind, t)}  "
                f"{source_badge(it.source, t)}{extra}"
            )
        print()


def render_inspect(item: SoftwareItem, t: Theme) -> None:
    glyph, color_name = CATEGORY_META.get(item.category, ("󰏗", "GRAY"))
    color = getattr(t, color_name, t.GRAY)
    src_label, src_glyph, src_color_name = SOURCE_META.get(item.source, (item.source, "󰏗", "GRAY"))
    src_color = getattr(t, src_color_name, t.GRAY)

    print()
    print(f"  {t.BOLD}{t.WHITE}{item.name}{t.RESET}  {kind_badge(item.kind, t)}")
    if item.desktop_name and item.desktop_name.lower() != item.name.lower():
        print(f"  {t.DIM}App Name:{t.RESET}  {item.desktop_name}")
    summary = item.description or item.desktop_comment
    if summary:
        print(f"  {t.DIM}Summary:{t.RESET}   {summary}")
    print(f"  {t.DIM}{'─' * 44}{t.RESET}")
    print(f"  {t.DIM}Category:{t.RESET}  {color}{t.icon(glyph + ' ', '')}{item.category}{t.RESET}")
    print(f"  {t.DIM}Source:{t.RESET}    {src_color}{t.icon(src_glyph + ' ', '')}{src_label}{t.RESET}")
    if item.version:
        print(f"  {t.DIM}Version:{t.RESET}   {item.version}")
    if item.extra:
        print(f"  {t.DIM}Info:{t.RESET}      {item.extra}")
    if item.path:
        print(f"  {t.DIM}Path:{t.RESET}      {t.CYAN}{item.path}{t.RESET}")

    # Live closure / nar size for Nix store paths
    if item.path.startswith("/nix/store/"):
        size_out = run_cmd(["nix", "path-info", "-Sh", item.path], timeout=2.0)
        if size_out:
            parts = size_out.strip().split()
            if len(parts) >= 2:
                closure_size = " ".join(parts[1:])
                print(f"  {t.DIM}Closure:{t.RESET}   {t.YELLOW}{closure_size}{t.RESET}")

    if item.bins:
        bins_str = ", ".join(item.bins)
        print(f"  {t.DIM}Binaries:{t.RESET}  {t.GREEN}{bins_str}{t.RESET}")
    print()


def run_interactive(items: list[SoftwareItem], t: Theme) -> int:
    if not shutil.which("fzf"):
        print("Error: `fzf` is required for --interactive mode.", file=sys.stderr)
        return 1
    if not items:
        print("No software items to explore.", file=sys.stderr)
        return 0

    # Write snapshot to a temporary file so fzf preview is instantaneous
    with tempfile.NamedTemporaryFile("w", suffix=".json", delete=False) as tf:
        snapshot_path = tf.name
        json.dump([dataclasses.asdict(it) for it in items], tf)

    try:
        lines: list[str] = []
        for idx, it in enumerate(items):
            glyph, color_name = CATEGORY_META.get(it.category, ("󰏗", "GRAY"))
            color = getattr(t, color_name, t.GRAY)
            icon = t.icon(f"{glyph} ", "")
            ver = it.version[:14] if it.version else "—"
            disp_name = it.name[:28]
            cat_str = f"{icon}{it.category}"
            line = (
                f"{idx}\t"
                f"{t.BOLD}{t.WHITE}{disp_name:<28}{t.RESET} "
                f"{t.DIM}{ver:<14}{t.RESET} "
                f"{color}{cat_str:<20}{t.RESET} "
                f"{kind_badge(it.kind, t)} "
                f"{source_badge(it.source, t)}"
            )
            lines.append(line)

        script_path = os.path.abspath(__file__)
        plain_flag = "--plain" if not t.use_icons else ""
        color_flag = "--no-color" if not t.use_color else ""
        preview_cmd = f"{sys.executable} {script_path} --_inspect {snapshot_path} {{1}} {plain_flag} {color_flag}"

        fzf_cmd = [
            "fzf",
            "--ansi",
            "--delimiter=\t",
            "--with-nth=2..",
            "--layout=reverse",
            "--border=rounded",
            "--prompt=  Software ❯ ",
            "--header=  Type to filter by name, category, GUI/CLI, or source · Enter to inspect · Esc to quit",
            "--preview",
            preview_cmd,
            "--preview-window=right:46%:wrap:border-rounded",
        ]

        proc = subprocess.run(
            fzf_cmd,
            input="\n".join(lines),
            stdout=subprocess.PIPE,
            text=True,
            check=False,
        )
        if proc.returncode == 0 and proc.stdout.strip():
            sel_idx = int(proc.stdout.strip().split("\t", 1)[0])
            render_inspect(items[sel_idx], t)
        return 0
    finally:
        try:
            os.unlink(snapshot_path)
        except OSError:
            pass


# ---------------------------------------------------------------------------
# CLI Entrypoint
# ---------------------------------------------------------------------------


def build_parser() -> argparse.ArgumentParser:
    p = argparse.ArgumentParser(
        prog="software",
        description="Modern, categorized CLI explorer for installed software on NixOS.",
    )
    p.add_argument("-d", "--details", "-e", "--explain", action="store_true", dest="details", help="Overview dashboard with expanded app list and short explanations")
    p.add_argument("-a", "--all", action="store_true", help="Show full categorized package table with versions & sources")
    p.add_argument("-i", "--interactive", action="store_true", help="Launch interactive fzf fuzzy explorer with live preview")
    p.add_argument("-c", "--category", metavar="NAME", help="Filter by category (substring, case-insensitive)")
    p.add_argument("-s", "--source", metavar="SRC", help="Filter by source (hm, sys, flatpak, local, nix-profile, uv, cargo, npm, appimage, docker, ollama)")
    p.add_argument("-q", "--search", metavar="QUERY", help="Search packages by name, binary, or category")
    p.add_argument("--gui", action="store_true", help="Show GUI applications only")
    p.add_argument("--cli", action="store_true", help="Show CLI tools only")
    p.add_argument("--no-extras", action="store_true", help="Skip Docker images and Ollama models")
    p.add_argument("--json", action="store_true", help="Output machine-readable JSON")
    p.add_argument("--no-color", action="store_true", help="Disable ANSI colors")
    p.add_argument("--plain", action="store_true", help="Disable Nerd Font icons")
    # Internal flag used by fzf preview
    p.add_argument("--_inspect", nargs=2, metavar=("SNAPSHOT", "INDEX"), help=argparse.SUPPRESS)
    return p


def main() -> int:
    if hasattr(signal, "SIGPIPE"):
        signal.signal(signal.SIGPIPE, signal.SIG_DFL)
    args = build_parser().parse_args()

    is_tty = sys.stdout.isatty()
    use_color = (not args.no_color) and (is_tty or bool(args._inspect))
    use_icons = not args.plain
    t = Theme(use_color=use_color, use_icons=use_icons)

    # Fast path for fzf preview subprocess
    if args._inspect:
        snap_file, idx_str = args._inspect
        try:
            with open(snap_file, "r", encoding="utf-8") as f:
                raw = json.load(f)
            item = SoftwareItem(**raw[int(idx_str)])
            render_inspect(item, t)
            return 0
        except Exception as exc:
            print(f"Preview error: {exc}")
            return 1

    all_items = gather_all(include_extras=not args.no_extras)
    items = list(all_items)

    if args.category:
        needle = args.category.lower()
        items = [it for it in items if needle in it.category.lower()]

    if args.source:
        needle = args.source.lower()
        items = [it for it in items if needle in it.source.lower()]

    if args.search:
        needle = args.search.lower()
        items = [
            it
            for it in items
            if needle in it.name.lower()
            or needle in it.category.lower()
            or needle in it.desktop_name.lower()
            or any(needle in b.lower() for b in it.bins)
        ]

    if args.gui and not args.cli:
        items = [it for it in items if it.kind == "GUI"]
    elif args.cli and not args.gui:
        items = [it for it in items if it.kind == "CLI"]

    if args.json:
        print(json.dumps([dataclasses.asdict(it) for it in items], indent=2))
        return 0

    if args.interactive:
        return run_interactive(items, t)

    render_header(items, len(all_items), t)

    if args.details:
        render_summary(items, t, show_details=True)
    elif args.all or bool(args.category or args.source or args.search or args.gui or args.cli):
        render_detailed(items, t)
    else:
        render_summary(items, t, show_details=False)

    return 0


if __name__ == "__main__":
    raise SystemExit(main())
