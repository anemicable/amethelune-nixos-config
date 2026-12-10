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
  imports = [
    ./display-manager.nix
    ./niri.nix
    ./flatpak.nix
    ./brave.nix
  ];

  options.amethelune.features.gui = {
    enable = mkEnableOption "Graphical Wayland desktop environment";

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

    displayManager = mkOption {
      type = types.enum [
        "dms-greeter"
        "gdm"
      ];
      default = "dms-greeter";
      description = "Login display manager.";
    };

    flatpak.enable = mkEnableOption "Declarative Flatpak runtime & sandboxed apps (nix-flatpak)";

    extraIconThemes = mkOption {
      type = types.bool;
      default = true;
      description = "Install the extended third-party icon theme pack alongside Tela, Adwaita, and Breeze.";
    };
  };

  config = lib.mkIf cfg.enable {
    programs.hyprland.enable = cfg.compositor == "hyprland";

    # Graphics acceleration (hardware profiles can layer vendor-specific drivers on top)
    hardware.graphics = {
      enable = true;
      enable32Bit = true;
    };

    # XDG portals for Wayland screensharing & file pickers
    xdg.portal = {
      enable = true;
      extraPortals = [ pkgs.xdg-desktop-portal-gtk ];
    };

    # Shared Wayland & desktop plumbing
    environment.systemPackages =
      with pkgs;
      [
        xwayland
        wayland-utils

        # Core & active DMS icon themes (always present when GUI is enabled)
        adwaita-icon-theme
        hicolor-icon-theme
        tela-icon-theme
        kdePackages.breeze-icons
      ]
      ++ lib.optionals cfg.extraIconThemes [
        # Extended icon theme collection
        morewaita-icon-theme
        papirus-icon-theme
        tela-circle-icon-theme
        colloid-icon-theme
        qogir-icon-theme
        fluent-icon-theme
        kora-icon-theme
        whitesur-icon-theme
      ];
  };
}
