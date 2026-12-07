{ config, lib, ... }:
let
  homeTree = [
    "Dev"
    "Data"
    "Data/.sync"
    "Gaming"
    "Books"
    "Pictures/Wallpapers"
    ".Vault"
    ".db-storage"
  ];
in
{
  xdg.enable = true;

  xdg.userDirs = {
    enable = true;
    createDirectories = true;

    desktop = "${config.home.homeDirectory}/Desktop";
    documents = "${config.home.homeDirectory}/Documents";
    download = "${config.home.homeDirectory}/Downloads";
    music = "${config.home.homeDirectory}/Music";
    pictures = "${config.home.homeDirectory}/Pictures";
    publicShare = "${config.home.homeDirectory}/Public";
    templates = "${config.home.homeDirectory}/Templates";
    videos = "${config.home.homeDirectory}/Videos";
  };

  home.file = lib.listToAttrs (
    map (path: {
      name = "${path}/.keep";
      value.text = "";
    }) homeTree
  );
}
