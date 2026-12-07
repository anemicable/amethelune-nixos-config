{
  config,
  lib,
  pkgs,
  ...
}:
let
  specs = config.amethelune.host.specs;
in
{
  # Redistributable firmware (Wi-Fi, Bluetooth, AMD/Intel microcode, GPU firmware)
  hardware.enableRedistributableFirmware = true;

  # CPU microcode derived from host specs
  hardware.cpu.amd.updateMicrocode = lib.mkDefault (specs.cpuVendor == "amd");
  hardware.cpu.intel.updateMicrocode = lib.mkDefault (specs.cpuVendor == "intel");

  # UEFI / NVMe / dock firmware updates via LVFS
  services.fwupd.enable = true;

  # Automatically enable Thunderbolt / USB4 support when detected in host.specs
  services.hardware.bolt.enable = lib.mkDefault specs.hasThunderbolt;
  boot.kernelModules = lib.optionals specs.hasThunderbolt [ "thunderbolt" ];
  environment.systemPackages = lib.optionals specs.hasThunderbolt [ pkgs.bolt ];
}
