{
  config,
  osConfig,
  lib,
  pkgs,
  ...
}:
let
  hasGui = osConfig.amethelune.features.gui.enable;
  configDir = "${config.home.homeDirectory}/.config";
  flakeDir = osConfig.amethelune.user.flakeDir;

  mkVivaldiProfile =
    {
      id,
      name,
      comment,
    }:
    {
      inherit name comment;
      exec = "vivaldi --user-data-dir=${configDir}/vivaldi-${id} --class=vivaldi-${id} %U";
      icon = "${flakeDir}/assets/icons/vivaldi-${id}.png";
      terminal = false;
      type = "Application";
      categories = [
        "Network"
        "WebBrowser"
      ];
      settings = {
        StartupWMClass = "vivaldi-${id}";
      };
    };
in
{
  config = lib.mkIf hasGui {
    home.packages = [ pkgs.vivaldi ];

    xdg.desktopEntries = {
      vivaldi-moonflow = mkVivaldiProfile {
        id = "moonflow";
        name = "Vivaldi Moonflow";
        comment = "Personal primary profile";
      };

      vivaldi-coding = mkVivaldiProfile {
        id = "coding";
        name = "Vivaldi (Coding)";
        comment = "Development & engineering profile";
      };

      vivaldi-shopping = mkVivaldiProfile {
        id = "shopping";
        name = "Vivaldi (Shopping)";
        comment = "Isolated shopping profile";
      };
    };
  };
}
