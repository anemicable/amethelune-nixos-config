{ ... }:
{
  imports = [
    ./gui
    ./ai
    ./android.nix
    ./gaming.nix
    ./containers.nix
    ./postgresql.nix
    ./qbittorrent.nix
    ./backups.nix
    ./cloud.nix
    ./security
    ./tailscale.nix
    ./vpn.nix
  ];
}
