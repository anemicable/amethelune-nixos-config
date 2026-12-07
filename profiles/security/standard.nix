{ lib, ... }:
{
  # Standard security posture (good default for trusted home/workstation machines).
  amethelune.features.security = {
    ssh = {
      enable = lib.mkDefault true;
      tailscaleOnly = lib.mkDefault false;
    };

    # Flip `enable = true` and point `sopsFile` to `../../secrets/secrets.yaml`
    # once you copy your encrypted secrets file into this repository.
    sops.enable = lib.mkDefault false;

    hardening.enable = lib.mkDefault false;
  };
}
