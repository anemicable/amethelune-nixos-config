{ ... }:
{
  imports = [
    ./options.nix
    ./nix.nix
    ./boot.nix
    ./performance.nix
    ./networking.nix
    ./preservation.nix
    ./disko-btrfs-luks.nix
  ];
}
