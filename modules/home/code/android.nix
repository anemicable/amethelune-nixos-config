{
  config,
  osConfig,
  lib,
  pkgs,
  ...
}:
let
  cfg = osConfig.amethelune.features.android;
  hasGui = osConfig.amethelune.features.gui.enable;
  sdkDir = "${config.home.homeDirectory}/Android/Sdk";
in
{
  config = lib.mkIf cfg.enable {
    home = {
      packages = lib.optionals (hasGui && cfg.studio.enable) [
        pkgs.android-studio
      ];

      sessionVariables = {
        ANDROID_HOME = sdkDir;
        _JAVA_AWT_WM_NONREPARENTING = "1";
      };

      sessionPath = [
        "${sdkDir}/platform-tools"
        "${sdkDir}/emulator"
        "${sdkDir}/cmdline-tools/latest/bin"
      ];
    };
  };
}
