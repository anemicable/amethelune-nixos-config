{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.amethelune.features.gui;
in
{
  config = lib.mkIf (cfg.enable && cfg.compositor == "niri") {
    programs.niri = {
      enable = true;
      package = pkgs.niri;
    };

    environment.systemPackages = with pkgs; [
      xwayland-satellite
      nautilus
    ];
  };
}
