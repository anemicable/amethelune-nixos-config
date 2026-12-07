{ ... }:
{
  imports = [
    ../../profiles/laptop.nix
    # ./hardware-configuration.nix  # Add after running `nixos-generate-config`
  ];

  amethelune = {
    host.name = "bluebird";

    storage = {
      enable = true;
      device = "/dev/nvme0n1"; # Replace with /dev/disk/by-id/...
      swapSize = "16G";
      fido2Unlock = true;
    };

    boot = {
      secureBoot = false;
      plymouth = true;
    };
  };
}
