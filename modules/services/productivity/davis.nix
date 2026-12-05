{
  config,
  lib,
  flakeSettings,
  sysadmin,
  ...
}:
let
  inherit (lib) mkIf singleton;
  cfg = config.modules.services.productivity.davis;
in
{
  options.modules.services.productivity.davis = lib.my.mkServerModule {
    name = "Davis";
    subdomain = "cal";
    glanceIcon = "di:davis";
  };

  config = mkIf cfg.enable {
    # the php-fpm master runs as root to start workers as davis, so it keeps setuid and setgid
    modules.security.sandbox.phpfpm-davis = {
      CapabilityBoundingSet = "CAP_SETUID CAP_SETGID CAP_CHOWN CAP_KILL";
      SystemCallFilter = [ "@system-service" ];
      # opcache's jit
      MemoryDenyWriteExecute = false;
      ReadWritePaths = [
        "/var/lib/davis"
        "/run/phpfpm"
      ];
    };
    modules.security.sops.secrets = {
      "davis/admin-password".path = "/var/secrets/davis-admin-password";
      "davis/app-secret".path = "/var/secrets/davis-app-secret";
    };
    services.davis = {
      enable = true;
      adminLogin = sysadmin.username;
      hostname = "${cfg.subdomain}.${flakeSettings.domains.primary}";
      adminPasswordFile = config.modules.security.sops.secrets."davis/admin-password".path;
      appSecretFile = config.modules.security.sops.secrets."davis/app-secret".path;
      nginx.listen = singleton {
        addr = "127.0.0.1";
        inherit (cfg) port;
      };
    };
  };
}
