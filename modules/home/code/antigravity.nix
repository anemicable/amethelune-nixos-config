{
  osConfig,
  lib,
  pkgs,
  ...
}:
let
  hasGui = osConfig.amethelune.features.gui.enable;
  flakeDir = osConfig.amethelune.user.flakeDir;
in
{
  config = lib.mkIf hasGui {
    home.packages = [ pkgs.antigravity-hub ];

    # Write directly to ~/.local/share/applications so it shadows the package's
    # /etc/profiles/per-user/$USER/share/applications/antigravity-hub.desktop
    # without creating a duplicate launcher entry, and matches app_id "antigravity".
    xdg.dataFile."applications/antigravity-hub.desktop".text = ''
      [Desktop Entry]
      Version=1.5
      Type=Application
      Name=Antigravity
      Comment=Manage multiple autonomous agents across independent projects
      Exec=antigravity %U
      Icon=${flakeDir}/assets/icons/antigravity-hub.png
      Terminal=false
      Categories=Development;
      MimeType=x-scheme-handler/antigravity;
      StartupNotify=true
      StartupWMClass=antigravity
    '';
  };
}
