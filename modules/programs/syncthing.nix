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
    # an empty home with only syncthing's own state and the synced folders in it. a folder
    # added in the gui elsewhere in home needs binding here too
    modules.security.sandbox.syncthing = {
      ProtectHome = "tmpfs";
      BindPaths = [
        "/home/${sysadmin.username}/.local/share/syncthing"
        "/home/${sysadmin.username}/docs"
      ];
      # local discovery lists the network interfaces
      RestrictAddressFamilies = [
        "AF_INET"
        "AF_INET6"
        "AF_UNIX"
        "AF_NETLINK"
      ];
    };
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
