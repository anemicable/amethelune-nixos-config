{ lib, config, ... }:
let
  inherit (lib) mkOption mkEnableOption types;
in
{
  # Unified `amethelune.*` namespace replaces the split `systemVars` + `aether` options.
  options.amethelune = {
    host = {
      name = mkOption {
        type = types.str;
        description = "Host name for this machine.";
      };

      formFactor = mkOption {
        type = types.enum [
          "desktop"
          "laptop"
          "server"
        ];
        default = "desktop";
        description = "Physical form factor (drives power management and tuning).";
      };

      stateVersion = mkOption {
        type = types.str;
        default = "26.05";
        description = "NixOS and Home Manager stateVersion.";
      };
    };

    user = {
      name = mkOption {
        type = types.str;
        default = "mistflow";
        description = "Primary user account.";
      };

      flakeDir = mkOption {
        type = types.str;
        default = "/home/${config.amethelune.user.name}/Dev/amethelune-nixos-config";
        description = "Path to the Amethelune flake repository (used by nh).";
      };
    };

    storage = {
      enable = mkEnableOption "Amethelune declarative LUKS + Btrfs + tmpfs-root Disko layout";

      device = mkOption {
        type = types.str;
        default = "/dev/nvme0n1";
        description = "Target disk device (prefer /dev/disk/by-id/...).";
      };

      swapSize = mkOption {
        type = types.str;
        default = "32G";
        description = "Swapfile size on the /swap Btrfs subvolume.";
      };

      fido2Unlock = mkOption {
        type = types.bool;
        default = false;
        description = "Enable FIDO2 token unlock in crypttab.";
      };
    };

    boot = {
      secureBoot = mkEnableOption "Lanzaboote UEFI Secure Boot";
      plymouth = mkEnableOption "Silent graphical boot splash (Plymouth)";
    };

    preservation.enable = mkEnableOption "Ephemeral root with /persist state preservation";

    performance = {
      zram.enable = mkOption {
        type = types.bool;
        default = true;
        description = "Enable compressed zram swap for responsiveness under memory pressure.";
      };

      scx = {
        enable = mkEnableOption "sched_ext (scx) BPF CPU scheduler for desktop responsiveness";
        scheduler = mkOption {
          type = types.enum [
            "scx_lavd"
            "scx_bpfland"
            "scx_rusty"
          ];
          default = "scx_lavd";
          description = "sched_ext scheduler algorithm.";
        };
      };
    };
  };

  config = {
    networking.hostName = config.amethelune.host.name;
    system.stateVersion = config.amethelune.host.stateVersion;
  };
}
