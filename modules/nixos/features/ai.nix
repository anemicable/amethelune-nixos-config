{ config, lib, ... }:
let
  inherit (lib) mkOption types;
  cfg = config.amethelune.features.ai;
in
{
  options.amethelune.features.ai = {
    level = mkOption {
      type = types.enum [
        "off"
        "local-llm"
        "full"
      ];
      default = "off";
      description = "Local AI workload tier (off | local-llm | full).";
    };

    acceleration = mkOption {
      type = types.enum [
        "rocm"
        "cuda"
        "vulkan"
        "cpu"
      ];
      default = "rocm";
      description = "GPU compute backend for local AI services.";
    };
  };

  config = lib.mkIf (cfg.level != "off") {
    services.ollama = {
      enable = true;
      acceleration = if cfg.acceleration == "cpu" then false else cfg.acceleration;
      # Bind to localhost by default; expose over Tailscale if needed
      host = "127.0.0.1";
    };
  };
}
