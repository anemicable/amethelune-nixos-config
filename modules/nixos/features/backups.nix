{ config, lib, ... }:
let
  cfg = config.amethelune.features.backups.borg;
  hostname = config.amethelune.host.name;
  user = config.amethelune.user.name;
  secret = name: config.sops.secrets.${name}.path;
  repoSecret = "borg/${hostname}/repo";
  jobName = "${hostname}-system";
in
{
  options.amethelune.features.backups.borg = {
    enable = lib.mkEnableOption "Encrypted daily Borg backups of /persist via SOPS";

    extraExcludes = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      default = [ ];
      description = "Additional glob patterns to exclude from Borg backups.";
    };
  };

  config = lib.mkIf cfg.enable {
    assertions = [
      {
        assertion = config.amethelune.features.security.sops.enable;
        message = "amethelune.features.backups.borg requires amethelune.features.security.sops.enable = true.";
      }
      {
        assertion = config.amethelune.preservation.enable;
        message = "amethelune.features.backups.borg backs up /persist and requires amethelune.preservation.enable = true.";
      }
    ];

    # All backup URLs, host fingerprints, passphrases, and SSH keys stay encrypted in SOPS
    sops.secrets = {
      ${repoSecret} = {
        owner = "root";
        mode = "0400";
      };
      "borg/passphrase" = {
        owner = "root";
        mode = "0400";
      };
      "borg/ssh-private-key" = {
        owner = "root";
        mode = "0400";
      };
      "borg/known-hosts" = {
        owner = "root";
        mode = "0400";
      };
    };

    sops.templates."borg-known-hosts" = {
      content = ''
        ${config.sops.placeholder."borg/known-hosts"}
      '';
      owner = "root";
      mode = "0444";
    };

    sops.templates."borg.env" = {
      content = ''
        BORG_REPO=${config.sops.placeholder.${repoSecret}}
      '';
      owner = "root";
      mode = "0400";
    };

    services.borgbackup.jobs.${jobName} = {
      paths = [ "/persist" ];

      # Empty repo string makes Borg resolve BORG_REPO from EnvironmentFile cleanly
      repo = "";

      extraCreateArgs = "--exclude-caches";

      exclude = [
        # Borg's own cache/state
        "/persist/var/lib/borg"

        # Heavy re-downloadable or high-churn system/service data
        "/persist/var/log"
        "/persist/var/lib/ollama"
        "/persist/var/lib/docker"
        "/persist/var/lib/containers"
        "/persist/srv/torrents"

        # Heavy re-downloadable user media & games
        "/persist/home/${user}/Gaming"
        "/persist/home/${user}/Books"
        "/persist/home/${user}/Videos"
        "/persist/home/${user}/Downloads"
        "/persist/home/${user}/.local/share/Steam"
        "/persist/home/${user}/.local/share/lutris"
        "/persist/home/${user}/.local/share/Trash"
        "/persist/home/${user}/.wine"

        # Caches & build artifacts
        "**/.cache"
        "**/Cache"
        "**/node_modules"
        "**/.venv"
        "**/__pycache__"
        "**/target"
      ]
      ++ cfg.extraExcludes;

      encryption = {
        mode = "repokey-blake2";
        passCommand = "cat ${secret "borg/passphrase"}";
      };

      environment = {
        BORG_RSH = "ssh -i ${secret "borg/ssh-private-key"} -o UserKnownHostsFile=${
          config.sops.templates."borg-known-hosts".path
        } -o StrictHostKeyChecking=yes";
        BORG_CACHE_DIR = "/persist/var/lib/borg/cache";
        BORG_SECURITY_DIR = "/persist/var/lib/borg/security";
        BORG_CONFIG_DIR = "/persist/var/lib/borg/config";
      };

      compression = "auto,zstd";
      startAt = "daily";
      persistentTimer = true;
      doInit = true;

      prune.keep = {
        daily = 7;
        weekly = 4;
        monthly = 3;
      };
    };

    systemd.services."borgbackup-job-${jobName}" = {
      after = [ "network-online.target" ];
      wants = [ "network-online.target" ];
      serviceConfig = {
        EnvironmentFile = [ config.sops.templates."borg.env".path ];
        ReadWritePaths = [ "/persist/var/lib/borg" ];
      };
    };

    systemd.tmpfiles.rules = [
      "d /persist/var/lib/borg 0700 root root -"
      "d /persist/var/lib/borg/cache 0700 root root -"
      "d /persist/var/lib/borg/security 0700 root root -"
      "d /persist/var/lib/borg/config 0700 root root -"
    ];

    environment.shellAliases = {
      borg-backup = "sudo systemctl start borgbackup-job-${jobName}";
      borg-backup-log = "journalctl -u borgbackup-job-${jobName} -f";
    };
  };
}
