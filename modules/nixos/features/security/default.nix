{ lib, ... }:
let
  inherit (lib) mkEnableOption mkOption types;
in
{
  imports = [
    ./openssh.nix
    ./sops.nix
    ./hardening.nix
  ];

  options.amethelune.features.security = {
    ssh = {
      enable = mkEnableOption "Hardened OpenSSH daemon";

      tailscaleOnly = mkOption {
        type = types.bool;
        default = false;
        description = "Keep port 22 closed on LAN/Wi-Fi and allow SSH only over tailscale0.";
      };
    };

    sops = {
      enable = mkEnableOption "sops-nix declarative secrets";

      sopsFile = mkOption {
        type = types.nullOr types.path;
        default = null;
        description = "Path to the encrypted sops YAML secrets file (e.g. ./secrets/secrets.yaml).";
      };

      ageKeyFile = mkOption {
        type = types.nullOr types.str;
        default = null;
        description = "Path to the age private key file (defaults to /persist/home/<user>/.config/sops/age/keys.txt).";
      };
    };

    hardening = {
      enable = mkEnableOption "Kernel and network sysctl hardening (recommended for travel/exposed hosts)";
    };
  };
}
