{
  osConfig,
  lib,
  pkgs,
  ...
}:
let
  cfg = osConfig.amethelune.features.gaming;
in
{
  config = lib.mkIf (cfg.enable && cfg.lutris.enable) {
    programs.lutris = {
      enable = true;
      package = pkgs.lutris.override {
        extraLibraries =
          p: with p; [
            gamemode
            mangohud
            libGL
            libGLU
            openal
            vulkan-loader
            libxcursor
            libxi
            libxinerama
            libxrandr
            libxkbcommon
          ];

        extraPkgs =
          p: with p; [
            wineWowPackages.stagingFull
            winetricks
          ];
      };
    };
  };
}
