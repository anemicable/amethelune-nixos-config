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
  home.packages =
    with pkgs;
    [
      # Core CLI & Python toolchain
      ripgrep
      fd
      bat
      eza
      btop
      jq
      neovim
      python312
      poetry
      ruff
      uv
      xdg-user-dirs
      herdr-core
    ]
    ++ lib.optionals hasGui [
      # IDEs & databases
      antigravity-hub
      herdr-app
      jetbrains.pycharm
      dbeaver-bin

      # Browsers & media
      firefox
      brave
      vlc
      feh

      # Communication & office
      telegram-desktop
      discord
      libreoffice

      # Desktop helpers
      libnotify
      quickshell
    ];
}
