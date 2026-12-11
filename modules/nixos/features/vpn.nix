{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.amethelune.features.vpn;
in
{
  options.amethelune.features.vpn = {
    enable = lib.mkEnableOption "System-wide WireGuard VPN support via NetworkManager";
  };

  config = lib.mkIf cfg.enable {
    # WireGuard CLI tools (`wg`, `wg-quick`) for diagnostics and inspection
    environment.systemPackages = [ pkgs.wireguard-tools ];

    # Full-tunnel WireGuard (`AllowedIPs = 0.0.0.0/0`) uses policy routing (fwmark).
    # Strict reverse-path filtering drops return packets on asymmetric/fwmark paths,
    # so relax both nftables rpfilter and kernel rp_filter to loose mode (2).
    networking.firewall.checkReversePath = "loose";

    boot.kernel.sysctl = {
      "net.ipv4.conf.all.rp_filter" = 2;
      "net.ipv4.conf.default.rp_filter" = 2;
    };
  };
}
