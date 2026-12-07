{ self, inputs, ... }:
let
  mkHost = import ../lib/mkHost.nix { inherit self inputs; };
in
{
  flake.nixosConfigurations = {
    moonbox = mkHost {
      hostname = "moonbox";
      system = "x86_64-linux";
    };

    bluebird = mkHost {
      hostname = "bluebird";
      system = "x86_64-linux";
    };
  };
}
