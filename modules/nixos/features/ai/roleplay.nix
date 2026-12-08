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

  resolved = aiLib.resolveModes { inherit cfg specs; };

  enabled = resolved.roleplay != "off";
  dataDir = "${cfg.storageDir}/sillytavern";
in
{
  config = lib.mkIf enabled {
    assertions = [
      {
        assertion = containersBackend != "off";
        message = "amethelune.features.ai.roleplay requires amethelune.features.containers.backend (docker or podman) on '${host}'.";
      }
    ];

    virtualisation.oci-containers = {
      backend = lib.mkDefault containersBackend;

      containers.sillytavern = {
        image = "ghcr.io/sillytavern/sillytavern:latest";
        autoStart = cfg.roleplay.autoStart;

        # Host networking keeps Tailscale-only firewall isolation intact and lets SillyTavern
        # connect to Ollama, Voice, and ComfyUI over 127.0.0.1 directly.
        extraOptions = [ "--network=host" ];

        volumes = [
          "${dataDir}/config:/home/node/app/config"
          "${dataDir}/data:/home/node/app/data"
          "${dataDir}/plugins:/home/node/app/plugins"
          "${dataDir}/extensions:/home/node/app/public/scripts/extensions/third-party"
        ];

        environment = {
          SILLYTAVERN_PORT = toString cfg.roleplay.port;
          SILLYTAVERN_LISTEN = if (cfg.tailscale.expose && !cfg.tailscale.https) then "true" else "false";
          # When exposed over Tailscale, rely on NixOS firewall (tailscale0-only) rather than
          # SillyTavern's loopback-only IP whitelist so bluebird/mobile can connect cleanly.
          SILLYTAVERN_WHITELISTMODE = if cfg.tailscale.expose then "false" else "true";
          SILLYTAVERN_SECURITYOVERRIDE = if cfg.tailscale.expose then "true" else "false";
        };
      };
    };

    # SillyTavern runs as UID/GID 1000 (`node`) inside the container.
    systemd.tmpfiles.rules = [
      "d ${cfg.storageDir} 0755 root root -"
      "d ${dataDir} 0755 1000 1000 -"
      "d ${dataDir}/config 0755 1000 1000 -"
      "d ${dataDir}/data 0755 1000 1000 -"
      "d ${dataDir}/plugins 0755 1000 1000 -"
      "d ${dataDir}/extensions 0755 1000 1000 -"
    ];
  };
}
