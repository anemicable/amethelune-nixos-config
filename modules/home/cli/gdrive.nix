{
  osConfig,
  lib,
  pkgs,
  ...
}:
let
  cfg = osConfig.amethelune.features.cloud.gdrive;
  mountPoint = lib.escapeShellArg cfg.mountPoint;
  remote = lib.escapeShellArg "${cfg.remoteName}:";
in
{
  config = lib.mkIf cfg.enable {
    home.packages = [ pkgs.rclone ];

    systemd.user.services.rclone-gdrive = {
      Unit = {
        Description = "Mount Google Drive (${cfg.remoteName}) via rclone";
        After = [ "network-online.target" ];
        Wants = [ "network-online.target" ];
        ConditionPathExists = "%h/.config/rclone/rclone.conf";
      };

      Service = {
        Type = "notify";
        Environment = [
          "PATH=/run/wrappers/bin:${
            lib.makeBinPath [
              pkgs.fuse3
              pkgs.coreutils
            ]
          }"
        ];
        ExecStartPre = "${pkgs.coreutils}/bin/mkdir -p ${mountPoint}";
        ExecStart = lib.concatStringsSep " " [
          "${pkgs.rclone}/bin/rclone mount ${remote} ${mountPoint}"
          "--vfs-cache-mode full"
          "--vfs-cache-max-size ${lib.escapeShellArg cfg.vfsCacheMaxSize}"
          "--vfs-cache-max-age ${lib.escapeShellArg cfg.vfsCacheMaxAge}"
          "--vfs-read-chunk-size 32M"
          "--dir-cache-time 5m"
          "--poll-interval 1m"
          "--cache-dir %C/rclone"
        ];
        ExecStop = "/run/wrappers/bin/fusermount3 -uz ${mountPoint}";
        Restart = "on-failure";
        RestartSec = "10s";
      };

      Install = {
        WantedBy = [ "default.target" ];
      };
    };
  };
}
