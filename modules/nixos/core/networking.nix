{ ... }:
{
  networking = {
    networkmanager.enable = true;

    # Modern nftables firewall backend
    nftables.enable = true;
    firewall.enable = true;
  };

  # Fast local DNS resolver with opportunistic DNS-over-TLS
  services.resolved = {
    enable = true;
    settings.Resolve = {
      DNSSEC = "allow-downgrade";
      DNSOverTLS = "opportunistic";
    };
  };
}
