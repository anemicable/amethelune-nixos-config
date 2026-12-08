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

  resolved = aiLib.resolveModes { inherit cfg specs; };
  anyLocalEnabled = lib.any (m: m != "off") (lib.attrValues resolved);
in
{
  imports = [
    ./options.nix
    ./text.nix
    ./chat.nix
    ./roleplay.nix
    ./voice.nix
    ./media.nix
    ./https.nix
    ./client.nix
    ./cli.nix
  ];

  config = lib.mkMerge [
    (lib.mkIf anyLocalEnabled {
      assertions = [
        {
          assertion = specs.ramGB >= 8;
          message = "Local AI services are enabled on '${host}', which only has ${toString specs.ramGB} GiB RAM (minimum 8 GiB required).";
        }
        {
          assertion = !cfg.tailscale.expose || config.amethelune.features.tailscale.enable;
          message = "amethelune.features.ai.tailscale.expose requires amethelune.features.tailscale.enable = true on '${host}'.";
        }
        {
          assertion = !cfg.tailscale.https || cfg.tailscale.expose;
          message = "amethelune.features.ai.tailscale.https requires amethelune.features.ai.tailscale.expose = true on '${host}'.";
        }
      ];

      warnings =
        lib.optional (resolved.image != "off" && specs.vramGB < 8) ''
          amethelune.features.ai.image is enabled on '${host}', which only reports ${toString specs.vramGB} GiB VRAM. Image generation may OOM or fall back to CPU.
        ''
        ++ lib.optional (resolved.video != "off" && specs.vramGB < 24) ''
          amethelune.features.ai.video is enabled on '${host}', which only reports ${toString specs.vramGB} GiB VRAM. Video generation typically requires >= 24 GiB VRAM.
        '';
    })

    # Keep dedicated home AI provider awake while powered on.
    (lib.mkIf cfg.server.inhibitSleep {
      systemd.targets = {
        sleep.enable = false;
        suspend.enable = false;
        hibernate.enable = false;
        hybrid-sleep.enable = false;
      };
    })
  ];
}
