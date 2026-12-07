{ ... }:
{
  imports = [
    ./gui
    ./ai.nix
    ./gaming.nix
    ./containers.nix
    ./qbittorrent.nix
    ./security
    ./tailscale.nix
  ];
}
