{
  config,
  lib,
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
  };
}
