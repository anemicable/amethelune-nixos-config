{ lib, ... }:
{
  # Thin AI client profile (ideal for laptops like `bluebird`).
  # Runs zero heavy local inference and connects to the home AI provider over Tailscale.
  amethelune.features.ai = {
    client = {
      enable = lib.mkDefault true;
      remoteHost = lib.mkDefault "moonbox";
      https = lib.mkDefault false;
    };

    text.mode = lib.mkDefault "off";
    chat.mode = lib.mkDefault "off";
    roleplay.mode = lib.mkDefault "off";
    voice.mode = lib.mkDefault "off";
    image.mode = lib.mkDefault "off";
    video.mode = lib.mkDefault "off";
  };
}
