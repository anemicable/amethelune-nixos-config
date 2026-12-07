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
      # while remaining reachable on trusted `tailscale0`.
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
  };
}
