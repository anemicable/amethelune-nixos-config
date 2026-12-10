{
  config,
  inputs,
  lib,
  ...
}:
let
  rb = config.amethelune.nix.remoteBuilder;
in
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
      ];

      trusted-public-keys = [
        "cache.nixos.org-1:6NCHdD59X431o0gWypbMrAURkbJ16ZPMQFGspcDShjY="
      ];
    };

    distributedBuilds = rb.enable;
    buildMachines = lib.optionals rb.enable [
      {
        inherit (rb)
          hostName
          sshUser
          sshKey
          maxJobs
          ;
        system = "x86_64-linux";
        protocol = "ssh-ng";
        speedFactor = 4;
        supportedFeatures = [
          "nixos-test"
          "benchmark"
          "big-parallel"
          "kvm"
        ];
      }
    ];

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
