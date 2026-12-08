{
  config,
  lib,
  pkgs,
  ...
}:
let
  aiLib = import ./lib.nix { inherit lib; };
  cfg = config.amethelune.features.ai;
  specs = config.amethelune.host.specs;
  host = config.amethelune.host.name;

  resolved = aiLib.resolveModes { inherit cfg specs; };
  localTextEnabled = resolved.text != "off";
  enabled = cfg.client.enable;
  remote = cfg.client.remoteHost;
in
{
  config = lib.mkIf enabled {
    assertions = [
      {
        assertion = remote != null && remote != "";
        message = "amethelune.features.ai.client.enable is true on '${host}', but client.remoteHost is not set.";
      }
    ];

    # Point CLI & editor tooling at the remote provider over Tailscale when not running local Ollama.
    environment.variables = lib.mkIf (!localTextEnabled) {
      OLLAMA_HOST = "http://${remote}:${toString cfg.text.port}";
    };

    # Install lightweight Ollama CLI (no daemon) so `ollama list` / `ollama run` work against remoteHost.
    environment.systemPackages = lib.optionals (!localTextEnabled) [
      pkgs.ollama-cpu
    ];
  };
}
