{ lib, ... }:
let
  inherit (lib) mkOption mkEnableOption types;

  autoModeType = types.enum [
    "off"
    "auto"
    "light"
    "heavy"
  ];

  simpleModeType = types.enum [
    "off"
    "light"
    "heavy"
  ];
in
{
  options.amethelune.features.ai = {
    storageDir = mkOption {
      type = types.str;
      default = "/var/lib/ai";
      description = "Shared root directory for AI models, outputs, and container state.";
    };

    acceleration = mkOption {
      type = types.enum [
        "auto"
        "rocm"
        "cuda"
        "vulkan"
        "cpu"
      ];
      default = "auto";
      description = "GPU compute backend for local AI services ('auto' derives from host.specs.gpu).";
    };

    rocmOverrideGfx = mkOption {
      type = types.nullOr types.str;
      default = null;
      example = "11.5.1";
      description = "Optional HSA_OVERRIDE_GFX_VERSION for AMD ROCm GPUs/APUs not yet in upstream ROCm's default target list.";
    };

    tailscale = {
      expose = mkEnableOption "Expose local AI services over the Tailscale mesh (tailscale0)";

      https = mkEnableOption "Serve AI web UIs over real HTTPS via Tailscale Serve (requires HTTPS enabled in Tailscale admin console)";
    };

    server = {
      inhibitSleep = mkEnableOption "Prevent idle suspend/hibernation while acting as a home AI provider";
    };

    client = {
      enable = mkEnableOption "Configure this host as a remote AI client (CLI/env pointed at remoteHost)";

      remoteHost = mkOption {
        type = types.nullOr types.str;
        default = null;
        example = "moonbox";
        description = "Tailscale hostname or IP of the primary AI provider host.";
      };

      https = mkEnableOption "Use HTTPS MagicDNS URLs when the remote AI provider enables tailscale.https";
    };

    text = {
      mode = mkOption {
        type = autoModeType;
        default = "off";
        description = "Local LLM inference tier (off | auto | light | heavy).";
      };

      modelSets = mkOption {
        type = types.listOf (
          types.enum [
            "general"
            "coding"
            "roleplay"
            "embeddings"
          ]
        );
        default = [ "general" ];
        description = "Model families to curate for this host based on hardware specs.";
      };

      autoPullModels = mkOption {
        type = types.bool;
        default = false;
        description = "Automatically pull tier-matched Ollama models via systemd (disabled by default to keep VM/initial boots fast).";
      };

      extraModels = mkOption {
        type = types.listOf types.str;
        default = [ ];
        description = "Additional Ollama model tags to include alongside spec-derived defaults.";
      };

      autoStart = mkOption {
        type = types.bool;
        default = true;
        description = "Start local LLM inference automatically on boot.";
      };

      keepAlive = mkOption {
        type = types.str;
        default = "5m";
        description = "How long Ollama keeps loaded models in memory after inactivity.";
      };

      port = mkOption {
        type = types.port;
        default = 11434;
        description = "Listening port for Ollama API.";
      };
    };

    chat = {
      mode = mkOption {
        type = simpleModeType;
        default = "off";
        description = "General/work chat UI (off | light = Open WebUI | heavy = Open WebUI + SearXNG).";
      };

      autoStart = mkOption {
        type = types.bool;
        default = true;
        description = "Start the chat frontend automatically on boot.";
      };

      port = mkOption {
        type = types.port;
        default = 3000;
        description = "Listening port for Open WebUI.";
      };

      searxPort = mkOption {
        type = types.port;
        default = 8888;
        description = "Localhost-only port for SearXNG (enabled when chat.mode = 'heavy').";
      };
    };

    roleplay = {
      mode = mkOption {
        type = simpleModeType;
        default = "off";
        description = "Character & roleplay frontend via SillyTavern (off | light = text-only | heavy = wired to voice & image).";
      };

      autoStart = mkOption {
        type = types.bool;
        default = false;
        description = "Start SillyTavern automatically on boot (defaults to on-demand).";
      };

      port = mkOption {
        type = types.port;
        default = 8000;
        description = "Listening port for SillyTavern.";
      };
    };

    voice = {
      mode = mkOption {
        type = autoModeType;
        default = "off";
        description = "Local STT + TTS voice stack (off | auto | light | heavy).";
      };

      autoStart = mkOption {
        type = types.bool;
        default = false;
        description = "Start voice services automatically on boot (defaults to on-demand).";
      };

      port = mkOption {
        type = types.port;
        default = 8001;
        description = "Listening port for the OpenAI-compatible voice API.";
      };

      voicePacks = mkOption {
        type = types.listOf (
          types.enum [
            "kokoro"
            "piper-en"
            "piper-all"
          ]
        );
        default = [
          "kokoro"
          "piper-all"
        ];
        description = "Curated Speaches TTS voice packs to download with `ai pull-voices` (kokoro = Kokoro 82M 54 multilingual voices, piper-en = all English Piper voices, piper-all = all Piper voices in the Speaches registry).";
      };

      extraModels = mkOption {
        type = types.listOf types.str;
        default = [ ];
        example = [ "speaches-ai/piper-en_US-lessac-medium" ];
        description = "Additional Speaches TTS/STT model IDs to download with `ai pull-voices`.";
      };
    };

    image = {
      mode = mkOption {
        type = autoModeType;
        default = "off";
        description = "Local image generation via ComfyUI (off | auto | light | heavy).";
      };

      autoStart = mkOption {
        type = types.bool;
        default = false;
        description = "Start ComfyUI automatically on boot (defaults to on-demand to preserve VRAM).";
      };

      port = mkOption {
        type = types.port;
        default = 8188;
        description = "Listening port for ComfyUI.";
      };

      containerImage = mkOption {
        type = types.nullOr types.str;
        default = null;
        example = "yanwk/comfyui-boot:rocm";
        description = "Optional override for the ComfyUI OCI image (defaults to an accelerator-matched image).";
      };
    };

    video = {
      mode = mkOption {
        type = autoModeType;
        default = "off";
        description = "Local video generation workflows/models extending ComfyUI (off | auto | light | heavy).";
      };

      modelPacks = mkOption {
        type = types.listOf (
          types.enum [
            "ltx-video"
            "wan22-5b"
            "wan22-14b"
          ]
        );
        default = [
          "ltx-video"
          "wan22-5b"
        ];
        description = "Curated ComfyUI video model packs to download with `ai pull-video` (ltx-video = fast 2B, wan22-5b = balanced 5B TI2V, wan22-14b = heavy 14B T2V MoE).";
      };

      autoStart = mkOption {
        type = types.bool;
        default = false;
        description = "Start video-capable ComfyUI automatically on boot (defaults to on-demand).";
      };
    };
  };
}
