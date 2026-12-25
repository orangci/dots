{
  config,
  lib,
  pkgs,
  sysadmin,
  ...
}:
let
  inherit (lib)
    mkIf
    mkOption
    mkEnableOption
    types
    ;
  cfg = config.modules.services.misc.mautrix-discord;
  synapse = config.modules.services.misc.matrix-synapse;
  inherit (config.sops) placeholder templates;
in
{
  options.modules.services.misc.mautrix-discord = {
    enable = mkEnableOption "the Matrix-Discord bridge";
    port = mkOption {
      type = types.port;
      default = 8841;
      description = "The local port the bridge's appservice listens on. Only synapse talks to it.";
    };
  };

  config = mkIf cfg.enable {
    assertions = lib.singleton {
      assertion = synapse.enable;
      message = "mautrix-discord bridges into the local synapse, so enable modules.services.misc.matrix-synapse.";
    };

    modules.security.sops.secrets = {
      mautrix-discord-doublepuppet-as-token = { };
      mautrix-discord-doublepuppet-hs-token = { };
    };

    # double puppeting: a second appservice with no url that may act as any local user, so what
    # you send from discord itself arrives as your own matrix account, not a discord_ ghost
    sops.templates = {
      mautrix-discord-doublepuppet = {
        owner = "matrix-synapse";
        content = builtins.toJSON {
          id = "doublepuppet";
          url = null;
          as_token = placeholder.mautrix-discord-doublepuppet-as-token;
          hs_token = placeholder.mautrix-discord-doublepuppet-hs-token;
          sender_localpart = "doublepuppet";
          rate_limited = false;
          namespaces.users = lib.singleton {
            regex = "@.*:${lib.escapeRegex synapse.serverName}";
            exclusive = false;
          };
        };
      };
      mautrix-discord-env = {
        owner = "mautrix-discord";
        content = "DOUBLEPUPPET_AS_TOKEN=${placeholder.mautrix-discord-doublepuppet-as-token}";
      };
    };

    services.matrix-synapse.settings.app_service_config_files = [
      templates.mautrix-discord-doublepuppet.path
    ];

    services.mautrix-discord = {
      enable = true;
      # libolm is marked insecure, and this version's mautrix-go predates goolm, so the bridge is
      # built without crypto. bridge.encryption must stay off
      package = pkgs.mautrix-discord.overrideAttrs {
        buildInputs = [ ];
        tags = [ "nocrypto" ];
      };
      environmentFile = templates.mautrix-discord-env.path;
      settings = {
        homeserver = {
          address = "http://127.0.0.1:${toString synapse.port}";
          domain = synapse.serverName;
        };
        appservice = {
          address = "http://127.0.0.1:${toString cfg.port}";
          hostname = "127.0.0.1";
          inherit (cfg) port;
        };
        bridge = {
          login_shared_secret_map.${synapse.serverName} = "as_token:$DOUBLEPUPPET_AS_TOKEN";
          # catch up on what was said while the bridge was down
          backfill.forward_limits.missed = {
            dm = 50;
            channel = 50;
            thread = 50;
          };
          permissions = {
            # other homeservers in bridged rooms are relayed through webhooks
            "*" = "relay";
            ${synapse.serverName} = "user";
            "@${sysadmin.username}:${synapse.serverName}" = "admin";
          };
        };
      };
    };

    # not isolated: it and synapse talk to each other over loopback
    modules.security.sandbox.mautrix-discord = { };
  };
}
