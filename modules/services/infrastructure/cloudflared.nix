{
  config,
  lib,
  flakeSettings,
  pkgs,
  ...
}:

let
  inherit (lib) types;
  cfg = config.modules.services.infrastructure.cloudflared;

  validModules = lib.concatMapAttrs (
    _: v:
    lib.filterAttrs (
      _: mod:
      mod.enable or false && mod.autoConfiguredServiceInfra or false && mod.cloudflared.enable or false
    ) v
  ) config.modules.services;

  mkIngress =
    domain:
    lib.mapAttrs' (
      _: mod: lib.nameValuePair "${mod.subdomain}.${domain}" "http://localhost:${toString mod.port}"
    ) validModules;

  domains = lib.filter (d: d != "" && d != null) [
    flakeSettings.domains.primary
    flakeSettings.domains.secondary
  ];

in
{
  options.modules.services.infrastructure.cloudflared = {
    enable = lib.mkEnableOption "Cloudflared";
    ingress = lib.mkOption {
      type = types.attrsOf types.str;
      default = { };
      example = lib.literalExpression ''lib.my.mkCloudflaredIngress "example" 8800'';
      description = "Extra hostnames to route through the Cloudflare Tunnel, as hostname to origin URL. Modules use this for services that `mkServerModule` can't configure automatically, usually via `lib.my.mkCloudflaredIngress`.";
    };
  };

  config = lib.mkIf cfg.enable {
    modules.security.sandbox = {
      cloudflared-tunnel-homelab = { };
      cloudflared-dns-route = { };
    };
    modules.security.sops.secrets."cloudflared/cert.pem".path = "/var/secrets/cloudflared/cert.pem";
    modules.security.sops.secrets."cloudflared/credentials.json".path =
      "/var/secrets/cloudflared/credentials.json";

    services.cloudflared = {
      enable = true;
      tunnels.homelab = {
        default = "http_status:404";
        certificateFile = config.modules.security.sops.secrets."cloudflared/cert.pem".path;
        credentialsFile = config.modules.security.sops.secrets."cloudflared/credentials.json".path;
        ingress = lib.mkMerge ((map mkIngress domains) ++ lib.singleton cfg.ingress);
      };
    };
    # important note:
    # this systemd service is from
    # https://git.satr14.my.id/satr14/nix-flake/src/commit/8745a66a2a00828c358a3899f9247751dd8a0c4b/modules/system/homelab/tunnels.nix
    # it is licensed under the MIT license by satr14
    # https://git.satr14.my.id/satr14/nix-flake/src/commit/8745a66a2a00828c358a3899f9247751dd8a0c4b/LICENSE
    systemd.services.cloudflared-dns-route =
      let
        # cert.pem is for the primary zone, and cloudflared tacks it onto any other hostname
        # (orang.ci.orangc.net and the like) rather than refusing
        primary = flakeSettings.domains.primary;
        primaryHostnames = lib.filter (host: host == primary || lib.hasSuffix ".${primary}" host) (
          builtins.attrNames config.services.cloudflared.tunnels.homelab.ingress
        );
      in
      {
        description = "Sync Cloudflare Tunnel DNS routes";
        after = [ "network-online.target" ];
        wants = [ "network-online.target" ];
        wantedBy = [ "multi-user.target" ];
        # re-sync when secrets change, a new cert.pem among them; it's idempotent
        restartTriggers = [ config.sops.secrets."cloudflared/cert.pem".sopsFileHash ];

        serviceConfig = {
          RemainAfterExit = true;
          Type = "oneshot";
          User = "root";
        };

        script = lib.concatMapStringsSep "\n" (domain: ''
          echo "Ensuring DNS route for ${domain}..."
          ${pkgs.cloudflared}/bin/cloudflared tunnel --origincert ${
            config.modules.security.sops.secrets."cloudflared/cert.pem".path
          } route dns --overwrite-dns $(${pkgs.jq}/bin/jq -r .TunnelID ${
            config.modules.security.sops.secrets."cloudflared/credentials.json".path
          }) ${domain} || true
        '') primaryHostnames;
      };
  };
}
