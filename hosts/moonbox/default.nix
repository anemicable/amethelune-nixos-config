{ ... }:
{
  imports = [
    ../../profiles/roles/workstation.nix
    ../../profiles/hardware/amd-gpu.nix
    ./hardware-configuration.nix
    ./specs.nix
  ];

  # Notice how clean a host definition becomes when boilerplate lives in `lib/mkHost.nix`
  # and reusable modules live under `amethelune.*`.
  amethelune = {
    host.name = "moonbox";

    storage = {
      enable = true;
      device = "/dev/nvme0n1"; # Replace with /dev/disk/by-id/...
      swapSize = "32G";
      fido2Unlock = true;
    };

    boot = {
      secureBoot = false; # Flip to `true` after enrolling keys with `sbctl`
      plymouth = true;
    };
  };
}
