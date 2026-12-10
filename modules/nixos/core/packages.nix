{ pkgs, ... }:
{
  # Allow running unpatched dynamically-linked binaries (helpful for dev tools & AI wheels)
  programs.nix-ld.enable = true;

  # Core system, diagnostics, networking & Nix CLI utilities (GUI apps live in features/home)
  environment.systemPackages = with pkgs; [
    # Core CLI
    git
    vim
    neovim
    htop
    btop
    curl
    wget
    ripgrep
    fd
    fzf
    bat
    eza
    jq
    tree
    unzip
    p7zip
    fastfetch
    just

    # System diagnostics
    lsof
    strace
    ltrace
    pciutils
    usbutils
    lm_sensors
    speedtest-cli

    # Networking & process tools
    nmap
    tcpdump
    dig
    whois
    killall

    # Nix & secrets tooling
    nix-tree
    nix-output-monitor
    openssl
    sops
    age
  ];
}
