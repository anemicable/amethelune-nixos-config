{ config, lib, ... }:
let
  cfg = config.amethelune.features.postgresql;
  user = config.amethelune.user.name;
in
{
  options.amethelune.features.postgresql.enable =
    lib.mkEnableOption "PostgreSQL database server and psql CLI";

  config = lib.mkIf cfg.enable {
    services.postgresql = {
      enable = true;
      enableTCPIP = true;

      ensureDatabases = [ user ];
      ensureUsers = [
        {
          name = user;
          ensureDBOwnership = true;
          ensureClauses.superuser = true;
        }
      ];
    };
  };
}
