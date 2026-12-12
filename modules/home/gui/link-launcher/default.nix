{
  config,
  osConfig,
  lib,
  pkgs,
  ...
}:
let
  inherit (lib)
    mkDefault
    mkEnableOption
    mkOption
    types
    ;

  gui = osConfig.amethelune.features.gui;
  cfg = config.amethelune.gui.linkLauncher;

  ametheluneLinksBin = pkgs.buildGoModule {
    pname = "amethelune-links";
    version = "0.1.0";

    src = lib.fileset.toSource {
      root = ./.;
      fileset = lib.fileset.unions [
        ./go.mod
        ./main.go
      ];
    };

    vendorHash = null;
    env.CGO_ENABLED = 0;

    ldflags = [
      "-s"
      "-w"
    ];

    meta = {
      description = "Fast workspace-aware bookmark and link launcher for Wayland compositors";
      mainProgram = "amethelune-links";
    };
  };

  fuzzelConfig = pkgs.writeText "amethelune-links-fuzzel.ini" ''
    [main]
    font=sans-serif:size=11
    dpi-aware=auto
    use-bold=yes
    icons-enabled=yes
    icon-theme=Tela-black
    match-mode=fzf
    sort-result=no
    lines=14
    width=62
    horizontal-pad=18
    vertical-pad=12
    inner-pad=6
    layer=overlay

    [colors]
    background=181822ee
    text=e8e6f0ff
    prompt=c4a5d9ff
    placeholder=7a768cff
    input=f5f3faff
    match=c4a5d9ff
    selection=2e293eff
    selection-text=ffffffff
    selection-match=e2c6f7ff
    border=c4a5d988

    [border]
    width=2
    radius=14
  '';

  ametheluneLinksWrapped = pkgs.writeShellScriptBin "amethelune-links" ''
    exec ${lib.getExe ametheluneLinksBin} \
      --fuzzel ${lib.getExe pkgs.fuzzel} \
      --fuzzel-config ${fuzzelConfig} \
      --sqlite3 ${lib.getExe pkgs.sqlite} \
      --home-url ${lib.escapeShellArg cfg.homeUrl} \
      --search-url ${lib.escapeShellArg cfg.searchUrl} \
      "$@"
  '';
in
{
  options.amethelune.gui.linkLauncher = {
    enable = (mkEnableOption "Fast workspace-aware browser link & bookmark launcher") // {
      default = true;
    };

    keybind = mkOption {
      type = types.str;
      default = "Mod+W";
      description = "Meta keybinding combo used to open the link launcher.";
    };

    homeUrl = mkOption {
      type = types.str;
      default = "https://duckduckgo.com";
      description = "Home URL entry offered when no browser session is open on the current workspace.";
    };

    searchUrl = mkOption {
      type = types.str;
      default = "https://duckduckgo.com/?q=%s";
      description = "Search URL template (`%s` is replaced with the query) for non-URL text input.";
    };
  };

  config = lib.mkIf (gui.enable && cfg.enable) {
    home.packages = [ ametheluneLinksWrapped ];

    amethelune.gui.keybindings.${cfg.keybind} = mkDefault {
      description = "Open workspace-aware web link launcher";
      spawn = [ (lib.getExe ametheluneLinksWrapped) ];
    };
  };
}
