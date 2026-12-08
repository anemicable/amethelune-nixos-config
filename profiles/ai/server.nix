{ lib, ... }:
{
  # Dedicated headless home AI provider profile.
  # Exposes all enabled AI services over Tailscale and prevents idle suspend while powered on.
  amethelune.features.ai = {
    tailscale.expose = lib.mkDefault true;
    server.inhibitSleep = lib.mkDefault true;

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

    video = {
      mode = lib.mkDefault "auto";
      autoStart = lib.mkDefault false;
    };
  };
}
