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
  host = config.amethelune.host.name;
  backend = config.amethelune.features.containers.backend;

  tier = aiLib.resolveHardwareTier specs;
  resolved = aiLib.resolveModes { inherit cfg specs; };

  anyLocalEnabled = lib.any (m: m != "off") (lib.attrValues resolved);
  isClientOnly = cfg.client.enable && !anyLocalEnabled;

  containerPrefix = if backend == "podman" then "podman" else "docker";

  # Map each enabled functional category to its concrete systemd unit(s).
  units = {
    text = lib.optionals (resolved.text != "off") [ "ollama.service" ];
    chat =
      lib.optionals (resolved.chat != "off") [ "${containerPrefix}-open-webui.service" ]
      ++ lib.optionals (resolved.chat == "heavy") [ "searx.service" ];
    roleplay = lib.optionals (resolved.roleplay != "off") [
      "${containerPrefix}-sillytavern.service"
    ];
    voice = lib.optionals (resolved.voice != "off") [ "${containerPrefix}-speaches.service" ];
    image = lib.optionals (resolved.image != "off" || resolved.video != "off") [
      "${containerPrefix}-comfyui.service"
    ];
  };

  allUnits = lib.unique (lib.concatLists (lib.attrValues units));

  joinUnits = list: lib.concatStringsSep " " list;

  tailscaleBin = lib.getExe config.services.tailscale.package;
  jqBin = lib.getExe pkgs.jq;
  useTailscaleHttps = cfg.tailscale.expose && cfg.tailscale.https;

  localCli = pkgs.writeShellScriptBin "ai" ''
        set -euo pipefail

        TEXT_UNITS=(${joinUnits units.text})
        CHAT_UNITS=(${joinUnits units.chat})
        RP_UNITS=(${joinUnits units.roleplay})
        VOICE_UNITS=(${joinUnits units.voice})
        IMAGE_UNITS=(${joinUnits units.image})
        ALL_UNITS=(${joinUnits allUnits})

        run_ctl() {
          local action="$1"
          shift
          if [ "$#" -gt 0 ]; then
            sudo systemctl "$action" "$@"
          fi
        }

        unit_state() {
          local u="$1"
          systemctl is-active "$u" 2>/dev/null || true
        }

        show_group() {
          local label="$1"
          local url="$2"
          shift 2
          if [ "$#" -eq 0 ]; then
            printf "  %-10s disabled\n" "$label"
            return
          fi
          local states=()
          for u in "$@"; do
            states+=("$u:$(unit_state "$u")")
          done
          printf "  %-10s %-38s %s\n" "$label" "''${states[*]}" "$url"
        }

        web_origin() {
          if [ "${if useTailscaleHttps then "1" else "0"}" = "1" ]; then
            local fqdn
            fqdn="$(${tailscaleBin} status --json 2>/dev/null | ${jqBin} -r '.Self.DNSName // "" | rtrimstr(".")' || true)"
            if [ -n "$fqdn" ]; then
              echo "https://$fqdn"
              return
            fi
          fi
          echo "http://${host}"
        }

        cmd_status() {
          local web_base
          web_base="$(web_origin)"
          echo "Amethelune AI — host: ${host} (tier: ${tier}, tailscale: ${
            if useTailscaleHttps then
              "https"
            else if cfg.tailscale.expose then
              "exposed"
            else
              "local-only"
          })"
          show_group "text"     "http://${host}:${toString cfg.text.port}"     "''${TEXT_UNITS[@]}"
          show_group "chat"     "$web_base:${toString cfg.chat.port}"          "''${CHAT_UNITS[@]}"
          show_group "roleplay" "$web_base:${toString cfg.roleplay.port}"      "''${RP_UNITS[@]}"
          show_group "voice"    "http://${host}:${toString cfg.voice.port}"    "''${VOICE_UNITS[@]}"
          show_group "image"    "$web_base:${toString cfg.image.port}"         "''${IMAGE_UNITS[@]}"
        }

        cmd_mode() {
          local mode="''${1:-}"
          case "$mode" in
            code|assistant)
              run_ctl stop "''${RP_UNITS[@]}" "''${VOICE_UNITS[@]}" "''${IMAGE_UNITS[@]}"
              run_ctl start "''${TEXT_UNITS[@]}" "''${CHAT_UNITS[@]}"
              ;;
            roleplay|rp)
              run_ctl stop "''${CHAT_UNITS[@]}"
              run_ctl start "''${TEXT_UNITS[@]}" "''${RP_UNITS[@]}" "''${VOICE_UNITS[@]}" "''${IMAGE_UNITS[@]}"
              ;;
            image|media)
              run_ctl stop "''${TEXT_UNITS[@]}" "''${CHAT_UNITS[@]}" "''${RP_UNITS[@]}" "''${VOICE_UNITS[@]}"
              run_ctl start "''${IMAGE_UNITS[@]}"
              ;;
            studio|all)
              run_ctl start "''${ALL_UNITS[@]}"
              ;;
            off|gaming)
              run_ctl stop "''${ALL_UNITS[@]}"
              ;;
            *)
              echo "Unknown mode: $mode" >&2
              echo "Usage: ai mode <code|roleplay|image|studio|off>" >&2
              exit 1
              ;;
          esac
          cmd_status
        }

        cmd_unit() {
          local action="$1"
          local target="''${2:-}"
          case "$target" in
            text)     run_ctl "$action" "''${TEXT_UNITS[@]}" ;;
            chat)     run_ctl "$action" "''${CHAT_UNITS[@]}" ;;
            roleplay|rp) run_ctl "$action" "''${RP_UNITS[@]}" ;;
            voice)    run_ctl "$action" "''${VOICE_UNITS[@]}" ;;
            image|video) run_ctl "$action" "''${IMAGE_UNITS[@]}" ;;
            all)      run_ctl "$action" "''${ALL_UNITS[@]}" ;;
            *)
              echo "Unknown category: $target" >&2
              echo "Usage: ai $action <text|chat|roleplay|voice|image|all>" >&2
              exit 1
              ;;
          esac
        }

        case "''${1:-status}" in
          status) cmd_status ;;
          mode)   cmd_mode "''${2:-}" ;;
          start)  cmd_unit start "''${2:-}" ;;
          stop)   cmd_unit stop "''${2:-}" ;;
          pull) exec ai-pull-models ;;
          pull-voices)
            shift
            exec ai-pull-voices "$@"
            ;;
          pull-video)
            shift
            exec ai-pull-video "$@"
            ;;
          -h|--help|help)
            cat <<'EOF'
    Usage: ai <command> [args]

    Commands:
      status                         Show AI service status and endpoints
      mode <code|roleplay|image|studio|off>
                                     Switch active AI workflow (no rebuild needed)
      start <text|chat|roleplay|voice|image|all>
      stop  <text|chat|roleplay|voice|image|all>
      pull                           Pull spec-curated Ollama models
      pull-voices [pack|model...]    Download curated Speaches TTS voice packs
      pull-video [pack...]           Download curated ComfyUI video model packs
    EOF
            ;;
          *)
            echo "Unknown command: $1 (try: ai help)" >&2
            exit 1
            ;;
        esac
  '';

  remote = cfg.client.remoteHost;
  clientCli = pkgs.writeShellScriptBin "ai" ''
        set -euo pipefail
        REMOTE="${toString remote}"

        case "''${1:-status}" in
          urls)
            WEB_BASE="http://$REMOTE"
            if [ "${if cfg.client.https then "1" else "0"}" = "1" ]; then
              FQDN="$(${tailscaleBin} status --json 2>/dev/null | ${jqBin} -r --arg h "$REMOTE" '(.Peer // {})[] | select(.HostName == $h or (.DNSName | startswith($h + "."))) | .DNSName | rtrimstr(".")' | head -n1 || true)"
              if [ -n "$FQDN" ]; then
                WEB_BASE="https://$FQDN"
              fi
            fi
            echo "Remote AI provider: $REMOTE (via Tailscale)"
            echo "  Ollama API:   http://$REMOTE:${toString cfg.text.port}"
            echo "  Open WebUI:   $WEB_BASE:${toString cfg.chat.port}"
            echo "  SillyTavern:  $WEB_BASE:${toString cfg.roleplay.port}"
            echo "  ComfyUI:      $WEB_BASE:${toString cfg.image.port}"
            ;;
          status|mode|start|stop|pull|pull-voices|pull-video)
            exec ssh -t "$REMOTE" ai "$@"
            ;;
          -h|--help|help)
            cat <<EOF
    Usage: ai <command> [args]  (remote client -> $REMOTE)

    Commands:
      urls                           Print Tailscale URLs for $REMOTE
      status                         Show live AI service status on $REMOTE
      mode <code|roleplay|image|studio|off>
                                     Switch active AI workflow on $REMOTE over SSH
      start|stop <category>          Start or stop a single category on $REMOTE
      pull                           Pull curated Ollama models on $REMOTE
      pull-voices [pack|model...]    Download curated Speaches TTS voice packs on $REMOTE
      pull-video [pack...]           Download curated ComfyUI video models on $REMOTE
    EOF
            ;;
          *)
            echo "Unknown command: $1 (try: ai help)" >&2
            exit 1
            ;;
        esac
  '';
in
{
  config = lib.mkMerge [
    (lib.mkIf anyLocalEnabled {
      environment.systemPackages = [ localCli ];
    })

    (lib.mkIf isClientOnly {
      environment.systemPackages = [ clientCli ];
    })
  ];
}
