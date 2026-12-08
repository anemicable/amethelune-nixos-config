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

  enabled = resolved.chat != "off";
  withSearch = resolved.chat == "heavy";
  bindHost = if (cfg.tailscale.expose && !cfg.tailscale.https) then "0.0.0.0" else "127.0.0.1";
  dataDir = "${cfg.storageDir}/open-webui";
in
{
  config = lib.mkIf enabled {
    assertions = [
      {
        assertion = containersBackend != "off";
        message = "amethelune.features.ai.chat requires amethelune.features.containers.backend (docker or podman) on '${host}'.";
      }
    ];

    virtualisation.oci-containers = {
      backend = lib.mkDefault containersBackend;

      containers.open-webui = {
        image = "ghcr.io/open-webui/open-webui:main";
        autoStart = cfg.chat.autoStart;

        # Use host networking so NixOS firewall rules apply cleanly (preventing Docker's
        # iptables DNAT from bypassing the firewall on non-tailscale0 interfaces) and so
        # localhost connections to Ollama, SearXNG, Voice, and ComfyUI work without bridge hops.
        extraOptions = [ "--network=host" ];

        volumes = [
          "${dataDir}:/app/backend/data"
        ];

        environment = {
          HOST = bindHost;
          PORT = toString cfg.chat.port;
          WEBUI_AUTH = "true";
          ANONYMIZED_TELEMETRY = "false";
          DO_NOT_TRACK = "true";
          SCARF_NO_ANALYTICS = "true";
        }
        // lib.optionalAttrs (resolved.text != "off") {
          OLLAMA_BASE_URL = "http://127.0.0.1:${toString cfg.text.port}";
        }
        // lib.optionalAttrs withSearch {
          ENABLE_RAG_WEB_SEARCH = "true";
          RAG_WEB_SEARCH_ENGINE = "searxng";
          SEARXNG_QUERY_URL = "http://127.0.0.1:${toString cfg.chat.searxPort}/search?q=<query>";
        }
        // lib.optionalAttrs (resolved.voice != "off") {
          AUDIO_STT_ENGINE = "openai";
          AUDIO_STT_OPENAI_API_BASE_URL = "http://127.0.0.1:${toString cfg.voice.port}/v1";
          AUDIO_STT_OPENAI_API_KEY = "local";
          AUDIO_TTS_ENGINE = "openai";
          AUDIO_TTS_OPENAI_API_BASE_URL = "http://127.0.0.1:${toString cfg.voice.port}/v1";
          AUDIO_TTS_OPENAI_API_KEY = "local";
        }
        // lib.optionalAttrs (resolved.image != "off") {
          ENABLE_IMAGE_GENERATION = "true";
          IMAGE_GENERATION_ENGINE = "comfyui";
          COMFYUI_BASE_URL = "http://127.0.0.1:${toString cfg.image.port}";
        };
      };
    };

    # Localhost-only SearXNG instance for private web search inside Open WebUI (chat.mode = "heavy").
    services.searx = lib.mkIf withSearch {
      enable = true;
      settings = {
        server = {
          bind_address = "127.0.0.1";
          port = cfg.chat.searxPort;
          # Localhost-only internal search backend for Open WebUI (never exposed off loopback).
          secret_key = "amethelune-local-searxng-${host}";
        };
        search = {
          formats = [
            "html"
            "json"
          ];
        };
      };
    };

    systemd.services.searx = lib.mkIf (withSearch && !cfg.chat.autoStart) {
      wantedBy = lib.mkForce [ ];
    };

    systemd.tmpfiles.rules = [
      "d ${cfg.storageDir} 0755 root root -"
      "d ${dataDir} 0755 root root -"
    ];
  };
}
