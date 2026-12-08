_: {
  perSystem =
    { pkgs, ... }:
    {
      treefmt = {
        projectRootFile = "flake.nix";
        programs = {
          # Run linters/rewriters first, then nixfmt last so output always converges in 1 pass
          statix = {
            enable = true;
            priority = 1;
          };
          deadnix = {
            enable = true;
            priority = 2;
          };
          nixfmt = {
            enable = true;
            priority = 3;
          };
        };
      };

      # `nix flake check` automatically verifies formatting & lints via treefmt-nix.
      checks.statix =
        pkgs.runCommand "statix-check"
          {
            nativeBuildInputs = [ pkgs.statix ];
          }
          ''
            statix check --config ${../statix.toml} ${../.}
            touch $out
          '';
    };
}
