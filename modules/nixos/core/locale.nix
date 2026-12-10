{
  config,
  lib,
  pkgs,
  ...
}:
let
  tzCfg = config.amethelune.locale.dynamicTimeZone;
  stateDir = "/var/lib/timezone";
  stateFile = "${stateDir}/current";

  # Extract a validated IANA timezone name (e.g. "Asia/Bangkok") from /etc/localtime
  readLiveTz = ''
    live_tz=""
    if [ -L /etc/localtime ] || [ -e /etc/localtime ]; then
      target="$(realpath -e /etc/localtime 2>/dev/null || readlink /etc/localtime 2>/dev/null || true)"
      case "$target" in
        */zoneinfo/posix/*) live_tz="''${target##*/zoneinfo/posix/}" ;;
        */zoneinfo/right/*) live_tz="''${target##*/zoneinfo/right/}" ;;
        */zoneinfo/*)       live_tz="''${target##*/zoneinfo/}" ;;
        *)                  live_tz="" ;;
      esac
      if [ -n "$live_tz" ] && [ ! -f "/etc/zoneinfo/$live_tz" ]; then
        live_tz=""
      fi
    fi
  '';
in
{
  config = lib.mkMerge [
    {
      i18n.defaultLocale = "en_US.UTF-8";

      # Keyboard layouts (US + RU, toggle with Ctrl+Space)
      services.xserver.xkb = {
        layout = "us,ru";
        options = "grp:ctrl_space_toggle";
      };
      console.useXkbConfig = true;

      # Wayland CJK input method (Chinese, Japanese, Korean)
      i18n.inputMethod = lib.mkIf config.amethelune.locale.inputMethod.enable {
        enable = true;
        type = "fcitx5";
        fcitx5 = {
          waylandFrontend = true;
          addons = with pkgs; [
            fcitx5-gtk
            kdePackages.fcitx5-qt
            qt6Packages.fcitx5-chinese-addons
            fcitx5-rime
            rime-data
            fcitx5-hangul
            fcitx5-mozc
          ];
        };
      };
    }

    (lib.mkIf tzCfg.enable {
      # Automatic timezone via BeaconDB geolocation, backed by /var/lib/timezone
      # (persisted on /persist) so offline boots keep the previous location's timezone.
      time.timeZone = null;
      services.automatic-timezoned.enable = true;
      services.geoclue2.geoProviderUrl = "https://api.beacondb.net/v1/geolocate";

      systemd.services.amethelune-timezone-restore = {
        description = "Restore last known timezone before desktop and clock start";
        wantedBy = [ "sysinit.target" ];
        before = [
          "sysinit.target"
          "shutdown.target"
          "systemd-timedated.service"
          "automatic-timezoned.service"
          "display-manager.service"
        ];
        after = [
          "local-fs.target"
          "systemd-tmpfiles-setup.service"
        ];
        conflicts = [ "shutdown.target" ];
        unitConfig.DefaultDependencies = false;
        path = [ pkgs.coreutils ];
        serviceConfig = {
          Type = "oneshot";
          RemainAfterExit = true;
        };
        script = ''
          set -euo pipefail
          mkdir -p ${stateDir}

          saved_tz=""
          if [ -s ${stateFile} ]; then
            saved_tz="$(tr -d '\r\n' < ${stateFile})"
          fi

          if [ -n "$saved_tz" ] && [ -f "/etc/zoneinfo/$saved_tz" ]; then
            ln -sfn "/etc/zoneinfo/$saved_tz" /etc/localtime
            exit 0
          fi

          ${readLiveTz}
          if [ -n "$live_tz" ]; then
            printf '%s\n' "$live_tz" > ${stateFile}.tmp
            chmod 0644 ${stateFile}.tmp
            mv ${stateFile}.tmp ${stateFile}
            exit 0
          fi

          if [ -f "/etc/zoneinfo/${tzCfg.fallback}" ]; then
            ln -sfn "/etc/zoneinfo/${tzCfg.fallback}" /etc/localtime
          fi
        '';
      };

      systemd.services.amethelune-timezone-save = {
        description = "Persist /etc/localtime changes to /var/lib/timezone";
        after = [ "amethelune-timezone-restore.service" ];
        path = [ pkgs.coreutils ];
        serviceConfig.Type = "oneshot";
        script = ''
          set -euo pipefail
          mkdir -p ${stateDir}

          ${readLiveTz}
          if [ -z "$live_tz" ]; then
            exit 0
          fi

          current_tz=""
          if [ -s ${stateFile} ]; then
            current_tz="$(tr -d '\r\n' < ${stateFile})"
          fi

          if [ "$live_tz" != "$current_tz" ]; then
            printf '%s\n' "$live_tz" > ${stateFile}.tmp
            chmod 0644 ${stateFile}.tmp
            mv ${stateFile}.tmp ${stateFile}
            echo "Persisted timezone change: ''${current_tz:-unset} -> $live_tz"
          fi
        '';
      };

      systemd.paths.amethelune-timezone-save = {
        description = "Watch /etc/localtime for timezone updates";
        wantedBy = [ "multi-user.target" ];
        after = [ "amethelune-timezone-restore.service" ];
        pathConfig = {
          PathChanged = "/etc/localtime";
          Unit = "amethelune-timezone-save.service";
        };
      };
    })

    (lib.mkIf (!tzCfg.enable) {
      time.timeZone = lib.mkDefault tzCfg.fallback;
    })
  ];
}
