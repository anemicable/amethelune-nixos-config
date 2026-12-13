{ lib, ... }:
{
  # Full multimodal workstation + home AI provider profile (ideal for `moonbox`).
  # Installs both coding and character/roleplay stacks plus image/video generation.
  # Coding/chat starts by default; heavy creative services (roleplay, voice, image, video) start on-demand
  # via the runtime `ai` mode switcher so VRAM stays free until needed.
  amethelune.features.ai = {
    tailscale = {
      expose = lib.mkDefault true;
      https = lib.mkDefault false;
    };

    text = {
      mode = lib.mkDefault "auto";
      modelSets = lib.mkDefault [
        "general"
        "coding"
        "roleplay"
        "embeddings"
      ];
      autoStart = lib.mkDefault true;
    };

    chat = {
      mode = lib.mkDefault "heavy";
      autoStart = lib.mkDefault true;
    };

    roleplay = {
      mode = lib.mkDefault "heavy";
      autoStart = lib.mkDefault false;
    };

    voice = {
      mode = lib.mkDefault "auto";
      voicePacks = lib.mkDefault [
        "kokoro"
        "piper-all"
      ];
      autoStart = lib.mkDefault false;
    };

    image = {
      mode = lib.mkDefault "auto";
      autoStart = lib.mkDefault false;
    };

    video = {
      mode = lib.mkDefault "auto";
      modelPacks = lib.mkDefault [
        "ltx-video"
        "wan22-5b"
      ];
      autoStart = lib.mkDefault false;
    };
  };
}
