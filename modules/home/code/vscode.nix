{
  config,
  osConfig,
  lib,
  pkgs,
  ...
}:
let
  hasGui = osConfig.amethelune.features.gui.enable;
  flakeDir = osConfig.amethelune.user.flakeDir;
  profilePath = ".config/Code/User/profiles/67b82819";
  datamancyDir = "${flakeDir}/config/vscode/datamancy";
in
{
  config = lib.mkIf hasGui {
    programs.vscode = {
      enable = true;
      package = pkgs.vscode.fhs;
      mutableExtensionsDir = true;
    };

    home.sessionPath = [
      "${config.home.homeDirectory}/.gemini/bin"
    ];

    xdg.desktopEntries.datamancy-code = {
      name = "Datamancy (VS Code)";
      genericName = "Career Code Editor";
      exec = "${pkgs.vscode.fhs}/bin/code --profile datamancy %F";
      icon = "${flakeDir}/assets/icons/datamancy-vscode.png";
      terminal = false;
      type = "Application";
      categories = [
        "Development"
        "IDE"
      ];
      mimeType = [
        "text/plain"
        "inode/directory"
      ];
    };

    home.file = {
      "${profilePath}/settings.json".source =
        config.lib.file.mkOutOfStoreSymlink "${datamancyDir}/settings.json";
      "${profilePath}/extensions.json".source =
        config.lib.file.mkOutOfStoreSymlink "${datamancyDir}/extensions.json";
    };
  };
}
