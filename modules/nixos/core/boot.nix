{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.amethelune.boot;
in
{
  boot = {
    # Latest mainline kernel (enables sched_ext, latest AMD/Wayland fixes)
    kernelPackages = lib.mkDefault pkgs.linuxPackages_latest;

    # Systemd in initrd: faster parallel boot + native TPM2/FIDO2 LUKS unlock
    initrd.systemd.enable = true;

    loader = {
      timeout = lib.mkDefault 2;
      efi.canTouchEfiVariables = true;

      # Automatically disabled when Lanzaboote Secure Boot is enabled
      systemd-boot = {
        enable = lib.mkForce (!cfg.secureBoot);
        configurationLimit = 8;
        editor = false;
        consoleMode = "auto";
      };
    };

    lanzaboote = lib.mkIf cfg.secureBoot {
      enable = true;
      pkiBundle = "/var/lib/sbctl";
    };

    plymouth.enable = cfg.plymouth;

    # Clean, quiet boot
    consoleLogLevel = 3;
    initrd.verbose = false;
    kernelParams = [
      "quiet"
      "udev.log_level=3"
      "rd.systemd.show_status=auto"
    ]
    ++ lib.optionals cfg.plymouth [ "splash" ];

    tmp.cleanOnBoot = true;
  };

  # Don't block boot waiting for network
  systemd.services.NetworkManager-wait-online.enable = false;
}
