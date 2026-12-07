{ lib, ... }:
{
  imports = [
    ./desktop.nix
    ../security/travel.nix
  ];

  amethelune = {
    host.formFactor = lib.mkDefault "laptop";

    features = {
      ai.level = lib.mkDefault "off";
      gaming.enable = lib.mkDefault true;
    };
  };
}
