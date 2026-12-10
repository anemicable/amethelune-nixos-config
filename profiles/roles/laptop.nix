{ lib, ... }:
{
  imports = [
    ./desktop.nix
    ../security/travel.nix
    ../ai/client.nix
  ];

  amethelune = {
    host.formFactor = lib.mkDefault "laptop";

    features = {
      gaming.enable = lib.mkDefault true;
      android.studio.enable = lib.mkDefault false;
      apps.heavyIdes.enable = lib.mkDefault false;
    };
  };
}
