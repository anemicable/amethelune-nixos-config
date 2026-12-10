{
  config,
  osConfig,
  lib,
  pkgs,
  ...
}:
let
  hasGui = osConfig.amethelune.features.gui.enable;
  flakeDir = osConfig.amethelune.user.flakeDir;
  datamancyDir = "${flakeDir}/config/vscode/datamancy";
  defaultProfileId = builtins.substring 0 8 (builtins.hashString "sha256" "datamancy");
  jq = lib.getExe pkgs.jq;

  datamancySync = pkgs.writeShellApplication {
    name = "datamancy-sync";
    runtimeInputs = [
      pkgs.coreutils
      pkgs.gnugrep
      pkgs.jq
      pkgs.vscode.fhs
    ];
    text = ''
      ext_file=${lib.escapeShellArg "${datamancyDir}/extensions.json"}
      if [ ! -f "$ext_file" ]; then
        echo "Extension manifest not found: $ext_file" >&2
        exit 1
      fi

      installed="$(code --profile datamancy --list-extensions 2>/dev/null | tr '[:upper:]' '[:lower:]' || true)"
      mapfile -t wanted < <(jq -r '.recommendations[]?' "$ext_file")

      for ext in "''${wanted[@]}"; do
        if [ -z "$ext" ]; then
          continue
        fi
        lower="''${ext,,}"
        if printf '%s\n' "$installed" | grep -Fqx "$lower"; then
          echo "Already installed: $ext"
        else
          echo "Installing into datamancy profile: $ext"
          code --profile datamancy --install-extension "$ext"
        fi
      done
    '';
  };
in
{
  config = lib.mkIf hasGui {
    programs.vscode = {
      enable = true;
      package = pkgs.vscode.fhs;
      mutableExtensionsDir = true;
    };

    xdg.desktopEntries.datamancy-code = {
      name = "Datamancy (VS Code)";
      genericName = "Career Code Editor";
      exec = "${pkgs.vscode.fhs}/bin/code --profile datamancy --class=datamancy-code %F";
      icon = "${flakeDir}/assets/icons/datamancy-vscode.png";
      terminal = false;
      type = "Application";
      categories = [
        "Development"
        "IDE"
      ];
      mimeType = [
        "text/plain"
        "inode/directory"
      ];
      settings = {
        StartupWMClass = "datamancy-code";
      };
    };

    home = {
      packages = [ datamancySync ];

      sessionPath = [
        "${config.home.homeDirectory}/.gemini/bin"
      ];

      # Resolve (or initialize) the `datamancy` profile folder dynamically from
      # VS Code's storage.json instead of hardcoding a machine-specific hash.
      activation.vscodeDatamancyProfile = lib.hm.dag.entryAfter [ "linkGeneration" ] ''
        if [ -z "''${DRY_RUN:-}" ]; then
          user_dir="${config.xdg.configHome}/Code/User"
          storage_dir="$user_dir/globalStorage"
          storage_file="$storage_dir/storage.json"
          mkdir -p "$storage_dir"

          profile_id=""
          if [ -s "$storage_file" ]; then
            profile_id="$(${jq} -r '(.userDataProfiles // [])[] | select(.name == "datamancy") | .location // empty' "$storage_file" 2>/dev/null | head -n1 || true)"
          fi

          if [ -z "$profile_id" ]; then
            profile_id="${defaultProfileId}"
            tmp_storage="$(mktemp)"
            if [ -s "$storage_file" ] && ${jq} -e 'type == "object"' "$storage_file" >/dev/null 2>&1; then
              ${jq} --arg name "datamancy" --arg loc "$profile_id" \
                '.userDataProfiles = ((.userDataProfiles // []) + [{ location: $loc, name: $name }])' \
                "$storage_file" > "$tmp_storage"
            else
              ${jq} -n --arg name "datamancy" --arg loc "$profile_id" \
                '{ userDataProfiles: [{ location: $loc, name: $name }] }' > "$tmp_storage"
            fi
            chmod 0644 "$tmp_storage"
            mv "$tmp_storage" "$storage_file"
          fi

          profile_dir="$user_dir/profiles/$profile_id"
          mkdir -p "$profile_dir"
          ln -sfn "${datamancyDir}/settings.json" "$profile_dir/settings.json"

          ext_manifest="${datamancyDir}/extensions.json"
          global_exts="${config.home.homeDirectory}/.vscode/extensions/extensions.json"
          profile_exts="$profile_dir/extensions.json"

          if [ -L "$profile_exts" ] || [ ! -e "$profile_exts" ]; then
            rm -f "$profile_exts"
            if [ -s "$global_exts" ] && [ -s "$ext_manifest" ]; then
              ${jq} --slurpfile rec "$ext_manifest" '
                (($rec[0].recommendations // []) | map(ascii_downcase)) as $want
                | [ .[] | select(((.identifier.id // "") | ascii_downcase) as $id | ($want | index($id)) != null) ]
              ' "$global_exts" > "$profile_exts"
            else
              printf '[]\n' > "$profile_exts"
            fi
            chmod 0644 "$profile_exts"
          fi
        fi
      '';
    };
  };
}
