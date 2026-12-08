{
  osConfig,
  lib,
  ...
}:
let
  gui = osConfig.amethelune.features.gui;
  flakeDir = osConfig.amethelune.user.flakeDir;
in
{
  config = lib.mkIf (gui.enable && gui.flatpak.enable) {
    # Write directly to ~/.local/share/applications so it takes precedence over
    # /var/lib/flatpak/exports/share/applications/com.google.Chrome.desktop
    # (which comes before /etc/profiles/per-user/$USER/share in XDG_DATA_DIRS).
    xdg.dataFile."applications/com.google.Chrome.desktop".text = ''
      [Desktop Entry]
      Version=1.5
      Type=Application
      Name=Google Chrome (Luna)
      GenericName=Web Browser
      Comment=Access the Internet (Luna profile)
      Exec=flatpak run com.google.Chrome --profile-directory=Luna %U
      Icon=${flakeDir}/assets/icons/google-chrome-luna.png
      Terminal=false
      Categories=Network;WebBrowser;
      MimeType=application/pdf;application/rdf+xml;application/rss+xml;application/xhtml+xml;application/xhtml_xml;application/xml;image/gif;image/jpeg;image/png;image/webp;text/html;text/xml;x-scheme-handler/http;x-scheme-handler/https;
      StartupNotify=true
      StartupWMClass=google-chrome
    '';
  };
}
