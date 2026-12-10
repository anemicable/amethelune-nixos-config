{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.amethelune.features.android;
  user = config.amethelune.user.name;
  specs = config.amethelune.host.specs;
in
{
  options.amethelune.features.android = {
    enable = lib.mkEnableOption "Android development stack (Android Studio, adb/fastboot, KVM emulator acceleration)";

    studio.enable = lib.mkOption {
      type = lib.types.bool;
      default = cfg.enable;
      description = "Install Android Studio IDE via Home Manager.";
    };
  };

  config = lib.mkIf cfg.enable {
    users.users.${user}.extraGroups = [ "kvm" ];

    boot.kernelModules =
      lib.optionals (specs.cpuVendor == "amd") [ "kvm-amd" ]
      ++ lib.optionals (specs.cpuVendor == "intel") [ "kvm-intel" ];

    environment.systemPackages = [ pkgs.android-tools ];
  };
}
