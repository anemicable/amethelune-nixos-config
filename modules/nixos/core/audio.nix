{ config, lib, ... }:
let
  audioCfg = config.amethelune.hardware.audio;
  btCfg = config.amethelune.hardware.bluetooth;
in
{
  # PipeWire + WirePlumber with high-fidelity Bluetooth LDAC tuning
  security.rtkit.enable = lib.mkIf audioCfg.enable true;

  services.pipewire = lib.mkIf audioCfg.enable {
    enable = true;
    alsa.enable = true;
    alsa.support32Bit = true;
    pulse.enable = true;
    jack.enable = true;

    wireplumber = {
      enable = true;
      extraConfig."10-bluez" = {
        "monitor.bluez.properties" = {
          "bluez5.enable-sbc-xq" = true;
          "bluez5.enable-msbc" = true;
          "bluez5.enable-hw-volume" = true;

          # Keep high-fidelity A2DP/BAP playback (prevents dropping into mono headset call mode)
          "bluez5.roles" = [
            "a2dp_sink"
            "a2dp_source"
            "bap_sink"
            "bap_source"
          ];

          # Prioritize LDAC and high-bitrate codecs
          "bluez5.codecs" = [
            "ldac"
            "aac"
            "aptx_hd"
            "aptx"
            "sbc_xq"
            "sbc"
          ];
        };

        # Adaptive LDAC quality (660kbps/auto); switch to "hq" for forced 990kbps
        "monitor.bluez.rules" = [
          {
            matches = [
              { "device.name" = "~bluez_card.*"; }
            ];
            actions.update-props = {
              "bluez5.a2dp.ldac.quality" = "auto";
            };
          }
        ];
      };
    };
  };

  # Bluetooth daemon & Blueman applet
  hardware.bluetooth = lib.mkIf btCfg.enable {
    enable = true;
    powerOnBoot = true;
    settings.General = {
      Experimental = true; # Enables battery reporting for headphones/peripherals
      FastConnectable = true;
    };
  };

  services.blueman.enable = lib.mkIf btCfg.enable true;
}
