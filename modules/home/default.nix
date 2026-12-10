{
  osConfig,
  lib,
  ...
}:
let
  user = osConfig.amethelune.user.name;
  avatar = osConfig.amethelune.user.avatar;
in
{
  imports = [
    ./core/file-structure.nix
    ./cli
    ./gui
    ./gaming/lutris.nix
    ./browsers/brave.nix
    ./browsers/chrome.nix
    ./browsers/vivaldi.nix
    ./code/android.nix
    ./code/antigravity.nix
    ./code/vscode.nix
    ./code/vscodium.nix
    ./packages.nix
  ];

  home = {
    username = user;
    homeDirectory = lib.mkForce "/home/${user}";
    stateVersion = osConfig.amethelune.host.stateVersion;

    file = lib.mkIf (avatar != null) {
      ".face".source = avatar;
      ".face.icon".source = avatar;
    };

    sessionVariables = {
      EDITOR = "nvim";
      NIXOS_OZONE_WL = "1";
    };
  };

  programs.home-manager.enable = true;
}
