{ lib, ... }:
{
  imports = [ ./standard.nix ];

  # Travel / untrusted-network posture (ideal for laptops like `bluebird`).
  amethelune.features.security = {
    # Keep port 22 invisible on public Wi-Fi; only allow SSH over Tailscale.
    ssh.tailscaleOnly = lib.mkDefault true;
    hardening.enable = lib.mkDefault true;
  };
}
