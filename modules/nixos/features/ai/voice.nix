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
  containersBackend = config.amethelune.features.containers.backend;

  effectiveAccel = aiLib.resolveAcceleration {
    inherit specs;
    configured = cfg.acceleration;
  };
  resolved = aiLib.resolveModes { inherit cfg specs; };

  enabled = resolved.voice != "off";
  isHeavy = resolved.voice == "heavy";
  useCuda = effectiveAccel == "cuda";
  bindHost = if cfg.tailscale.expose then "0.0.0.0" else "127.0.0.1";
  cacheDir = "${cfg.storageDir}/voice/hf-cache";
  apiBase = "http://127.0.0.1:${toString cfg.voice.port}";
  curlBin = lib.getExe pkgs.curl;
  jqBin = lib.getExe pkgs.jq;

  defaultPacks = lib.concatStringsSep " " cfg.voice.voicePacks;
  extraModels = lib.concatStringsSep " " cfg.voice.extraModels;

  aiPullVoices = pkgs.writeShellScriptBin "ai-pull-voices" ''
    set -euo pipefail

    API_BASE="${apiBase}"
    DEFAULT_PACKS=(${defaultPacks})
    EXTRA_MODELS=(${extraModels})

    usage() {
      cat <<'EOF'
    Usage: ai pull-voices [pack|model_id...]

    Downloads curated Speaches TTS voice packs into ${cacheDir}.
    With no arguments, downloads the host's configured packs: ${defaultPacks}
    ${lib.optionalString (cfg.voice.extraModels != [ ]) "Plus configured extraModels: ${extraModels}"}

    Available packs:
      kokoro      Kokoro 82M ONNX (54 multilingual voices)
      piper-en    All English Piper voices from the Speaches registry (~2.5 GB)
      piper-all   All Piper voices from the Speaches registry (~9 GB)

    You can also pass any explicit Speaches model ID (e.g. speaches-ai/piper-en_US-lessac-medium).

    Options:
      --list      Show available packs and configured defaults
      -h, --help  Show this help
    EOF
    }

    case "''${1:-}" in
      -h|--help|--list)
        usage
        exit 0
        ;;
    esac

    if ! INSTALLED_JSON="$(${curlBin} -fsS "$API_BASE/v1/models" 2>/dev/null)"; then
      echo "Speaches is not reachable at $API_BASE." >&2
      echo "Start it first with: ai start voice" >&2
      exit 1
    fi

    INSTALLED_IDS="$(printf '%s\n' "$INSTALLED_JSON" | ${jqBin} -r '.data[].id')"

    TARGETS=()
    if [ "$#" -gt 0 ]; then
      TARGETS=("$@")
    else
      TARGETS=("''${DEFAULT_PACKS[@]}" "''${EXTRA_MODELS[@]}")
    fi

    if [ "''${#TARGETS[@]}" -eq 0 ]; then
      echo "No voice packs configured. Pass a pack name (e.g. 'ai pull-voices piper-all') or run '--list'."
      exit 0
    fi

    REGISTRY_JSON=""
    ensure_registry() {
      if [ -z "$REGISTRY_JSON" ]; then
        REGISTRY_JSON="$(${curlBin} -fsS "$API_BASE/v1/registry?task=text-to-speech")"
      fi
    }

    MODELS=()
    for target in "''${TARGETS[@]}"; do
      case "$target" in
        kokoro)
          MODELS+=("speaches-ai/Kokoro-82M-v1.0-ONNX")
          ;;
        piper-en)
          ensure_registry
          while IFS= read -r id; do
            [ -n "$id" ] && MODELS+=("$id")
          done < <(printf '%s\n' "$REGISTRY_JSON" | ${jqBin} -r '.data[].id | select(contains("piper-en_"))')
          ;;
        piper-all)
          ensure_registry
          while IFS= read -r id; do
            [ -n "$id" ] && MODELS+=("$id")
          done < <(printf '%s\n' "$REGISTRY_JSON" | ${jqBin} -r '.data[].id | select(contains("piper-"))')
          ;;
        */*)
          MODELS+=("$target")
          ;;
        *)
          echo "Unknown voice pack or model ID: $target" >&2
          echo "Valid packs: kokoro, piper-en, piper-all (or a full Speaches model ID like speaches-ai/piper-en_US-lessac-medium)" >&2
          exit 1
          ;;
      esac
    done

    # Deduplicate while preserving order
    UNIQUE_MODELS=()
    declare -A SEEN=()
    for m in "''${MODELS[@]}"; do
      if [ -z "''${SEEN[$m]:-}" ]; then
        SEEN["$m"]=1
        UNIQUE_MODELS+=("$m")
      fi
    done

    TOTAL="''${#UNIQUE_MODELS[@]}"
    echo "Speaches API: $API_BASE (voice mode: ${resolved.voice})"
    echo "Target models: $TOTAL"
    echo ""

    FAILED=()
    IDX=0
    for model in "''${UNIQUE_MODELS[@]}"; do
      IDX=$((IDX + 1))
      if printf '%s\n' "$INSTALLED_IDS" | grep -Fqx "$model"; then
        printf "  [%d/%d] [skip] %s (already installed)\n" "$IDX" "$TOTAL" "$model"
        continue
      fi

      printf "  [%d/%d] [get]  %s\n" "$IDX" "$TOTAL" "$model"
      if ! ${curlBin} -fsS -X POST "$API_BASE/v1/models/$model" >/dev/null; then
        echo "    [warn] failed to pull $model" >&2
        FAILED+=("$model")
      fi
    done

    echo ""
    if [ "''${#FAILED[@]}" -gt 0 ]; then
      echo "Completed with ''${#FAILED[@]} failure(s):" >&2
      printf '  - %s\n' "''${FAILED[@]}" >&2
      exit 1
    fi
    echo "Done. All $TOTAL voice model(s) are ready in Speaches."
  '';
in
{
  config = lib.mkIf enabled {
    assertions = [
      {
        assertion = containersBackend != "off";
        message = "amethelune.features.ai.voice requires amethelune.features.containers.backend (docker or podman) on '${host}'.";
      }
    ];

    # Speaches provides an OpenAI-compatible STT (Faster-Whisper) + TTS (Kokoro) API
    # that plugs directly into both Open WebUI and SillyTavern.
    # On AMD/Intel hosts it runs on CPU/ONNX, leaving 100% of GPU VRAM free for LLMs and ComfyUI.
    virtualisation.oci-containers = {
      backend = lib.mkDefault containersBackend;

      containers.speaches = {
        image =
          if useCuda then
            "ghcr.io/speaches-ai/speaches:latest-cuda"
          else
            "ghcr.io/speaches-ai/speaches:latest-cpu";
        autoStart = cfg.voice.autoStart;

        extraOptions = [ "--network=host" ] ++ lib.optionals useCuda [ "--gpus=all" ];

        volumes = [
          "${cacheDir}:/home/ubuntu/.cache/huggingface"
        ];

        environment = {
          UVICORN_HOST = bindHost;
          UVICORN_PORT = toString cfg.voice.port;
          WHISPER__MODEL =
            if isHeavy then "Systran/faster-whisper-large-v3-turbo" else "Systran/faster-whisper-base";
          WHISPER__INFERENCE_DEVICE = if useCuda then "cuda" else "cpu";
          WHISPER__COMPUTE_TYPE = if useCuda then "float16" else "int8";
          WHISPER__TTL = "300";
          LOOPBACK_HOST_URL = "http://127.0.0.1:${toString cfg.voice.port}";
        };
      };
    };

    # Keep re-downloadable HuggingFace voice weights out of Borg backups.
    amethelune.features.backups.borg.extraExcludes = [
      "/persist${cacheDir}"
    ];

    systemd.tmpfiles.rules = [
      "d ${cfg.storageDir} 0755 root root -"
      "d ${cfg.storageDir}/voice 0755 1000 1000 -"
      "d ${cacheDir} 0755 1000 1000 -"
    ];

    environment.systemPackages = [ aiPullVoices ];
  };
}
