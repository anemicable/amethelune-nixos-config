{
  config,
  lib,
  pkgs,
  ...
}:
let
  user = config.amethelune.user.name;
  avatar = config.amethelune.user.avatar;
  useSops = config.amethelune.features.security.sops.enable;
in
{
  users = {
    mutableUsers = false;
    defaultUserShell = pkgs.zsh;

    users = {
      root.hashedPassword = "!";

      ${user} = {
        isNormalUser = true;
        extraGroups = [
          "wheel"
          "networkmanager"
          "media"
          "input"
          "video"
          "audio"
          "greeter"
        ];

        # Use SOPS secret when enabled; fall back to a dev password for VM/bootstrap testing.
        hashedPasswordFile = lib.mkIf useSops config.sops.secrets."${user}_password".path;
        initialPassword = lib.mkIf (!useSops) "changeme";
        openssh.authorizedKeys.keys = config.amethelune.user.authorizedKeys;
      };
    };
  };

  security.sudo = {
    enable = true;
    wheelNeedsPassword = true;
    execWheelOnly = true;
  };

  # AccountsService user icon (for display managers / desktop shells)
  systemd.tmpfiles.settings.accountsservice = lib.mkIf (avatar != null) {
    "/var/lib/AccountsService/users/${user}".f = {
      mode = "0644";
      user = "root";
      group = "root";
      argument = ''
        [User]
        Icon=/var/lib/AccountsService/icons/${user}
        SystemAccount=false
      '';
    };

    "/var/lib/AccountsService/icons/${user}".L.argument = toString avatar;
  };
}
