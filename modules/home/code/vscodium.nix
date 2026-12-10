{
  osConfig,
  lib,
  pkgs,
  ...
}:
let
  hasGui = osConfig.amethelune.features.gui.enable;
in
{
  config = lib.mkIf hasGui {
    # Telemetry-free VSCodium for local & NixOS configuration editing (Mod+V / Mod+N),
    # isolated in ~/.config/VSCodium & ~/.vscode-oss away from VS Code's datamancy profile.
    home.packages = with pkgs; [
      vscodium
      nixd
      nixfmt
    ];
  };
}
