{ inputs, ... }:
{
  # Bootable minimal installer ISO with disko, sops, git, and flakes enabled.
  # Build with: `just iso`
  flake.nixosConfigurations.iso = inputs.nixpkgs.lib.nixosSystem {
    system = "x86_64-linux";
    modules = [
      "${inputs.nixpkgs}/nixos/modules/installer/cd-dvd/installation-cd-minimal.nix"
      (
        { pkgs, lib, ... }:
        {
          nix.settings.experimental-features = [
            "nix-command"
            "flakes"
          ];
          networking.networkmanager.enable = true;
          networking.wireless.enable = lib.mkForce false;

          services.openssh = {
            enable = true;
            settings.PermitRootLogin = "prohibit-password";
          };

          users.users.root.openssh.authorizedKeys.keys = import ../lib/keys.nix;

          environment.systemPackages = with pkgs; [
            git
            neovim
            just
            sops
            age
            btrfs-progs
            cryptsetup
            inputs.disko.packages.${pkgs.system}.disko
          ];
        }
      )
    ];
  };
}
