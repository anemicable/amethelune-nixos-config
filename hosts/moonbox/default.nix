{ ... }:
{
  imports = [
    ../../profiles/workstation.nix
    # ./hardware-configuration.nix  # Add after running `nixos-generate-config`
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

    features.ai.acceleration = "rocm";
  };
}
