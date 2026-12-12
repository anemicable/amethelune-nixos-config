{
  config,
  osConfig,
  inputs,
  lib,
  ...
}:
let
  gui = osConfig.amethelune.features.gui;
  isDMS = gui.enable && gui.shell == "dms";
in
{
  imports = [
    inputs.dms.homeModules.dank-material-shell
    inputs.dms.homeModules.niri
  ];

  config = lib.mkIf isDMS {
    programs.dank-material-shell = {
      enable = true;

      systemd = {
        enable = true;
        restartIfChanged = true;
      };

      enableSystemMonitoring = true; # dgop
      enableVPN = true;
      enableDynamicTheming = true; # matugen
      enableAudioWavelength = true; # cava
      enableCalendarEvents = true; # khal
      enableClipboardPaste = true; # wtype
    };

    # Semantic shell actions consumed by `amethelune.gui.keybindings`
    amethelune.gui.shellActions = {
      launcher = [
        "dms"
        "ipc"
        "call"
        "launcher"
        "toggle"
      ];
      settings = [
        "dms"
        "ipc"
        "call"
        "settings"
        "toggle"
      ];
    };

    # Live out-of-store symlink so DMS UI edits persist straight back into the repo
    xdg.configFile."DankMaterialShell" = {
      source = config.lib.file.mkOutOfStoreSymlink "${osConfig.amethelune.user.flakeDir}/config/dms";
      force = true;
    };
  };
}
