{ config, inputs, ... }:
{
  nixpkgs.config.allowUnfree = true;

  # Modern Nix CLI & store configuration
  nix = {
    # Pin `nixpkgs` flake registry to this flake's exact nixpkgs input (instant `nix shell nixpkgs#...`)
    registry.nixpkgs.flake = inputs.nixpkgs;
    channel.enable = false;

    settings = {
      experimental-features = [
        "nix-command"
        "flakes"
      ];
      use-xdg-base-directories = true;
      warn-dirty = false;
      builders-use-substitutes = true;
      keep-outputs = true;
      keep-derivations = true;

      # Allow primary user to use substituters and remote builders
      trusted-users = [
        "root"
        config.amethelune.user.name
      ];

      substituters = [
        "https://cache.nixos.org"
        "https://niri.cachix.org"
      ];

      trusted-public-keys = [
        "cache.nixos.org-1:6NCHdD59X431o0gWypbMrAURkbJ16ZPMQFGspcDShjY="
        "niri.cachix.org-1:Wv0OmO7PsuocRKzfDoJ3mulSl7Z6oezYhGhR+3W2964="
      ];
    };

    # Scheduled store deduplication (faster builds than `auto-optimise-store = true`)
    optimise = {
      automatic = true;
      dates = [ "weekly" ];
    };
  };

  # Use `nh` for clean rebuild diffs & safe garbage collection
  programs.nh = {
    enable = true;
    flake = config.amethelune.user.flakeDir;
    clean = {
      enable = true;
      extraArgs = "--keep-since 7d --keep 5";
    };
  };
}
