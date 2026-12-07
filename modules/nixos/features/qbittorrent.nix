{ config, lib, ... }:
let
  cfg = config.amethelune.features.downloads.qbittorrent;
  user = config.amethelune.user.name;
in
{
  options.amethelune.features.downloads.qbittorrent.enable =
    lib.mkEnableOption "qBittorrent headless daemon and WebUI";

  config = lib.mkIf cfg.enable {
    users.users.qbittorrent = {
      isSystemUser = true;
      group = "qbittorrent";
      extraGroups = [ "media" ];
    };
    users.users.${user}.extraGroups = [ "qbittorrent" ];

    services.qbittorrent = {
      enable = true;
      user = "qbittorrent";
      group = "qbittorrent";
      webuiPort = 8081;
      openFirewall = false;

      serverConfig = {
        LegalNotice.Accepted = true;

        Preferences = {
          WebUI = {
            Username = user;
            LocalHostAuth = false;
          };

          Downloads = {
            SavePath = "/srv/torrents";
            TempPathEnabled = true;
            TempPath = "/srv/torrents/.incomplete";
            ScanDirV2 = ''{"/home/${user}/Downloads/Torrents/Incoming": 1}'';
            DeleteTorrentFilesOnCompletion = true;
          };
        };
      };
    };

    systemd.tmpfiles.rules = [
      "d /srv/torrents 2770 qbittorrent qbittorrent -"
      "d /srv/torrents/.incomplete 2770 qbittorrent qbittorrent -"
      "d /srv/torrents/Incoming 2770 qbittorrent qbittorrent -"
      "d /home/${user}/Downloads 0755 ${user} users -"
      "L+ /home/${user}/Downloads/Torrents - - - - /srv/torrents"
    ];

    preservation.preserveAt."/persist".directories = lib.mkIf config.amethelune.preservation.enable [
      {
        directory = "/srv/torrents";
        user = "qbittorrent";
        group = "qbittorrent";
        mode = "2770";
      }
    ];
  };
}
