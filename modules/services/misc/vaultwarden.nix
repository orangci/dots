{
  config,
  lib,
  flakeSettings,
  ...
}:
let
  inherit (lib)
    mkIf
    ;
  cfg = config.modules.services.misc.vaultwarden;
  # vaultwarden itself; caddy takes cfg.port, which the tunnel and domains point at
  rocketPort = cfg.port + 40;
in
{
  options.modules.services.misc.vaultwarden = lib.my.mkServerModule {
    name = "Vaultwarden";
    subdomain = "vault";
    glanceIcon = "auto-invert sh:vaultwarden";
  };

  config = mkIf cfg.enable {
    # holds the argon2id hash of the /admin token; the token itself is the vaultwarden_admin_password
    # key in secrets.yaml, which isn't deployed anywhere
    modules.security.sops.secrets.vaultwarden_admin_token.path = "/var/lib/vaultwarden.env";
    # a changed secret doesn't restart the service on its own
    systemd.services.vaultwarden.restartTriggers = lib.singleton config.sops.secrets.vaultwarden_admin_token.sopsFileHash;
    # cloudflare sets Cf-Connecting-IP on everything that comes through the tunnel, so /admin
    # stays reachable from the lan and tailnet only
    modules.services.infrastructure.caddy.virtualHosts.":${toString cfg.port}".extraConfig = ''
      @publicAdmin {
        path /admin /admin/*
        header Cf-Connecting-IP *
      }
      respond @publicAdmin 404
      reverse_proxy localhost:${toString rocketPort}
    '';
    modules.security.sandbox.backup-vaultwarden = {
      # the data folder too: sqlite may need to make the database's -shm file to read it
      ReadWritePaths = [
        "/var/lib/vaultwarden"
        config.services.vaultwarden.backupDir
      ];
      RestrictAddressFamilies = [ "AF_UNIX" ];
      IPAddressDeny = "any";
    };
    services.vaultwarden = {
      enable = true;
      backupDir = "/var/backup/vaultwarden";
      environmentFile = config.modules.security.sops.secrets.vaultwarden_admin_token.path;
      config = {
        domain = "https://${cfg.subdomain}.${flakeSettings.domains.primary}/";
        signupsAllowed = false;
        inherit rocketPort;
      };
    };
  };
}
