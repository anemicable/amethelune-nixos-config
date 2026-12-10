_: {
  # Centralized, documented overlays.
  # Keep each override scoped with a clear reason and removal condition.
  nixpkgs.overlays = [
    # Custom local packages not yet in nixpkgs (remove once upstreamed)
    (final: _prev: {
      herdr-core = final.callPackage ../pkgs/herdr-core.nix { };
      herdr-app = final.callPackage ../pkgs/herdr-app.nix { };
    })

    # Workaround for nixpkgs rev c5553051 where discord 1.0.171 dropped the legacy
    # Linux module updater and crashes with "Cannot find module 'discord_desktop_core'".
    # Backports upstream nixpkgs fix (remove after bumping nixpkgs).
    (final: prev: {
      discord = prev.discord.override {
        unwrappedDiscord = prev.discord.unwrappedDiscord.overrideAttrs (old: {
          postInstall = (old.postInstall or "") + ''
            for app in $out/opt/*/; do
              ${final.jq}/bin/jq --arg root "''${app}modules" \
                '. + { disableUpdater: true, localModulesRoot: $root }' \
                "$app/resources/build_info.json" > build_info.json
              install -m444 build_info.json "$app/resources/build_info.json"
            done
          '';
        });
      };
    })
  ];
}
