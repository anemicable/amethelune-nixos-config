{ lib, ... }:
{
  amethelune = {
    preservation.enable = lib.mkDefault true;

    locale.inputMethod.enable = lib.mkDefault true;

    hardware = {
      audio.enable = lib.mkDefault true;
      bluetooth.enable = lib.mkDefault true;
    };

    performance = {
      zram.enable = lib.mkDefault true;
      scx = {
        enable = lib.mkDefault true;
        scheduler = lib.mkDefault "scx_lavd";
      };
    };

    features = {
      gui = {
        enable = lib.mkDefault true;
        compositor = lib.mkDefault "niri";
        shell = lib.mkDefault "dms";
        displayManager = lib.mkDefault "dms-greeter";
        flatpak.enable = lib.mkDefault true;
      };
      tailscale.enable = lib.mkDefault true;
      vpn.enable = lib.mkDefault true;
      android.enable = lib.mkDefault true;
      backups.borg.enable = lib.mkDefault true;
      cloud.gdrive.enable = lib.mkDefault true;
    };
  };
}
