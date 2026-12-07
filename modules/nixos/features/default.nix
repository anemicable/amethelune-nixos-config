{ ... }:
{
  imports = [
    ./gui
    ./ai.nix
    ./gaming.nix
    ./containers.nix
    ./qbittorrent.nix
    ./backups.nix
    ./security
    ./tailscale.nix
  ];
}
