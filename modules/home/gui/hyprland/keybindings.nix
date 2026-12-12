{
  config,
  osConfig,
  lib,
  ...
}:
let
  gui = osConfig.amethelune.features.gui;
  inherit (config.amethelune.gui) keybindings shellActions;

  modMap = {
    Mod = "SUPER";
    Shift = "SHIFT";
    Ctrl = "CTRL";
    Alt = "ALT";
  };

  keyMap = {
    Comma = "comma";
    Period = "period";
    Space = "space";
    WheelScrollDown = "mouse_down";
    WheelScrollUp = "mouse_up";
  };

  parseKey =
    combo:
    let
      parts = lib.splitString "+" combo;
      rawKey = lib.last parts;
      rawMods = lib.init parts;
      mods = lib.concatStringsSep " " (map (m: modMap.${m} or m) rawMods);
      key = keyMap.${rawKey} or rawKey;
    in
    "${mods}, ${key}";

  translateAction =
    action: arg:
    if action == "close-window" then
      "killactive,"
    else if action == "toggle-floating" then
      "togglefloating,"
    else if action == "focus-left" then
      "movefocus, l"
    else if action == "focus-right" then
      "movefocus, r"
    else if action == "focus-up" then
      "movefocus, u"
    else if action == "focus-down" then
      "movefocus, d"
    else if action == "focus-prev" then
      "cyclenext, prev"
    else if action == "focus-next" then
      "cyclenext,"
    else if action == "focus-workspace" then
      "workspace, ${toString arg}"
    else if action == "move-to-workspace" then
      "movetoworkspace, ${toString arg}"
    else
      null;

  translateBind =
    combo: bind:
    let
      prefix = parseKey combo;
    in
    if bind.raw ? hyprland then
      bind.raw.hyprland
    else if bind.spawn != null then
      "${prefix}, exec, ${lib.escapeShellArgs bind.spawn}"
    else if bind.shellAction != null then
      let
        cmd = shellActions.${bind.shellAction} or null;
      in
      if cmd != null then "${prefix}, exec, ${lib.escapeShellArgs cmd}" else null
    else if bind.action != null then
      let
        hyprAction = translateAction bind.action bind.arg;
      in
      if hyprAction != null then "${prefix}, ${hyprAction}" else null
    else
      null;

  translatedBinds = lib.filter (v: v != null) (lib.mapAttrsToList translateBind keybindings);
in
{
  config = lib.mkIf (gui.enable && gui.compositor == "hyprland") {
    wayland.windowManager.hyprland.settings.bind = translatedBinds;
  };
}
