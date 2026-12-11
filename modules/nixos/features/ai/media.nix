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
  effectiveVram = aiLib.effectiveVramGB specs;

  enabled = resolved.image != "off" || resolved.video != "off";
  isHeavy = resolved.image == "heavy" || resolved.video != "off";
  useRocm = effectiveAccel == "rocm";
  useCuda = effectiveAccel == "cuda";
  bindHost = if (cfg.tailscale.expose && !cfg.tailscale.https) then "0.0.0.0" else "127.0.0.1";

  defaultImage =
    if useRocm then
      "yanwk/comfyui-boot:rocm"
    else if useCuda then
      "yanwk/comfyui-boot:cu126-slim"
    else
      "yanwk/comfyui-boot:cpu";

  imageTag = if cfg.image.containerImage != null then cfg.image.containerImage else defaultImage;

  dataDir = "${cfg.storageDir}/comfyui";
  modelsDir = "${dataDir}/models";
  curlBin = lib.getExe pkgs.curl;
  cliArgs = lib.concatStringsSep " " (
    [
      "--listen"
      bindHost
      "--port"
      (toString cfg.image.port)
    ]
    ++ lib.optionals (isHeavy && effectiveVram >= 24) [ "--highvram" ]
  );

  # Curated ComfyUI video model packs (official Lightricks & Comfy-Org repackaged weights).
  # Downloaded on-demand via `ai pull-video` into `${modelsDir}` with resumable transfers.
  defaultPacks = lib.concatStringsSep " " cfg.video.modelPacks;

  aiPullVideo = pkgs.writeShellScriptBin "ai-pull-video" ''
    set -euo pipefail

    MODELS_DIR="${modelsDir}"
    DEFAULT_PACKS=(${defaultPacks})

    usage() {
      cat <<'EOF'
    Usage: ai pull-video [pack...]

    Downloads curated ComfyUI video model packs into ${modelsDir}.
    With no arguments, downloads the host's configured packs: ${defaultPacks}

    Available packs:
      ltx-video   Fast 2B T2V/I2V (LTX-Video v0.9.5 + T5-XXL FP16)
      wan22-5b    Balanced 5B TI2V (Wan 2.2 5B FP16 + UMT5-XXL FP8 + Wan 2.2 VAE)
      wan22-14b   Heavy 14B T2V MoE (Wan 2.2 14B High/Low FP8 + UMT5-XXL FP8 + Wan 2.1 VAE)

    Options:
      --list      Show available packs and configured defaults
      -h, --help  Show this help
    EOF
    }

    fetch() {
      local subdir="$1"
      local filename="$2"
      local url="$3"
      local dest="$MODELS_DIR/$subdir/$filename"
      local part="$dest.part"

      mkdir -p "$MODELS_DIR/$subdir"
      if [ -f "$dest" ]; then
        echo "  [skip] $subdir/$filename (already present)"
        return 0
      fi

      echo "  [get]  $subdir/$filename"
      local auth_args=()
      if [ -n "''${HF_TOKEN:-}" ]; then
        auth_args=(-H "Authorization: Bearer $HF_TOKEN")
      fi
      ${curlBin} -fL --retry 3 --retry-delay 5 --continue-at - "''${auth_args[@]}" -o "$part" "$url"
      mv "$part" "$dest"
    }

    pull_pack() {
      local pack="$1"
      echo ">>> Pack: $pack"
      case "$pack" in
        ltx-video)
          fetch "checkpoints" "ltx-video-2b-v0.9.5.safetensors" \
            "https://huggingface.co/Lightricks/LTX-Video/resolve/main/ltx-video-2b-v0.9.5.safetensors"
          fetch "text_encoders" "t5xxl_fp16.safetensors" \
            "https://huggingface.co/comfyanonymous/flux_text_encoders/resolve/main/t5xxl_fp16.safetensors"
          ;;
        wan22-5b)
          fetch "diffusion_models" "wan2.2_ti2v_5B_fp16.safetensors" \
            "https://huggingface.co/Comfy-Org/Wan_2.2_ComfyUI_Repackaged/resolve/main/split_files/diffusion_models/wan2.2_ti2v_5B_fp16.safetensors"
          fetch "text_encoders" "umt5_xxl_fp8_e4m3fn_scaled.safetensors" \
            "https://huggingface.co/Comfy-Org/Wan_2.1_ComfyUI_repackaged/resolve/main/split_files/text_encoders/umt5_xxl_fp8_e4m3fn_scaled.safetensors"
          fetch "vae" "wan2.2_vae.safetensors" \
            "https://huggingface.co/Comfy-Org/Wan_2.2_ComfyUI_Repackaged/resolve/main/split_files/vae/wan2.2_vae.safetensors"
          ;;
        wan22-14b)
          fetch "diffusion_models" "wan2.2_t2v_high_noise_14B_fp8_scaled.safetensors" \
            "https://huggingface.co/Comfy-Org/Wan_2.2_ComfyUI_Repackaged/resolve/main/split_files/diffusion_models/wan2.2_t2v_high_noise_14B_fp8_scaled.safetensors"
          fetch "diffusion_models" "wan2.2_t2v_low_noise_14B_fp8_scaled.safetensors" \
            "https://huggingface.co/Comfy-Org/Wan_2.2_ComfyUI_Repackaged/resolve/main/split_files/diffusion_models/wan2.2_t2v_low_noise_14B_fp8_scaled.safetensors"
          fetch "text_encoders" "umt5_xxl_fp8_e4m3fn_scaled.safetensors" \
            "https://huggingface.co/Comfy-Org/Wan_2.1_ComfyUI_repackaged/resolve/main/split_files/text_encoders/umt5_xxl_fp8_e4m3fn_scaled.safetensors"
          fetch "vae" "wan_2.1_vae.safetensors" \
            "https://huggingface.co/Comfy-Org/Wan_2.1_ComfyUI_repackaged/resolve/main/split_files/vae/wan_2.1_vae.safetensors"
          ;;
        *)
          echo "Unknown video model pack: $pack" >&2
          echo "Valid packs: ltx-video, wan22-5b, wan22-14b" >&2
          exit 1
          ;;
      esac
    }

    case "''${1:-}" in
      -h|--help)
        usage
        exit 0
        ;;
      --list)
        usage
        exit 0
        ;;
    esac

    if [ ! -w "$MODELS_DIR" ] && [ "$(id -u)" -ne 0 ]; then
      exec sudo --preserve-env=HF_TOKEN "$0" "$@"
    fi

    if [ "$#" -gt 0 ]; then
      PACKS=("$@")
    elif [ "''${#DEFAULT_PACKS[@]}" -gt 0 ]; then
      PACKS=("''${DEFAULT_PACKS[@]}")
    else
      echo "No video model packs configured. Pass a pack name (e.g. 'ai pull-video wan22-5b') or run '--list'."
      exit 0
    fi

    echo "ComfyUI models dir: $MODELS_DIR (video mode: ${resolved.video}, accel: ${effectiveAccel})"
    echo "Packs: ''${PACKS[*]}"
    echo ""
    for pack in "''${PACKS[@]}"; do
      pull_pack "$pack"
    done
    echo ""
    echo "Done. Start ComfyUI with 'ai start video' (or 'ai mode image') and open Workflow -> Browse Templates -> Video."
  '';
