{ config, lib, ... }:
let
  cfg = config.amethelune.features.gaming;
in
{
  options.amethelune.features.gaming.enable = lib.mkEnableOption "Gaming stack (Steam, GameMode, MangoHud)";

  config = lib.mkIf cfg.enable {
    programs.steam = {
      enable = true;
      gamescopeSession.enable = true;
      remotePlay.openFirewall = true;
    };

    programs.gamemode.enable = true;
  };
}
