{ lib, ... }:
{
  # Standard security posture (good default for trusted home/workstation machines).
  amethelune.features.security = {
    ssh = {
      enable = lib.mkDefault true;
      tailscaleOnly = lib.mkDefault false;
    };

    sops = {
      enable = lib.mkDefault true;
      sopsFile = lib.mkDefault ../../secrets/secrets.yaml;
    };

    hardening.enable = lib.mkDefault false;
  };
}
