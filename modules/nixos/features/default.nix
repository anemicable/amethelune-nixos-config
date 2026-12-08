{ ... }:
{
  imports = [
    ./gui
    ./ai
    ./gaming.nix
    ./containers.nix
    ./qbittorrent.nix
    ./backups.nix
    ./cloud.nix
    ./security
    ./tailscale.nix
  ];
}
