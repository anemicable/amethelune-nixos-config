{
  config,
  osConfig,
  lib,
  ...
}:
let
  inherit (lib)
    mkDefault
    mkOption
    types
    ;

  gui = osConfig.amethelune.features.gui;
  configDir = "${config.home.homeDirectory}/.config";
  flakeDir = osConfig.amethelune.user.flakeDir;

  workspaceNumbers = lib.range 1 10;
  workspaceKey = n: if n == 10 then "0" else toString n;

  workspaceFocusBinds = lib.listToAttrs (
    map (n: {
      name = "Mod+${workspaceKey n}";
      value = mkDefault {
        description = "Focus workspace ${toString n}";
        action = "focus-workspace";
        arg = n;
      };
    }) workspaceNumbers
  );

  workspaceMoveBinds = lib.listToAttrs (
    map (n: {
      name = "Mod+Shift+${workspaceKey n}";
      value = mkDefault {
        description = "Move window/column to workspace ${toString n}";
        action = "move-to-workspace";
        arg = n;
      };
    }) workspaceNumbers
  );

  keybindingType = types.submodule {
    options = {
      description = mkOption {
        type = types.str;
        default = "";
        description = "Human-readable description of what this keybinding does.";
      };

      spawn = mkOption {
        type = types.nullOr (types.listOf types.str);
        default = null;
        description = "Command and arguments to spawn directly.";
      };

      shellAction = mkOption {
        type = types.nullOr types.str;
        default = null;
        description = "Semantic shell action name resolved via `amethelune.gui.shellActions` (e.g. `launcher`, `settings`).";
      };

      action = mkOption {
        type = types.nullOr (
          types.enum [
            "close-window"
            "toggle-floating"
            "focus-left"
            "focus-right"
            "focus-up"
            "focus-down"
            "focus-prev"
            "focus-next"
            "focus-workspace"
            "move-to-workspace"
            "screenshot"
            "screenshot-screen"
            "screenshot-window"
          ]
        );
        default = null;
        description = "Compositor-agnostic semantic window/workspace action.";
      };

      arg = mkOption {
        type = types.nullOr (types.either types.int types.str);
        default = null;
        description = "Optional argument for semantic actions (e.g. workspace number).";
      };

      raw = mkOption {
        type = types.attrsOf types.anything;
        default = { };
        description = "Escape hatch for compositor-specific raw action definitions, keyed by compositor name (e.g. `niri`, `hyprland`).";
      };
    };
  };
in
{
  options.amethelune.gui = {
    shellActions = mkOption {
      type = types.attrsOf (types.listOf types.str);
      default = { };
      description = "Mapping of semantic shell action names to command lists for the active desktop shell (DMS, Noctalia, etc.).";
    };

    keybindings = mkOption {
      type = types.attrsOf keybindingType;
      default = { };
      description = ''
        Compositor- and shell-agnostic keybindings using canonical key syntax
        (`Mod+Q`, `Mod+Shift+P`, `Mod+Ctrl+Comma`, `Mod+WheelScrollDown`, etc.).
        Translated automatically for the active compositor (`niri`, `hyprland`, ...).
      '';
    };
  };

  config = lib.mkIf gui.enable {
    amethelune.gui.keybindings =
      workspaceFocusBinds
      // workspaceMoveBinds
      // {
        # Core apps & window actions
        "Mod+Q" = mkDefault {
          description = "Open terminal (Ghostty)";
          spawn = [ "ghostty" ];
        };
        "Mod+C" = mkDefault {
          description = "Close focused window";
          action = "close-window";
        };
        "Mod+E" = mkDefault {
          description = "Open file manager (Nautilus)";
          spawn = [ "nautilus" ];
        };
        "Mod+F" = mkDefault {
          description = "Toggle floating window";
          action = "toggle-floating";
        };

        # Browsers & IDEs
        "Mod+Z" = mkDefault {
          description = "Open Vivaldi (Moonflow)";
          spawn = [
            "vivaldi"
            "--user-data-dir=${configDir}/vivaldi-moonflow"
            "--class=vivaldi-moonflow"
          ];
        };
        "Mod+G" = mkDefault {
          description = "Open Google Chrome (Luna)";
          spawn = [
            "flatpak"
            "run"
            "com.google.Chrome"
            "--profile-directory=Luna"
          ];
        };
        "Mod+A" = mkDefault {
          description = "Open Antigravity";
          spawn = [ "antigravity" ];
        };
        "Mod+S" = mkDefault {
          description = "Open VS Code";
          spawn = [ "code" ];
        };
        "Mod+D" = mkDefault {
          description = "Open VS Code (Datamancy)";
          spawn = [
            "code"
            "--profile"
            "datamancy"
            "--class=datamancy-code"
          ];
        };
        "Mod+V" = mkDefault {
          description = "Open VSCodium";
          spawn = [
            "codium"
            "--ozone-platform=wayland"
          ];
        };
        "Mod+N" = mkDefault {
          description = "Open NixOS config in VSCodium";
          spawn = [
            "codium"
            "--new-window"
            flakeDir
            "--ozone-platform=wayland"
          ];
        };
        "Mod+Shift+P" = mkDefault {
          description = "Open PyCharm";
          spawn = [ "pycharm" ];
        };

        # Focus navigation
        "Mod+Left" = mkDefault {
          description = "Focus left";
          action = "focus-left";
        };
        "Mod+Right" = mkDefault {
          description = "Focus right";
          action = "focus-right";
        };
        "Mod+Up" = mkDefault {
          description = "Focus up";
          action = "focus-up";
        };
        "Mod+Down" = mkDefault {
          description = "Focus down";
          action = "focus-down";
        };

        # Mouse wheel focus
        "Mod+WheelScrollDown" = mkDefault {
          description = "Focus next window/column";
          action = "focus-next";
        };
        "Mod+WheelScrollUp" = mkDefault {
          description = "Focus previous window/column";
          action = "focus-prev";
        };

        # Screenshots
        "Mod+Delete" = mkDefault {
          description = "Interactive screenshot";
          action = "screenshot";
        };
        "Mod+Ctrl+Delete" = mkDefault {
          description = "Screenshot entire screen";
          action = "screenshot-screen";
        };
        "Mod+Alt+Delete" = mkDefault {
          description = "Screenshot focused window";
          action = "screenshot-window";
        };

        # Desktop shell IPC (resolved dynamically via `amethelune.gui.shellActions`)
        "Mod+R" = mkDefault {
          description = "Toggle shell app launcher";
          shellAction = "launcher";
        };
        "Mod+Ctrl+Comma" = mkDefault {
          description = "Toggle shell settings";
          shellAction = "settings";
        };
      };
  };
}
