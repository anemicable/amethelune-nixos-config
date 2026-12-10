{ config, lib, ... }:
let
  cfg = config.amethelune.features.security.sops;
  user = config.amethelune.user.name;
  keyFile =
    if cfg.ageKeyFile != null then
      cfg.ageKeyFile
    else
      "/persist/home/${user}/.config/sops/age/keys.txt";
in
{
  config = lib.mkIf cfg.enable {
    assertions = [
      {
        assertion = cfg.sopsFile != null;
        message = "amethelune.features.security.sops.enable is true, but sopsFile is null. Set amethelune.features.security.sops.sopsFile to your secrets.yaml path.";
      }
    ];

    sops = {
      defaultSopsFile = cfg.sopsFile;
      defaultSopsFormat = "yaml";

      age = {
        inherit keyFile;
        generateKey = false;
      };

      secrets = {
        "${user}_password".neededForUsers = true;
        "personal-email".owner = user;
        "professional-email".owner = user;
        "personal-github-name".owner = user;
        "professional-github-name".owner = user;
      };

      templates = {
        "git-identity-personal" = {
          owner = user;
          mode = "0400";
          content = ''
            [user]
              name = ${config.sops.placeholder."personal-github-name"}
              email = ${config.sops.placeholder."personal-email"}
          '';
        };

        "git-identity-professional" = {
          owner = user;
          mode = "0400";
          content = ''
            [user]
              name = ${config.sops.placeholder."professional-github-name"}
              email = ${config.sops.placeholder."professional-email"}
          '';
        };
      };
    };
  };
}
