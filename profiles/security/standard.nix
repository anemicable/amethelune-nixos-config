{ lib, ... }:
{
  # Standard security posture (good default for trusted home/workstation machines).
  # `ssh.tailscaleOnly` and `hardening.enable` stay at their module defaults (`false`)
  # so child profiles like `travel.nix` can enable them cleanly with `lib.mkDefault`.
  amethelune.features.security = {
    ssh.enable = lib.mkDefault true;

    sops = {
      enable = lib.mkDefault true;
      sopsFile = lib.mkDefault ../../secrets/secrets.yaml;
    };
  };
}
