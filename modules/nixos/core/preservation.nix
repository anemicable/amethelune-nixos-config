{ config, lib, ... }:
let
  user = config.amethelune.user.name;
in
{
  config = lib.mkIf config.amethelune.preservation.enable {
    preservation = {
      enable = true;

      preserveAt."/persist" = {
        directories = [
          "/etc/nixos"
          "/etc/ssh"
          "/etc/NetworkManager/system-connections"
          {
            directory = "/var/lib";
            inInitrd = true;
          }
          {
            directory = "/var/log";
            inInitrd = true;
          }
        ];

        files = [
          {
            file = "/etc/machine-id";
            inInitrd = true;
          }
        ];
      };
    };

    # Bind-mount the user's home directory from /persist
    fileSystems."/home/${user}" = {
      device = "/persist/home/${user}";
      fsType = "none";
      options = [
        "bind"
        "X-fstrim.notrim"
      ];
      neededForBoot = false;
    };

    # Cap persistent journal size so /persist/var/log/journal stays bounded
    services.journald.settings.Journal.SystemMaxUse = lib.mkDefault "500M";

    systemd.suppressedSystemUnits = [ "systemd-machine-id-commit.service" ];
  };
}
