{ ... }:
{
  perSystem =
    { pkgs, ... }:
    {
      treefmt = {
        projectRootFile = "flake.nix";
        programs = {
          nixfmt.enable = true;
          deadnix.enable = true;
          statix.enable = true;
        };
      };

      # `nix flake check` automatically verifies formatting & lints via treefmt-nix.
      checks.statix =
        pkgs.runCommand "statix-check"
          {
            nativeBuildInputs = [ pkgs.statix ];
          }
          ''
            statix check ${../.}
            touch $out
          '';
    };
}