in
{
  config = lib.mkIf enabled {
    assertions = [
      {
        assertion = containersBackend != "off";
        message = "amethelune.features.ai.image/video requires amethelune.features.containers.backend (docker or podman) on '${host}'.";
      }
    ];

    virtualisation.oci-containers = {
      backend = lib.mkDefault containersBackend;

      containers.comfyui = {
        image = imageTag;
        autoStart = cfg.image.autoStart || cfg.video.autoStart;

        extraOptions = [
          "--network=host"
          "--ipc=host"
        ]
        ++ lib.optionals useRocm [
          "--device=/dev/kfd"
          "--device=/dev/dri"
          # Pass numeric host GIDs so Docker doesn't fail looking up `render` in the container's /etc/group
          "--group-add=${toString config.ids.gids.video}"
          "--group-add=${toString config.ids.gids.render}"
          "--security-opt=seccomp=unconfined"
        ]
        ++ lib.optionals useCuda [
          "--gpus=all"
        ];

        volumes = [
          "${dataDir}/storage:/root"
          "${dataDir}/models:/root/ComfyUI/models"
          "${dataDir}/custom_nodes:/root/ComfyUI/custom_nodes"
          "${dataDir}/input:/root/ComfyUI/input"
          "${dataDir}/output:/root/ComfyUI/output"
          "${dataDir}/user:/root/ComfyUI/user"
        ];

        environment = {
          CLI_ARGS = cliArgs;
        }
        // lib.optionalAttrs useRocm {
          TORCH_ROCM_AOTRITON_ENABLE_EXPERIMENTAL = "1";
        }
        // lib.optionalAttrs (useRocm && cfg.rocmOverrideGfx != null) {
          HSA_OVERRIDE_GFX_VERSION = cfg.rocmOverrideGfx;
        };
      };
    };

    # Exclude massive re-downloadable checkpoints and container runtime cache from Borg,
    # while keeping `${dataDir}/user` (saved workflows) and `${dataDir}/output` backed up.
    amethelune.features.backups.borg.extraExcludes = [
      "/persist${dataDir}/models"
      "/persist${dataDir}/storage"
    ];

    systemd.tmpfiles.rules = [
      "d ${cfg.storageDir} 0755 root root -"
      "d ${dataDir} 0755 root root -"
      "d ${dataDir}/storage 0755 root root -"
      "d ${modelsDir} 0755 root root -"
      "d ${modelsDir}/checkpoints 0755 root root -"
      "d ${modelsDir}/diffusion_models 0755 root root -"
      "d ${modelsDir}/text_encoders 0755 root root -"
      "d ${modelsDir}/vae 0755 root root -"
      "d ${dataDir}/custom_nodes 0755 root root -"
      "d ${dataDir}/input 0755 root root -"
      "d ${dataDir}/output 0755 root root -"
      "d ${dataDir}/user 0755 root root -"
    ];

    environment.systemPackages = [ aiPullVideo ];
  };
}
