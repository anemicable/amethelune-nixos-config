{ config, lib, ... }:
let
  cfg = config.amethelune.features.security;
in
{
  options.amethelune.features.security = {
    ssh.enable = lib.mkEnableOption "Hardened OpenSSH daemon";
    sops.enable = lib.mkEnableOption "sops-nix declarative secrets";
  };

  config = {
    services.openssh = lib.mkIf cfg.ssh.enable {
      enable = true;
      settings = {
        PasswordAuthentication = false;
        KbdInteractiveAuthentication = false;
        PermitRootLogin = "no";
      };
    };

    # Hardened kernel defaults
    security.sudo.execWheelOnly = true;
  };
}
