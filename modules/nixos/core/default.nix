{ ... }:
{
  imports = [
    ./options.nix
    ./nix.nix
    ./boot.nix
    ./hardware.nix
    ./performance.nix
    ./networking.nix
    ./preservation.nix
    ./disko-btrfs-luks.nix
    ./users.nix
    ./locale.nix
    ./fonts.nix
    ./audio.nix
    ./packages.nix
    ./terminal.nix
  ];
}
