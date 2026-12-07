{ ... }:
{
  # Centralized, documented overlays.
  # Keep each override scoped with a clear reason and removal condition.
  nixpkgs.overlays = [
    # Example:
    # (final: prev: {
    #   some-pkg = prev.some-pkg.overrideAttrs (old: { ... });
    # })
  ];
}
