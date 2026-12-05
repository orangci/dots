{
  config,
  lib,
  ...
}:
let
  inherit (lib)
    mkIf
    mkOption
    mkEnableOption
    types
    concatMap
    mkForce
    ;
  inherit (builtins) concatStringsSep;
  cfg = config.modules.services.databases.postgresql;
  passwordSecret = user: "postgresql-${user}-password";
in
{
  options.modules.services.databases.postgresql = {
    enable = mkEnableOption "postgresql";

    port = mkOption {
      type = types.port;
      default = 5432;
      description = "The port PostgreSQL listens on.";
    };

    databases = mkOption {
      type = types.listOf types.str;
      default = [ ];
      example = [ "kaju" ];
      description = "The databases to create if they do not exist yet. A database only accepts the user of the same name, with a password, see `users`.";
    };

    users = mkOption {
      type = types.listOf types.str;
      default = [ ];
      example = [ "kaju" ];
      description = "The users to create if they do not exist yet. A user becomes the owner of the database with the same name, if there is one, and logs in with the password in the `postgresql-<user>-password` secret, from the socket, loopback, podman, the tailnet or the LAN.";
    };
  };

  config = mkIf cfg.enable {
    services.postgresql = {
      enable = true;
      settings.port = cfg.port;
      settings.listen_addresses = mkForce "*";
      ensureDatabases = cfg.databases;
      ensureUsers = map (name: {
        inherit name;
        ensureDBOwnership = true;
      }) cfg.users;

      # each user only reaches its own database, always with a password: containers share the
      # socket, so trusting it let any of them in as anyone.
      # 10.88.x.x is podman, 100.64.x.x and fd7a:115c:a1e0:: are tailscale, 192.168.x.x is LAN
      authentication = concatStringsSep "\n" (
        concatMap (user: [
          "local ${user} ${user} scram-sha-256"
          "host ${user} ${user} 127.0.0.1/32 scram-sha-256"
          "host ${user} ${user} ::1/128 scram-sha-256"
          "host ${user} ${user} 10.88.0.0/16 scram-sha-256"
          "host ${user} ${user} 100.64.0.0/10 scram-sha-256"
          "host ${user} ${user} fd7a:115c:a1e0::/48 scram-sha-256"
          "host ${user} ${user} 192.168.0.0/16 scram-sha-256"
        ]) cfg.users
      );
    };

    modules.security.sops.secrets = lib.genAttrs (map passwordSecret cfg.users) (_: {
      owner = "postgres";
    });
    modules.security.sandbox.postgresql-passwords = {
      # removing the postgres user's ipc on exit would pull shared memory from under postgres
      RemoveIPC = false;
      RestrictAddressFamilies = [ "AF_UNIX" ];
      IPAddressDeny = "any";
    };
    # ensureUsers can't set passwords, so this does, after every start
    systemd.services.postgresql-passwords = {
      description = "Set PostgreSQL user passwords";
      wantedBy = [ "postgresql.service" ];
      after = [ "postgresql-setup.service" ];
      requires = [ "postgresql-setup.service" ];
      serviceConfig = {
        Type = "oneshot";
        User = "postgres";
      };
      path = [ config.services.postgresql.package ];
      script = lib.concatMapStrings (user: ''
        psql --port=${toString cfg.port} -v ON_ERROR_STOP=1 --quiet \
          -v pw="$(cat ${config.sops.secrets.${passwordSecret user}.path})" <<EOF
        ALTER ROLE "${user}" PASSWORD :'pw';
        EOF
      '') cfg.users;
    };

    # tailscale0 is already trusted, this opens the LAN. pg_hba still limits who may log in
    networking.firewall.allowedTCPPorts = [ cfg.port ];
    modules.core.networking.lanOnlyPorts.tcp = [ cfg.port ];
  };
}
