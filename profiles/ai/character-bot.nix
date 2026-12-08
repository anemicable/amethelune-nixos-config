{ lib, ... }:
{
  # Character & roleplay AI stack.
  # Roleplay-tuned LLMs + SillyTavern wired to local voice (STT/TTS) and ComfyUI image generation.
  amethelune.features.ai = {
    text = {
      mode = lib.mkDefault "auto";
      modelSets = lib.mkDefault [ "roleplay" ];
      autoStart = lib.mkDefault true;
    };

    chat.mode = lib.mkDefault "off";

    roleplay = {
      mode = lib.mkDefault "heavy";
      autoStart = lib.mkDefault true;
    };

    voice = {
      mode = lib.mkDefault "auto";
      autoStart = lib.mkDefault true;
    };

    image = {
      mode = lib.mkDefault "auto";
      autoStart = lib.mkDefault false;
    };

    video.mode = lib.mkDefault "off";
  };
}
