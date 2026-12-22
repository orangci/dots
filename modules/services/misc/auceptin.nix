{
  config,
  lib,
  inputs,
  ...
}:
let
  cfg = config.modules.services.misc.auceptin;
in
{
  imports = lib.singleton inputs.auceptin.nixosModules.default;

  options.modules.services.misc.auceptin = lib.my.mkServerModule {
    name = "Auceptin";
    port = 8840;
  };

  config = lib.mkIf cfg.enable {
    # it logs in the same alts, and two sessions per account would double every roll and claim
    assertions = lib.singleton {
      assertion = !config.modules.services.misc.mudaremote.enable;
      message = "auceptin and mudaremote log in the same alts; enable only one of them.";
    };

    # AUCEPTIN_{SECRET_KEY,TOKEN_KEY,OIDC_ISSUER,OIDC_CLIENT_ID,OIDC_CLIENT_SECRET,NTFY_URL,NTFY_TOKEN}.
    # the token key must stay the one the db's tokens were encrypted with
    modules.security.sops.secrets.auceptin-env.path = "/var/secrets/auceptin-env";
    modules.security.sandbox = {
      auceptin = { };
      # runs the alts, apart from the website so that updating one leaves the other be
      auceptin-engine = { };
    };

    services.auceptin = {
      enable = true;
      inherit (cfg) port;
      environmentFile = config.modules.security.sops.secrets.auceptin-env.path;
      settings.AUCEPTIN_DEFAULT_CHANNEL = "1557315591562469386";
    };
  };
}
