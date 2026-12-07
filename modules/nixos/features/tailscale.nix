{ config, lib, ... }:
let
  cfg = config.amethelune.features.tailscale;
in
{
  options.amethelune.features.tailscale.enable =
    lib.mkEnableOption "Tailscale mesh VPN (links moonbox & bluebird for AI/remote builds)";

  config = lib.mkIf cfg.enable {
    services.tailscale.enable = true;
    networking.firewall.trustedInterfaces = [ "tailscale0" ];
  };
}
