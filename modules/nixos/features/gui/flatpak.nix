{
  config,
  lib,
  ...
}:
let
  cfg = config.amethelune.features.gui;
in
{
  config = lib.mkIf (cfg.enable && cfg.flatpak.enable) {
    services.flatpak = {
      enable = true;

      # Keep Flatpak apps (like Chrome) patched automatically in the background
      update.auto.enable = true;

      packages = [
        "com.google.Chrome"
        "com.github.tchx84.Flatseal"
      ];

      overrides = {
        pruneUnmanagedOverrides = true;

        settings = {
          # Google containment zone: full Google services compatibility,
          # zero access to the rest of $HOME or other browser profiles.
          "com.google.Chrome" = {
            Context = {
              sockets = [
                "wayland"
                "!x11"
                "!fallback-x11"
              ];
              filesystems = [
                "!home"
                "!host"
                "!xdg-documents"
                "!xdg-download"
                "!xdg-music"
                "!xdg-pictures"
                "!xdg-videos"
                "xdg-download/google:create"
              ];
            };
            Environment = {
              NIXOS_OZONE_WL = "1";
            };
          };
        };
      };
    };
  };
}
