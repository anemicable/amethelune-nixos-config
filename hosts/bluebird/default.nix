{ ... }:
{
  imports = [
    ../../profiles/roles/laptop.nix
    ../../profiles/hardware/amd-gpu.nix
    ./hardware-configuration.nix
    ./specs.nix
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
