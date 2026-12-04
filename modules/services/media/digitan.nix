{
  config,
  lib,
  inputs,
  flakeSettings,
  ...
}:
let
  cfg = config.modules.services.media.digitan;
in
{
  imports = lib.singleton inputs.digitan.nixosModules.default;

  options.modules.services.media.digitan = lib.my.mkServerModule {
    name = "Digitan";
    glanceIcon = "si:myanimelist";
  };

  config = lib.mkIf cfg.enable {
    # MAL_CLIENT_{ID,SECRET}, OIDC_CLIENT_{ID,SECRET}, SESSION_SECRET. whoever pocket-id lets
    # through may edit, so its client is limited to the sysadmin's group
    modules.security.sops.secrets.digitan-env = { };

    services.digitan = {
      enable = true;
      inherit (cfg) port;
      # only the primary domain: oauth callbacks and csrf checks are pinned to this one
      origin = "https://${cfg.subdomain}.${flakeSettings.domains.primary}";
      malUsername = "orangc";
      oidcIssuer = "https://${config.modules.services.infrastructure.pocket-id.subdomain}.${flakeSettings.domains.primary}";
      environmentFile = config.modules.security.sops.secrets.digitan-env.path;
    };
    systemd.services.digitan.restartTriggers = lib.singleton config.sops.secrets.digitan-env.sopsFileHash;
  };
}
