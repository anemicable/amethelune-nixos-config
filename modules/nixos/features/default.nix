{ ... }:
{
  imports = [
    ./gui
    ./ai
    ./gaming.nix
    ./containers.nix
    ./qbittorrent.nix
    ./backups.nix
    ./security
    ./tailscale.nix
  ];
}
