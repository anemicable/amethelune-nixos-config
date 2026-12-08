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

  tier = aiLib.resolveHardwareTier specs;
  effectiveAccel = aiLib.resolveAcceleration {
    inherit specs;
    configured = cfg.acceleration;
  };
  resolved = aiLib.resolveModes { inherit cfg specs; };

  enabled = resolved.text != "off";
  isHeavy = resolved.text == "heavy";
  bindHost = if cfg.tailscale.expose then "0.0.0.0" else "127.0.0.1";

  curatedModels = aiLib.resolveOllamaModels { inherit cfg tier; };

  ollamaPkg =
    if effectiveAccel == "rocm" then
      pkgs.ollama-rocm
    else if effectiveAccel == "cuda" then
      pkgs.ollama-cuda
    else if effectiveAccel == "vulkan" then
      pkgs.ollama-vulkan
    else
      pkgs.ollama-cpu;

  # Allow AMD unified-memory APUs (e.g. Strix Halo) to spill over into ~75% of remaining system RAM via GTT.
  # 1 GiB = 262144 4KiB pages.
  gttPagesLimit = (specs.ramGB * 3 / 4) * 262144;

  # On-demand helper to pull the spec-curated model set without blocking nixos-rebuild or QEMU VMs.
  aiPullModels = pkgs.writeShellScriptBin "ai-pull-models" ''
    set -euo pipefail
    echo "Host tier: ${tier} (text mode: ${resolved.text}, accel: ${effectiveAccel})"
    echo "Model sets: ${lib.concatStringsSep ", " cfg.text.modelSets}"
    echo ""
    ${lib.concatMapStringsSep "\n" (m: ''
      echo ">>> Pulling ${m}..."
      ${lib.getExe ollamaPkg} pull "${m}"
    '') curatedModels}
    echo "Done."
  '';
in
{
  config = lib.mkIf enabled {
    services.ollama = {
      enable = true;
      package = ollamaPkg;
      host = bindHost;
      port = cfg.text.port;
      loadModels = lib.optionals cfg.text.autoPullModels curatedModels;
      rocmOverrideGfx = lib.mkIf (cfg.rocmOverrideGfx != null) cfg.rocmOverrideGfx;

      environmentVariables = {
        OLLAMA_KEEP_ALIVE = cfg.text.keepAlive;
        OLLAMA_FLASH_ATTENTION = "1";
        OLLAMA_KV_CACHE_TYPE = "q8_0";
        OLLAMA_MAX_LOADED_MODELS = if isHeavy then "3" else "1";
        OLLAMA_NUM_PARALLEL = if isHeavy then "4" else "1";
        OLLAMA_CONTEXT_LENGTH = if isHeavy then "32768" else "8192";
      }
      // lib.optionalAttrs cfg.tailscale.expose {
        OLLAMA_ORIGINS = "*";
      };
    };

    # Respect on-demand startup when autoStart = false.
    systemd.services.ollama = lib.mkMerge [
      (lib.mkIf (!cfg.text.autoStart) {
        wantedBy = lib.mkForce [ ];
      })
      (lib.mkIf (effectiveAccel == "rocm" || effectiveAccel == "vulkan") {
        serviceConfig.SupplementaryGroups = [
          "render"
          "video"
        ];
      })
    ];

    # AMD unified-memory GTT tuning so large LLMs can use shared memory cleanly.
    boot.kernelParams = lib.mkIf (specs.gpu == "amd" && specs.unifiedMemory) [
      "ttm.pages_limit=${toString gttPagesLimit}"
      "ttm.page_pool_size=${toString gttPagesLimit}"
    ];

    environment.systemPackages = [ aiPullModels ];
  };
}
