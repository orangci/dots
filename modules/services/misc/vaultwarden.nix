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
    services.vaultwarden = {
      enable = true;
      backupDir = "/var/backup/vaultwarden";
      environmentFile = config.modules.security.sops.secrets.vaultwarden_admin_token.path;
      config = {
        domain = "https://${cfg.subdomain}.${flakeSettings.domains.primary}/";
        signupsAllowed = false;
        rocketPort = cfg.port;
      };
    };
  };
}
