{ config, lib, ... }:
let
  cfg = config.amethelune.features.tailscale;
in
{
  options.amethelune.features.tailscale = {
    enable = lib.mkEnableOption "Tailscale mesh VPN (links moonbox & bluebird for AI/remote builds)";

    trustInterface = lib.mkOption {
      type = lib.types.bool;
      default = false;
      description = "Trust all ports on tailscale0 instead of scoping allowedTCPPorts per service.";
    };
  };

  config = lib.mkIf cfg.enable {
    services.tailscale.enable = true;
    networking.firewall.trustedInterfaces = lib.optionals cfg.trustInterface [ "tailscale0" ];
  };
}
