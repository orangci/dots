{
  config,
  lib,
  ...
}:
let
  inherit (lib) mkIf singleton;
  cfg = config.modules.services.monitoring.umami;
in
{
  options.modules.services.monitoring.umami = lib.my.mkServerModule {
    name = "Umami";
    glanceIcon = "auto-invert sh:umami";
  };

  config = mkIf cfg.enable {
    modules.services.databases.postgresql = {
      users = singleton "umami";
      databases = singleton "umami";
    };
    modules.security.sops.secrets.umami-app-secret.path = "/var/secrets/umami-app-secret";
    sops.templates.umami-db-env.content = "DATABASE_URL=postgresql://umami:${config.sops.placeholder.postgresql-umami-password}@localhost/umami?host=/run/postgresql";
    systemd.services.postgresql.before = [ "podman-umami.service" ];
    systemd.services.postgresql.requiredBy = [ "podman-umami.service" ];

    assertions = lib.singleton {
      assertion = config.modules.services.databases.postgresql.enable;
      message = "Umami requires modules.services.databases.postgresql.enable to be set to true.";
    };

    virtualisation.oci-containers.containers.umami = {
      # postgresql-latest stopped being updated, and its stale next.js is how this got broken into
      image = "ghcr.io/umami-software/umami:latest";
      # not read-only: it writes its tracker script under the renamed name at start
      extraOptions = singleton "--userns=auto";
      ports = [ "127.0.0.1:${toString cfg.port}:3000" ];
      environmentFiles = [
        config.modules.security.sops.secrets.umami-app-secret.path
        config.sops.templates.umami-db-env.path
      ];
      volumes = [ "/run/postgresql:/run/postgresql:ro" ];
      environment = {
        TRACKER_SCRIPT_NAME = "data.js";
        COLLECT_API_ENDPOINT = "/api/postData";
        DATABASE_TYPE = "postgresql";
      };
    };
  };
}
