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
      package = pkgs.steam.override {
        extraPkgs =
          p:
          let
            # ncurses symlinks libtinfo.so.6 -> libncursesw.so.6 (SONAME libncursesw.so.6),
            # so ldconfig skips indexing libtinfo.so.6 in steam-run's FHS ld.so.cache.
            libtinfo = lib.hiPrio (
              p.runCommand "libtinfo-soname"
                {
                  nativeBuildInputs = [ p.patchelf ];
                }
                ''
                  mkdir -p $out/lib
                  cp -L ${p.ncurses}/lib/libncursesw.so.6 $out/lib/libtinfo.so.6
                  chmod +w $out/lib/libtinfo.so.6
                  patchelf --set-soname libtinfo.so.6 $out/lib/libtinfo.so.6
                ''
            );
          in
          with p;
          [
            libGLU
            ncurses
            libtinfo
          ];
      };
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
