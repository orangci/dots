{
  config,
  lib,
  sysadmin,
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
    services.syncthing = {
      enable = true;
      openDefaultPorts = true; # only works for single-user machines btw
      guiAddress = "0.0.0.0:8384";
      # i don't actually want this to be declarative lol
      overrideFolders = false;
      overrideDevices = false;
      user = sysadmin.username;
      dataDir = "/home/${sysadmin.username}/.local/share/syncthing";
    };
  };
}
