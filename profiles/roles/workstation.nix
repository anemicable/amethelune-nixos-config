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
      postgresql.enable = lib.mkDefault true;
      gaming.enable = lib.mkDefault true;
      downloads.qbittorrent.enable = lib.mkDefault true;
    };
  };
}
