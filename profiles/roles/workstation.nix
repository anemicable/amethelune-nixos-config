{ lib, ... }:
{
  imports = [
    ./desktop.nix
    ../security/standard.nix
    ../ai/studio.nix
  ];

  amethelune = {
    host.formFactor = lib.mkDefault "desktop";

    features = {
      containers.backend = lib.mkDefault "docker";
      gaming.enable = lib.mkDefault true;
      downloads.qbittorrent.enable = lib.mkDefault true;
    };
  };
}
