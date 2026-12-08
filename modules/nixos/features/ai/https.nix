{
  config,
  lib,
  pkgs,
  ...
}:
let
  aiLib = import ./lib.nix { inherit lib; };
  cfg = config.amethelune.features.ai;
  specs = config.amethelune.host.specs;

  resolved = aiLib.resolveModes { inherit cfg specs; };

  servePorts =
    lib.optional (resolved.chat != "off") cfg.chat.port
    ++ lib.optional (resolved.roleplay != "off") cfg.roleplay.port
    ++ lib.optional (resolved.image != "off" || resolved.video != "off") cfg.image.port;

  enabled = cfg.tailscale.expose && cfg.tailscale.https && servePorts != [ ];

  tailscale = lib.getExe config.services.tailscale.package;
  jq = lib.getExe pkgs.jq;
in
{
  config = lib.mkIf enabled {
    # Expose AI web UIs over browser-trusted HTTPS via Tailscale Serve
    # (https://<host>.<tailnet>.ts.net:<port> -> http://127.0.0.1:<port>).
    # Prerequisite: enable "HTTPS Certificates" once in the Tailscale Admin Console (DNS tab).
    systemd.services.amethelune-ai-tailscale-https = {
      description = "Configure Tailscale Serve HTTPS proxies for Amethelune AI web UIs";
      after = [
        "tailscaled.service"
        "network-online.target"
      ];
      wants = [
        "tailscaled.service"
        "network-online.target"
      ];
      wantedBy = [ "multi-user.target" ];

      serviceConfig = {
        Type = "oneshot";
        RemainAfterExit = true;
      };

      script = ''
        set -euo pipefail

        # Wait up to 30s for tailscaled to reach Running state after boot
        for _ in $(seq 1 15); do
          state="$(${tailscale} status --json 2>/dev/null | ${jq} -r '.BackendState // ""' || true)"
          if [ "$state" = "Running" ]; then
            break
          fi
          sleep 2
        done

        state="$(${tailscale} status --json 2>/dev/null | ${jq} -r '.BackendState // ""' || true)"
        if [ "$state" != "Running" ]; then
          echo "tailscaled is not Running (state: $state); skipping Tailscale Serve setup." >&2
          exit 0
        fi

        ${lib.concatMapStringsSep "\n" (port: ''
          ${tailscale} serve --bg --https=${toString port} http://127.0.0.1:${toString port}
        '') servePorts}
      '';
    };
  };
}
