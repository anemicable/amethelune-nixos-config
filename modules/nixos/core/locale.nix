{
  config,
  lib,
  pkgs,
  ...
}:
{
  # Automatic timezone via BeaconDB geolocation
  time.timeZone = null;
  services.automatic-timezoned.enable = true;
  services.geoclue2.geoProviderUrl = "https://api.beacondb.net/v1/geolocate";

  i18n.defaultLocale = "en_US.UTF-8";

  # Keyboard layouts (US + RU, toggle with Ctrl+Space)
  services.xserver.xkb = {
    layout = "us,ru";
    options = "grp:ctrl_space_toggle";
  };
  console.useXkbConfig = true;

  # Wayland CJK input method (Chinese, Japanese, Korean)
  i18n.inputMethod = lib.mkIf config.amethelune.locale.inputMethod.enable {
    enable = true;
    type = "fcitx5";
    fcitx5 = {
      waylandFrontend = true;
      addons = with pkgs; [
        fcitx5-gtk
        kdePackages.fcitx5-qt
        qt6Packages.fcitx5-chinese-addons
        fcitx5-rime
        rime-data
        fcitx5-hangul
        fcitx5-mozc
      ];
    };
  };
}
