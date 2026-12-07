{ pkgs, ... }:
{
  hardware.graphics = {
    enable = true;
    enable32Bit = true; # Steam / Proton
  };

  hardware.amdgpu = {
    initrd.enable = true;
    opencl.enable = true; # ROCm OpenCL / compute support
  };

  services.xserver.videoDrivers = [ "amdgpu" ];

  environment.systemPackages = with pkgs; [
    vulkan-tools
    mesa-demos
    clinfo
    libva-utils
  ];
}
