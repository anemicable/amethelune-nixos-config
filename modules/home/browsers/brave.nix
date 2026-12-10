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
in
{
  config = lib.mkIf hasGui {
    home.packages = [
      (pkgs.brave.override {
        commandLineArgs = [
          "--ozone-platform-hint=auto"
          "--enable-features=StrictOriginIsolation"
        ];
      })
    ];

    xdg.desktopEntries.brave-constellation = {
      name = "Brave (Constellation)";
      genericName = "Web Browser";
      comment = "Hardened ephemeral browsing profile";
      exec = "brave --user-data-dir=${configDir}/brave-constellation --class=brave-constellation %U";
      icon = "${flakeDir}/assets/icons/brave-constellation-profile.png";
      terminal = false;
      type = "Application";
      categories = [
        "Network"
        "WebBrowser"
      ];
      settings = {
        StartupWMClass = "brave-constellation";
      };
    };
  };
}
