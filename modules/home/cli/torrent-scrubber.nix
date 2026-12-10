{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.amethelune.torrentScrubber;

  extArgs = lib.concatStringsSep " " (map lib.escapeShellArg cfg.extensions);

  scrubber = pkgs.writeShellApplication {
    name = "scrub-torrents";
    runtimeInputs = [
      pkgs.coreutils
      pkgs.findutils
    ];
    text = ''
      src=${lib.escapeShellArg cfg.sourceDir}
      dst=${lib.escapeShellArg cfg.targetDir}
      dry_run=false
      verbose=false

      for arg in "$@"; do
        case "$arg" in
          -n|--dry-run) dry_run=true ;;
          -v|--verbose) verbose=true ;;
          -h|--help)
            printf 'Usage: scrub-torrents [-n|--dry-run] [-v|--verbose]\n'
            printf 'Move torrent metadata files from %s to %s.\n' "$src" "$dst"
            exit 0
            ;;
          *)
            printf 'Unknown option: %s\n' "$arg" >&2
            exit 2
            ;;
        esac
      done

      if [ ! -d "$src" ]; then
        exit 0
      fi

      if [ "$dry_run" = false ]; then
        mkdir -p "$dst"
      fi

      # Build case-insensitive find predicates for configured extensions
      exts=(${extArgs})
      find_args=()
      for ext in "''${exts[@]}"; do
        if [ "''${#find_args[@]}" -gt 0 ]; then
          find_args+=(-o)
        fi
        find_args+=(-iname "*.''${ext}")
      done

      if [ "''${#find_args[@]}" -eq 0 ]; then
        exit 0
      fi

      moved=0
      while IFS= read -r -d "" file; do
        base=$(basename -- "$file")
        target="$dst/$base"

        if [ -e "$target" ]; then
          stem="''${base%.*}"
          suffix="''${base##*.}"
          i=1
          while [ -e "$dst/''${stem}-''${i}.''${suffix}" ]; do
            i=$((i + 1))
          done
          target="$dst/''${stem}-''${i}.''${suffix}"
        fi

        if [ "$dry_run" = true ]; then
          printf '[dry-run] %s -> %s\n' "$file" "$target"
        else
          mv -- "$file" "$target"
          if [ "$verbose" = true ]; then
            printf 'Moved: %s -> %s\n' "$file" "$target"
          else
            printf 'Moved %s -> %s\n' "$base" "$target"
          fi
        fi
        moved=$((moved + 1))
      done < <(find "$src" -maxdepth 1 -type f \( "''${find_args[@]}" \) -print0)

      if [ "$verbose" = true ] && [ "$moved" -eq 0 ]; then
        printf 'No matching files in %s\n' "$src"
      fi
    '';
  };
in
{
  options.amethelune.torrentScrubber = {
    enable = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = "Automatically scrub .torrent files out of Downloads into a dedicated directory.";
    };

    sourceDir = lib.mkOption {
      type = lib.types.str;
      default = config.xdg.userDirs.download;
      defaultText = lib.literalExpression "config.xdg.userDirs.download";
      description = "Directory to watch and scrub for torrent files.";
    };

    targetDir = lib.mkOption {
      type = lib.types.str;
      default = "${config.xdg.userDirs.download}/Torrent-Files";
      defaultText = lib.literalExpression ''"''${config.xdg.userDirs.download}/Torrent-Files"'';
      description = "Destination directory for scrubbed torrent files (kept distinct from Torrents/ payloads).";
    };

    extensions = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      default = [ "torrent" ];
      description = "File extensions (without leading dot) to move out of sourceDir.";
    };
  };

  config = lib.mkIf cfg.enable {
    home.packages = [ scrubber ];

    systemd.user.services.torrent-scrubber = {
      Unit = {
        Description = "Scrub .torrent files from ${cfg.sourceDir} to ${cfg.targetDir}";
      };

      Service = {
        Type = "oneshot";
        ExecStart = lib.getExe scrubber;
      };
    };

    systemd.user.paths.torrent-scrubber = {
      Unit = {
        Description = "Watch ${cfg.sourceDir} for .torrent files";
      };

      Path = {
        PathExistsGlob = map (ext: "${cfg.sourceDir}/*.${ext}") cfg.extensions;
        Unit = "torrent-scrubber.service";
      };

      Install = {
        WantedBy = [ "default.target" ];
      };
    };
  };
}
