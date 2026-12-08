{ lib, ... }:
{
  # Focused coding & general productivity AI stack.
  # Local LLMs (coding + general + embeddings) + Open WebUI + SearXNG; no voice, roleplay, or diffusion.
  amethelune.features.ai = {
    text = {
      mode = lib.mkDefault "auto";
      modelSets = lib.mkDefault [
        "general"
        "coding"
        "embeddings"
      ];
      autoStart = lib.mkDefault true;
    };

    chat = {
      mode = lib.mkDefault "heavy";
      autoStart = lib.mkDefault true;
    };

    roleplay.mode = lib.mkDefault "off";
    voice.mode = lib.mkDefault "off";
    image.mode = lib.mkDefault "off";
    video.mode = lib.mkDefault "off";
  };
}
