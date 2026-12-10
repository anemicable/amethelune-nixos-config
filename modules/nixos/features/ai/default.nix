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
  effectiveVram = aiLib.effectiveVramGB specs;
  anyLocalEnabled = lib.any (m: m != "off") (lib.attrValues resolved);

  tailscalePorts =
    lib.optional (resolved.text != "off") cfg.text.port
    ++ lib.optional (resolved.chat != "off") cfg.chat.port
    ++ lib.optional (resolved.roleplay != "off") cfg.roleplay.port
    ++ lib.optional (resolved.voice != "off") cfg.voice.port
    ++ lib.optional (resolved.image != "off" || resolved.video != "off") cfg.image.port;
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
        lib.optional (resolved.image != "off" && effectiveVram < 8) ''
          amethelune.features.ai.image is enabled on '${host}', which only reports ${toString effectiveVram} GiB effective VRAM. Image generation may OOM or fall back to CPU.
        ''
        ++ lib.optional (resolved.video != "off" && effectiveVram < 24) ''
          amethelune.features.ai.video is enabled on '${host}', which only reports ${toString effectiveVram} GiB effective VRAM. Video generation typically requires >= 24 GiB VRAM.
        '';

      networking.firewall.interfaces.tailscale0.allowedTCPPorts =
        lib.mkIf cfg.tailscale.expose tailscalePorts;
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
