{ config, lib, ... }:
let
  cfg = config.amethelune.features.security.hardening;
in
{
  config = lib.mkIf cfg.enable {
    # Prevent kexec / runtime kernel image replacement
    security.protectKernelImage = true;

    # Hardened kernel & network sysctls (safe for Wayland desktops & laptops)
    boot.kernel.sysctl = {
      # Hide kernel pointers and dmesg from unprivileged users
      "kernel.kptr_restrict" = 2;
      "kernel.dmesg_restrict" = 1;
      "kernel.unprivileged_bpf_disabled" = 1;
      "kernel.sysrq" = 0;

      # Disable core dumps of SUID binaries & harden symlinks/hardlinks
      "fs.suid_dumpable" = 0;
      "fs.protected_hardlinks" = 1;
      "fs.protected_symlinks" = 1;

      # Strict reverse-path filtering & ignore ICMP redirects
      # (mkDefault allows amethelune.features.vpn to relax rp_filter to loose mode 2)
      "net.ipv4.conf.all.rp_filter" = lib.mkDefault 1;
      "net.ipv4.conf.default.rp_filter" = lib.mkDefault 1;
      "net.ipv4.conf.all.accept_redirects" = 0;
      "net.ipv4.conf.default.accept_redirects" = 0;
      "net.ipv6.conf.all.accept_redirects" = 0;
      "net.ipv6.conf.default.accept_redirects" = 0;
      "net.ipv4.conf.all.send_redirects" = 0;
    };
  };
}
