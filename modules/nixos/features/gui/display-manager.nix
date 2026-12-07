{ config, lib, ... }:
let
  cfg = config.amethelune.features.gui;
  user = config.amethelune.user.name;
in
{
  config = lib.mkIf cfg.enable {
    services.accounts-daemon.enable = true;
    services.xserver.enable = cfg.displayManager == "gdm";

    services.displayManager = {
      autoLogin = {
        enable = false;
        inherit user;
      };

      gdm.enable = cfg.displayManager == "gdm";

      dms-greeter = lib.mkIf (cfg.displayManager == "dms-greeter") {
        enable = true;
        compositor.name = cfg.compositor;
        configHome = "/home/${user}";
      };
    };
  };
}
