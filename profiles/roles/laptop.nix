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
    };
  };
}
