{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.amethelune.features.gaming;
in
{
  options.amethelune.features.gaming = {
    enable = lib.mkEnableOption "Gaming stack (Steam, Proton-GE, Gamescope, GameMode, Steam hardware)";

    lutris.enable = lib.mkOption {
      type = lib.types.bool;
      default = cfg.enable;
      description = "Enable Lutris + Wine Staging via Home Manager.";
    };
  };

  config = lib.mkIf cfg.enable {
    programs.steam = {
      enable = true;
      gamescopeSession.enable = true;
      remotePlay.openFirewall = true;
      localNetworkGameTransfers.openFirewall = true;
      extraCompatPackages = [ pkgs.proton-ge-bin ];
    };

    programs.gamescope.enable = true;
    programs.gamemode = {
      enable = true;
      settings.general.renice = 10;
    };

    hardware.steam-hardware.enable = true;

    environment.systemPackages = [ pkgs.mangohud ];
  };
}
