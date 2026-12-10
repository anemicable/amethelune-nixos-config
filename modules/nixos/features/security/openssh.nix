{ config, lib, ... }:
let
  cfg = config.amethelune.features.security.ssh;
  user = config.amethelune.user.name;
in
{
  config = lib.mkIf cfg.enable {
    services.openssh = {
      enable = true;
      # When tailscaleOnly = true, port 22 stays closed on public interfaces
      # and is explicitly opened only on `tailscale0` below.
      openFirewall = !cfg.tailscaleOnly;

      settings = {
        PasswordAuthentication = false;
        KbdInteractiveAuthentication = false;
        PubkeyAuthentication = true;
        PermitRootLogin = "no";
        X11Forwarding = false;
        AllowUsers = [ user ];
      };
    };

    networking.firewall.interfaces.tailscale0.allowedTCPPorts =
      lib.mkIf config.amethelune.features.tailscale.enable config.services.openssh.ports;
  };
}
