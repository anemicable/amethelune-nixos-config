{
  osConfig,
  lib,
  ...
}:
let
  gui = osConfig.amethelune.features.gui;
  isNoctalia = gui.enable && gui.shell == "noctalia";
in
{
  config = lib.mkIf isNoctalia {
    # Semantic shell actions consumed by `amethelune.gui.keybindings`
    amethelune.gui.shellActions = {
      launcher = [
        "noctalia-shell"
        "ipc"
        "call"
        "launcher"
        "toggle"
      ];
      settings = [
        "noctalia-shell"
        "ipc"
        "call"
        "settings"
        "toggle"
      ];
    };
  };
}
