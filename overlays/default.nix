_: {
  # Centralized, documented overlays.
  # Keep each override scoped with a clear reason and removal condition.
  nixpkgs.overlays = [
    # Custom local packages not yet in nixpkgs (remove once upstreamed)
    (final: _prev: {
      herdr-core = final.callPackage ../pkgs/herdr-core.nix { };
      herdr-app = final.callPackage ../pkgs/herdr-app.nix { };
    })
  ];
}
