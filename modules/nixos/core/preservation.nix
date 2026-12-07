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

    systemd.suppressedSystemUnits = [ "systemd-machine-id-commit.service" ];
  };
}
