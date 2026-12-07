{
  config,
  lib,
  pkgs,
  ...
}:
let
  inherit (lib) mkEnableOption mkOption types;
  cfg = config.amethelune.features.gui;
in
{
  options.amethelune.features.gui = {
    enable = mkEnableOption "Graphical desktop environment";

    compositor = mkOption {
      type = types.enum [
        "niri"
        "hyprland"
      ];
      default = "niri";
      description = "Wayland compositor.";
    };

    shell = mkOption {
      type = types.enum [
        "dms"
        "noctalia"
      ];
      default = "dms";
      description = "Desktop shell / bar / launcher.";
    };
  };

  config = lib.mkIf cfg.enable {
    programs.niri.enable = cfg.compositor == "niri";
    programs.hyprland.enable = cfg.compositor == "hyprland";

    # Audio (PipeWire)
    security.rtkit.enable = true;
    services.pipewire = {
      enable = true;
      alsa.enable = true;
      alsa.support32Bit = true;
      pulse.enable = true;
    };

    # Graphics acceleration
    hardware.graphics = {
      enable = true;
      enable32Bit = true;
    };

    # XDG portals for Wayland screensharing & file pickers
    xdg.portal = {
      enable = true;
      extraPortals = [ pkgs.xdg-desktop-portal-gtk ];
    };
  };
}
