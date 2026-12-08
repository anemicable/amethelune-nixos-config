{
  config,
  lib,
  pkgs,
  ...
}:
let
  inherit (lib) mkOption types;
  cfg = config.amethelune.features.ai;
  specs = config.amethelune.host.specs;
  host = config.amethelune.host.name;

  autoAccel =
    if specs.gpu == "amd" then
      "rocm"
    else if specs.gpu == "nvidia" then
      "cuda"
    else if specs.gpu == "intel" then
      "vulkan"
    else
      "cpu";

  effectiveAccel = if cfg.acceleration == "auto" then autoAccel else cfg.acceleration;

  ollamaPkg =
    if effectiveAccel == "rocm" then
      pkgs.ollama-rocm
    else if effectiveAccel == "cuda" then
      pkgs.ollama-cuda
    else if effectiveAccel == "vulkan" then
      pkgs.ollama-vulkan
    else
      pkgs.ollama-cpu;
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
        "auto"
        "rocm"
        "cuda"
        "vulkan"
        "cpu"
      ];
      default = "auto";
      description = "GPU compute backend for local AI services ('auto' derives from host.specs.gpu).";
    };
  };

  config = lib.mkIf (cfg.level != "off") {
    assertions = [
      {
        assertion = specs.ramGB >= 8;
        message = "amethelune.features.ai is enabled on '${host}', which only has ${toString specs.ramGB} GiB RAM (minimum 8 GiB required).";
      }
    ];

    warnings = lib.optional (cfg.level == "full" && specs.vramGB < 6) ''
      amethelune.features.ai.level = "full" on '${host}', which only reports ${toString specs.vramGB} GiB VRAM. Heavy models/ComfyUI may OOM or fall back to CPU.
    '';

    services.ollama = {
      enable = true;
      package = ollamaPkg;
      # Bind to localhost by default; expose over Tailscale if needed
      host = "127.0.0.1";
    };
  };
}
