{ self, inputs }:
{
  hostname,
  system ? "x86_64-linux",
  extraModules ? [ ],
}:
inputs.nixpkgs.lib.nixosSystem {
  inherit system;

  specialArgs = {
    inherit self inputs hostname;
  };

  modules = [
    # External flake modules (wired once, never duplicated per host)
    inputs.home-manager.nixosModules.home-manager
    inputs.disko.nixosModules.disko
    inputs.preservation.nixosModules.default
    inputs.sops-nix.nixosModules.sops
    inputs.lanzaboote.nixosModules.lanzaboote
    inputs.niri.nixosModules.niri
    inputs.nix-flatpak.nixosModules.nix-flatpak

    # Central overlays
    ../overlays

    # Core Amethelune modules & unified options
    ../modules/nixos/core
    ../modules/nixos/features

    # Unified Home Manager wiring (zero boilerplate in host files)
    (
      { config, ... }:
      {
        home-manager = {
          useGlobalPkgs = true;
          useUserPackages = true;
          backupFileExtension = "hm-bak";
          extraSpecialArgs = { inherit self inputs; };
          users.${config.amethelune.user.name} = import ../modules/home;
        };
      }
    )

    # Throwaway QEMU VM overrides (`just vm <host>`): bypass Disko, impermanence,
    # and SOPS so test VMs boot cleanly with the fallback `changeme` password.
    (
      { lib, ... }:
      {
        virtualisation.vmVariant = {
          virtualisation = {
            memorySize = lib.mkDefault 4096;
            cores = lib.mkDefault 4;
          };

          amethelune = {
            storage.enable = lib.mkForce false;
            preservation.enable = lib.mkForce false;
            boot.secureBoot = lib.mkForce false;
            features = {
              security.sops.enable = lib.mkForce false;
              backups.borg.enable = lib.mkForce false;
            };
          };
        };
      }
    )

    # Host-specific entrypoint
    ../hosts/${hostname}
  ]
  ++ extraModules;
}
