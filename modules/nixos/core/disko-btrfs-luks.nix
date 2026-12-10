{ config, lib, ... }:
let
  cfg = config.amethelune.storage;
  btrfsOpts = [
    "compress=zstd:1"
    "noatime"
    "discard=async"
  ];
in
{
  # Reusable, parameterized Disko layout (replaces per-host duplicated disk-partitioning.nix)
  config = lib.mkIf cfg.enable {
    disko.devices = {
      nodev."/" = {
        fsType = "tmpfs";
        mountOptions = [
          "size=25%"
          "mode=755"
          "relatime"
        ];
      };

      disk.main = {
        type = "disk";
        inherit (cfg) device;
        content = {
          type = "gpt";
          partitions = {
            ESP = {
              name = "ESP";
              size = "1G";
              type = "EF00";
              content = {
                type = "filesystem";
                format = "vfat";
                mountpoint = "/boot";
                mountOptions = [ "umask=0077" ];
              };
            };

            luks = {
              size = "100%";
              label = "luks";
              content = {
                type = "luks";
                name = "cryptroot";
                extraOpenArgs = [
                  "--allow-discards"
                  "--perf-no_read_workqueue"
                  "--perf-no_write_workqueue"
                ];
                settings.crypttabExtraOpts = lib.optionals cfg.fido2Unlock [
                  "fido2-device=auto"
                  "token-timeout=10"
                ];
                content = {
                  type = "btrfs";
                  extraArgs = [
                    "-L"
                    "nixos"
                    "-f"
                  ];
                  subvolumes = {
                    "/nix" = {
                      mountpoint = "/nix";
                      mountOptions = [ "subvol=nix" ] ++ btrfsOpts;
                    };
                    "/persist" = {
                      mountpoint = "/persist";
                      mountOptions = [ "subvol=persist" ] ++ btrfsOpts;
                    };
                    "/swap" = {
                      mountpoint = "/swap";
                      swap.swapfile.size = cfg.swapSize;
                    };
                  };
                };
              };
            };
          };
        };
      };
    };

    # Ensure USB HID drivers are available in initrd for FIDO2 security keys & USB keyboards
    boot.initrd.availableKernelModules = lib.optionals cfg.fido2Unlock [
      "usbhid"
      "hid_generic"
    ];

    fileSystems."/nix".neededForBoot = true;
    fileSystems."/persist".neededForBoot = true;
  };
}
