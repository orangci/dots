{
  config,
  lib,
  sysadmin,
  flakeSettings,
  ...
}:
let
  inherit (lib)
    mkEnableOption
    ;
  cfg = config.modules.programs.syncthing;
in
{
  options.modules.programs.syncthing.enable = mkEnableOption "Syncthing folder syncing";
  config = lib.mkIf cfg.enable {
    # peers elsewhere still connect through syncthing's relays
    modules.core.networking.lanOnlyPorts = {
      tcp = [ 22000 ];
      udp = [
        22000
        21027
      ];
    };
    # the gui, over the tailnet only. syncthing refuses hosts other than localhost, hence the header
    modules.services.infrastructure.caddy.virtualHosts =
      lib.mkIf config.modules.services.infrastructure.caddy.enable
        {
          "https://syncthing.${flakeSettings.domains.tailnet}".extraConfig = ''
            bind tailscale/syncthing
            tls {
              get_certificate tailscale
            }
            reverse_proxy localhost:8384 {
              header_up Host {upstream_hostport}
            }
          '';
        };
    services.syncthing = {
      enable = true;
      openDefaultPorts = true; # only works for single-user machines btw
      guiAddress = "127.0.0.1:8384";
      # i don't actually want this to be declarative lol
      overrideFolders = false;
      overrideDevices = false;
      user = sysadmin.username;
      dataDir = "/home/${sysadmin.username}/.local/share/syncthing";
    };
  };
}
