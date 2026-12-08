{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.amethelune.features.containers;
  user = config.amethelune.user.name;
in
{
  options.amethelune.features.containers = {
    backend = lib.mkOption {
      type = lib.types.enum [
        "off"
        "docker"
        "podman"
      ];
      default = "off";
      description = "Container runtime to enable (off | docker | podman).";
    };

    rootless = lib.mkOption {
      type = lib.types.bool;
      default = false;
      description = "Run Docker in rootless mode (disable if sharing the daemon with NixOS oci-containers).";
    };
  };

  config = lib.mkMerge [
    (lib.mkIf (cfg.backend == "docker") {
      virtualisation.docker = {
        enable = !cfg.rootless;
        enableOnBoot = !cfg.rootless;
        rootless = lib.mkIf cfg.rootless {
          enable = true;
          setSocketVariable = true;
        };
        autoPrune = {
          enable = true;
          dates = "weekly";
          # Avoid `--all` so stopped on-demand AI images (10-25 GiB) aren't wiped every week.
          flags = [ ];
        };
      };

      users.users.${user}.extraGroups = lib.optionals (!cfg.rootless) [ "docker" ];

      environment.systemPackages = with pkgs; [
        docker-compose
        lazydocker
      ];
    })

    (lib.mkIf (cfg.backend == "podman") {
      virtualisation.podman = {
        enable = true;
        dockerCompat = true;
        defaultNetwork.settings.dns_enabled = true;
        autoPrune = {
          enable = true;
          dates = "weekly";
          # Avoid `--all` so stopped on-demand AI images (10-25 GiB) aren't wiped every week.
          flags = [ ];
        };
      };

      users.users.${user}.extraGroups = [ "podman" ];

      environment.systemPackages = with pkgs; [
        podman-compose
        podman-tui
      ];
    })
  ];
}
