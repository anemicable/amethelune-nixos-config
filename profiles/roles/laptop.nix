{ lib, ... }:
{
  imports = [ ./desktop.nix ];

  amethelune = {
    host.formFactor = lib.mkDefault "laptop";

    features = {
      ai.level = lib.mkDefault "off";
      gaming.enable = lib.mkDefault true;
    };
  };
}
