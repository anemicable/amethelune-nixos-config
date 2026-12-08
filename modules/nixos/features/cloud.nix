{ config, lib, ... }:
let
  cfg = config.amethelune.features.cloud.gdrive;
  user = config.amethelune.user.name;
in
{
  options.amethelune.features.cloud.gdrive = {
    enable = lib.mkEnableOption "Google Drive FUSE mount via rclone";

    remoteName = lib.mkOption {
      type = lib.types.str;
      default = "gdrive";
      description = "Name of the Google Drive remote configured in ~/.config/rclone/rclone.conf.";
    };

    mountPoint = lib.mkOption {
      type = lib.types.str;
      default = "/home/${user}/GoogleDrive";
      description = "Local directory where Google Drive is mounted.";
    };

    vfsCacheMaxSize = lib.mkOption {
      type = lib.types.str;
      default = "10G";
      description = "Maximum local disk space used by rclone's VFS cache.";
    };

    vfsCacheMaxAge = lib.mkOption {
      type = lib.types.str;
      default = "24h";
      description = "Maximum age of cached files before eviction from rclone's VFS cache.";
    };
  };

  config = lib.mkIf cfg.enable {
    programs.fuse.userAllowOther = true;

    # Never traverse the FUSE mount during Borg backups of /persist
    amethelune.features.backups.borg.extraExcludes = [
      cfg.mountPoint
      "/persist${cfg.mountPoint}"
    ];
  };
}
