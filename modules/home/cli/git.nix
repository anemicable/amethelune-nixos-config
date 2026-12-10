{ osConfig, lib, ... }:
let
  useSops = osConfig.amethelune.features.security.sops.enable;
  inherit (osConfig.amethelune.user) workDirs;
  normalizeDir = dir: if lib.hasSuffix "/" dir then dir else "${dir}/";
in
{
  programs.git = {
    enable = true;
    settings = lib.mkMerge [
      {
        init.defaultBranch = "main";
        pull.rebase = true;
      }
      (lib.mkIf useSops {
        include.path = osConfig.sops.templates."git-identity-personal".path;
        includeIf = lib.listToAttrs (
          map (dir: {
            name = "gitdir:${normalizeDir dir}";
            value.path = osConfig.sops.templates."git-identity-professional".path;
          }) workDirs
        );
      })
    ];
  };
}
