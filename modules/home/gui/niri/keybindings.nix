{
  config,
  osConfig,
  lib,
  ...
}:
let
  gui = osConfig.amethelune.features.gui;
  configDir = "${config.home.homeDirectory}/.config";
  flakeDir = osConfig.amethelune.user.flakeDir;
  ipcCmd = if gui.shell == "dms" then "dms" else "noctalia-shell";
in
{
  config = lib.mkIf (gui.enable && gui.compositor == "niri") {
    programs.niri.settings.binds = {
      # Core apps & window actions
      "Mod+Q".action.spawn = [ "ghostty" ];
      "Mod+C".action.close-window = { };
      "Mod+E".action.spawn = [ "nautilus" ];
      "Mod+F".action.toggle-window-floating = { };

      "Mod+Z".action.spawn = [
        "vivaldi"
        "--user-data-dir=${configDir}/vivaldi-moonflow"
        "--class=vivaldi-moonflow"
      ];
      "Mod+G".action.spawn = [
        "flatpak"
        "run"
        "com.google.Chrome"
        "--profile-directory=Luna"
      ];
      "Mod+A".action.spawn = [ "antigravity" ];
      "Mod+S".action.spawn = [ "code" ];
      "Mod+D".action.spawn = [
        "code"
        "--profile"
        "datamancy"
        "--class=datamancy-code"
      ];
      "Mod+V".action.spawn = [
        "codium"
        "--ozone-platform=wayland"
      ];
      "Mod+N".action.spawn = [
        "codium"
        "--new-window"
        flakeDir
        "--ozone-platform=wayland"
      ];
      "Mod+Shift+P".action.spawn = [ "pycharm" ];

      # Focus navigation
      "Mod+Left".action.focus-column-left = { };
      "Mod+Right".action.focus-column-right = { };
      "Mod+Up".action.focus-window-up-or-column-left = { };
      "Mod+Down".action.focus-window-down-or-column-right = { };

      # Workspaces
      "Mod+1".action.focus-workspace = 1;
      "Mod+2".action.focus-workspace = 2;
      "Mod+3".action.focus-workspace = 3;
      "Mod+4".action.focus-workspace = 4;
      "Mod+5".action.focus-workspace = 5;
      "Mod+6".action.focus-workspace = 6;
      "Mod+7".action.focus-workspace = 7;
      "Mod+8".action.focus-workspace = 8;
      "Mod+9".action.focus-workspace = 9;
      "Mod+0".action.focus-workspace = 10;

      "Mod+Shift+1".action.move-column-to-workspace = 1;
      "Mod+Shift+2".action.move-column-to-workspace = 2;
      "Mod+Shift+3".action.move-column-to-workspace = 3;
      "Mod+Shift+4".action.move-column-to-workspace = 4;
      "Mod+Shift+5".action.move-column-to-workspace = 5;
      "Mod+Shift+6".action.move-column-to-workspace = 6;
      "Mod+Shift+7".action.move-column-to-workspace = 7;
      "Mod+Shift+8".action.move-column-to-workspace = 8;
      "Mod+Shift+9".action.move-column-to-workspace = 9;
      "Mod+Shift+0".action.move-column-to-workspace = 10;

      # Mouse wheel focus
      "Mod+WheelScrollDown".action.focus-window-down-or-column-right = { };
      "Mod+WheelScrollUp".action.focus-window-up-or-column-left = { };

      # Shell IPC (DMS / Noctalia)
      "Mod+R".action.spawn = [
        ipcCmd
        "ipc"
        "call"
        "launcher"
        "toggle"
      ];
      "Mod+Ctrl+Comma".action.spawn = [
        ipcCmd
        "ipc"
        "call"
        "settings"
        "toggle"
      ];
    };
  };
}
