{ ... }:
{
  perSystem =
    { pkgs, config, ... }:
    {
      devShells.default = pkgs.mkShell {
        name = "amethelune-dev";
        inputsFrom = [ config.treefmt.build.devShell ];

        packages = with pkgs; [
          just
          nh
          nvd
          nix-output-monitor
          nixd
          sops
          age
          ssh-to-age
          git
        ];

        shellHook = ''
          echo "Amethelune NixOS DevShell ready. Run 'just' to see commands."
        '';
      };
    };
}
