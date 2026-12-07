{
  osConfig,
  lib,
  pkgs,
  ...
}:
let
  user = osConfig.amethelune.user.name;
in
{
  home = {
    username = user;
    homeDirectory = lib.mkForce "/home/${user}";
    stateVersion = osConfig.amethelune.host.stateVersion;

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
