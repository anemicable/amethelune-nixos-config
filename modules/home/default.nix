{
  osConfig,
  lib,
  pkgs,
  ...
}:
let
  user = osConfig.amethelune.user.name;
  avatar = osConfig.amethelune.user.avatar;
in
{
  imports = [ ./gui ];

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

    packages = with pkgs; [
      ripgrep
      fd
      bat
      eza
      btop
      jq
    ];
  };

  programs.home-manager.enable = true;

  # Feature-aware HM modules can read `osConfig.amethelune.*` directly
  # (e.g., `lib.mkIf (osConfig.amethelune.features.gui.compositor == "niri") { ... }`)
}
