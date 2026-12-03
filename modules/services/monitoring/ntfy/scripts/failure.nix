{
  config,
  lib,
  flakeSettings,
  pkgs,
  ...
}:
let
  inherit (lib)
    mkIf
    mkEnableOption
    mkOption
    types
    singleton
    genAttrs
    ;
  cfg = config.modules.services.monitoring.ntfy.scripts.failure;
  ntfy = config.modules.services.monitoring.ntfy;
  ntfyUrl = "https://${ntfy.subdomain}.${flakeSettings.domains.primary}/${cfg.topic}";
  script = pkgs.writeShellApplication {
    name = "ntfy-script-failure";
    runtimeInputs = singleton pkgs.ntfy-sh;
    text = ''
      # the ntfy-access-token secret holds NTFY_ACCESS_TOKEN=...
      token="''${NTFY_ACCESS_TOKEN:-''${NTFY_TOKEN:-}}"
      ntfy publish --quiet --priority high --token "$token" ${ntfyUrl} \
        "$1 failed on ${config.networking.hostName}, see journalctl -u $1"
    '';
  };
in
{
  options.modules.services.monitoring.ntfy.scripts.failure = {
    enable = mkEnableOption "notifying through Ntfy when a watched systemd unit fails";
    topic = mkOption {
      type = types.str;
      default = "services";
      description = "The ntfy topic that failure notifications are published to. It is readable by everyone, see the `acl` option of the ntfy module.";
    };
    units = mkOption {
      type = types.listOf types.str;
      default = [ ];
      example = [ "restic-backups-grand-backup" ];
      description = "The systemd services, without the `.service` suffix, to notify about when they fail. Modules add their own, so a unit is only watched if this script is enabled.";
    };
  };

  config = mkIf cfg.enable {
    modules.services.monitoring.ntfy.acl = singleton "*:${cfg.topic}:read";
    systemd.services = {
      "ntfy-failure@" = {
        description = "Ntfy failure notification for %i";
        serviceConfig = {
          Type = "oneshot";
          ExecStart = "${script}/bin/ntfy-script-failure %i";
          DynamicUser = true;
          EnvironmentFile = config.modules.security.sops.secrets.ntfy-access-token.path;
        };
      };
    }
    // genAttrs cfg.units (_: {
      onFailure = singleton "ntfy-failure@%N.service";
    });
  };
}
