{
  config,
  lib,
  ...
}:
let
  inherit (lib)
    mkEnableOption
    mkOption
    types
    mkIf
    singleton
    ;
  cfg = config.modules.security.restic;
  postgres = config.services.postgresql.enable;
in
{
  options.modules.security.restic = {
    enable = mkEnableOption "restic backups";
    paths = mkOption {
      type = types.listOf types.str;
      default = [ ];
      example = [
        "/var/lib/forgejo"
        "/srv/files"
      ];
      description = "The files and directories to back up. Nothing is added automatically, so remember to add a service's data directory here when you enable it. Postgres is the exception: with it enabled, every database is dumped before each backup and the dumps are included, so leave `/var/lib/postgresql` out.";
    };
    repository = mkOption {
      type = types.str;
      default = "/mnt/backup";
      example = "/mnt/backup";
      description = "The restic repository to back up to. For a local repository, the backup only runs while the path is mounted.";
    };
    keepLast = mkOption {
      type = types.int;
      default = 5;
      description = "How many of the most recent snapshots to keep when pruning. Older snapshots are deleted.";
    };
  };
  config = mkIf cfg.enable {
    modules.security.sops.secrets.restic-password.path = "/var/secrets/restic-password";
    modules.services.monitoring.ntfy.scripts.failure.units = [
      "restic-backups-grand-backup"
    ]
    ++ lib.optional postgres "postgresqlBackup";

    # copying a live cluster's files gives a backup that may not restore, so dump it instead.
    # no timer of its own: the backup starts the dump and waits for it
    services.postgresqlBackup = mkIf postgres {
      enable = true;
      backupAll = true;
      compression = "zstd";
      startAt = [ ];
    };

    systemd.services.restic-backups-grand-backup = {
      # the backup drive is mounted with nofail, so without this a missing drive
      # means restic quietly initialises a new repository on the root drive
      unitConfig.RequiresMountsFor = mkIf (lib.hasPrefix "/" cfg.repository) cfg.repository;
      wants = mkIf postgres (singleton "postgresqlBackup.service");
      after = mkIf postgres (singleton "postgresqlBackup.service");
    };
    services.restic.backups.grand-backup = {
      passwordFile = config.modules.security.sops.secrets.restic-password.path;
      inherit (cfg) repository;
      paths = cfg.paths ++ lib.optional postgres config.services.postgresqlBackup.location;
      initialize = true;
      runCheck = true;
      pruneOpts = lib.singleton "--keep-last ${toString cfg.keepLast}";
    };
  };
}
