{ osConfig, lib, ... }:
let
  cfg = osConfig.amethelune.features.gui;
in
{
  config = lib.mkIf cfg.enable {
    dconf = {
      enable = true;
      settings."org/gnome/desktop/interface".color-scheme = "prefer-dark";
    };

    gtk = {
      enable = true;
      gtk3.extraConfig.gtk-application-prefer-dark-theme = 1;
      gtk4.extraConfig.gtk-application-prefer-dark-theme = 1;
    };

    home.sessionVariables.QT_QPA_PLATFORMTHEME = "gtk3";
  };
}
