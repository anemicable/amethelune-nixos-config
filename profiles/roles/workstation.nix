{ lib, ... }:
{
  imports = [
    ./desktop.nix
    ../security/standard.nix
  ];

  amethelune = {
    host.formFactor = lib.mkDefault "desktop";

    features = {
      ai.level = lib.mkDefault "full";
      gaming.enable = lib.mkDefault true;
      downloads.qbittorrent.enable = lib.mkDefault true;
    };
  };
}
