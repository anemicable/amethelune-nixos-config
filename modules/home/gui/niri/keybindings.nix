{
  config,
  osConfig,
  lib,
  ...
}:
let
  gui = osConfig.amethelune.features.gui;
  inherit (config.amethelune.gui) keybindings shellActions;

  translateAction =
    action: arg:
    if action == "close-window" then
      { close-window = { }; }
    else if action == "toggle-floating" then
      { toggle-window-floating = { }; }
    else if action == "focus-left" then
      { focus-column-left = { }; }
    else if action == "focus-right" then
      { focus-column-right = { }; }
    else if action == "focus-up" || action == "focus-prev" then
      { focus-window-up-or-column-left = { }; }
    else if action == "focus-down" || action == "focus-next" then
      { focus-window-down-or-column-right = { }; }
    else if action == "focus-workspace" then
      { focus-workspace = arg; }
    else if action == "move-to-workspace" then
      { move-column-to-workspace = arg; }
    else if action == "screenshot" then
      { screenshot = { }; }
    else if action == "screenshot-screen" then
      { screenshot-screen = { }; }
    else if action == "screenshot-window" then
      { screenshot-window = { }; }
    else
      null;

  translateBind =
    _key: bind:
    bind.raw.niri or (
      if bind.spawn != null then
        { action.spawn = bind.spawn; }
      else if bind.shellAction != null then
        let
          cmd = shellActions.${bind.shellAction} or null;
        in
        if cmd != null then { action.spawn = cmd; } else null
      else if bind.action != null then
        let
          niriAction = translateAction bind.action bind.arg;
        in
        if niriAction != null then { action = niriAction; } else null
      else
        null
    );

  translatedBinds = lib.filterAttrs (_: v: v != null) (lib.mapAttrs translateBind keybindings);
in
{
  config = lib.mkIf (gui.enable && gui.compositor == "niri") {
    programs.niri.settings.binds = translatedBinds;
  };
}
