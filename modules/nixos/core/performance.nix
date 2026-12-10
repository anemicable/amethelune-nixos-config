{ config, lib, ... }:
let
  cfg = config.amethelune.performance;
  hasGui = config.amethelune.features.gui.enable;
  inherit (config.amethelune.host) formFactor;
in
{
  # Compressed in-RAM swap (dramatically improves responsiveness under heavy builds/AI)
  zramSwap = lib.mkIf cfg.zram.enable {
    enable = true;
    algorithm = "zstd";
    memoryPercent = 50;
    priority = 100;
  };

  # sched_ext BPF CPU scheduler (requires kernel >= 6.12, enabled via linuxPackages_latest)
  services.scx-loader = lib.mkIf cfg.scx.enable {
    enable = true;
    config.default_sched = cfg.scx.scheduler;
  };

  # SSD trim & Btrfs background scrub
  services.fstrim.enable = true;
  services.btrfs.autoScrub = lib.mkIf config.amethelune.storage.enable {
    enable = true;
    interval = "monthly";
    fileSystems = [ "/persist" ];
  };

  # Tuned VM & network sysctls for desktop/workstation latency
  boot.kernel.sysctl = {
    "vm.swappiness" = lib.mkDefault (if cfg.zram.enable then 180 else 10);
    "vm.vfs_cache_pressure" = 50;
    "vm.page-cluster" = 0;

    # BBR TCP congestion control for better throughput & lower latency
    "net.core.default_qdisc" = "cake";
    "net.ipv4.tcp_congestion_control" = "bbr";
  };

  # UPower (laptop battery + Bluetooth peripheral battery levels) & CPU power profiles
  services.upower.enable = lib.mkDefault (formFactor == "laptop" || hasGui);
  services.power-profiles-daemon.enable = lib.mkDefault (formFactor != "server");
}
