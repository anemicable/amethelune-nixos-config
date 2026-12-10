{
  osConfig,
  lib,
  pkgs,
  ...
}:
let
  hasGui = osConfig.amethelune.features.gui.enable;
  inherit (osConfig.amethelune.features) apps;
in
{
  home.packages =
    with pkgs;
    [
      # Python toolchain & user CLI utilities (core CLI lives in modules/nixos/core/packages.nix)
      python312
      poetry
      ruff
      uv
      xdg-user-dirs
      herdr-core
    ]
    ++ lib.optionals hasGui [
      # Core IDEs, browsers, media & communication
      antigravity-hub
      herdr-app
      firefox
      vlc
      feh
      telegram-desktop
      discord
      libnotify
      quickshell
    ]
    ++ lib.optionals (hasGui && apps.heavyIdes.enable) [
      pycharm
      dbeaver-bin
    ]
    ++ lib.optionals (hasGui && apps.office.enable) [
      libreoffice
    ];
}
