{
  config,
  lib,
  pkgs,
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
      # temporary-bypass: libolm is deprecated with known side-channel issues, but this bridge can't
      # do end-to-bridge encryption without it, and the rooms it bridges are encrypted. the waiver
      # covers only this copy; drop once mautrix-discord builds with goolm
      package =
        (pkgs.mautrix-discord.override {
          olm = pkgs.olm.overrideAttrs (old: {
            meta = old.meta // {
              knownVulnerabilities = [ ];
            };
          });
        }).overrideAttrs
          (old: {
            # temporary-bypass: pinned ahead of nixpkgs for its newer discordgo, which discord
            # accepts logins from again; drop once nixpkgs has mautrix-discord >= 0.7.8
            version = "0.7.8";
            src = old.src.override {
              rev = "v0.7.8";
              hash = "sha256-Lh0nqTLLidQanael88vyI7qUTSzkiYvBOgecl7dwuwY=";
            };
            vendorHash = "sha256-X8+1BEKwIKd24MFOlWSdh4ce6MF0CY1AA7LMkWdYzu0=";
            # only dms given a portal by hand reach matrix. upstream has no switch for it: without this every
            # new dm opens a room
            postPatch = (old.postPatch or "") + ''
              substituteInPlace user.go --replace-fail \
                "return database.GuildBridgeEverything" "return database.GuildBridgeIfPortalExists"
            '';
          });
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
          startup_private_channel_create_limit = 0;
          # joins encrypted rooms, but doesn't encrypt the ones it creates
          encryption.allow = true;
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
            "@c:${synapse.serverName}" = "admin";
          };
        };
      };
    };

    # not isolated: it and synapse talk to each other over loopback
    modules.security.sandbox.mautrix-discord = { };
  };
}
