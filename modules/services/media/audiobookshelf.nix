{
  config,
  lib,
  ...
}:
let
  inherit (lib) mkIf;
  cfg = config.modules.services.media.audiobookshelf;
in
{
  options.modules.services.media.audiobookshelf = lib.my.mkServerModule {
    name = "Audiobookshelf";
    subdomain = "audio";
  };

  config = mkIf cfg.enable {
    modules.security.sandbox.audiobookshelf = {
      # node compiles at runtime
      MemoryDenyWriteExecute = false;
      InaccessiblePaths = [ "/srv/files" ];
      ReadWritePaths = [ "/srv/audiobookshelf" ];
    };
    services.audiobookshelf = {
      enable = true;
      inherit (cfg) port;
      host = "127.0.0.1";
    };
  };
}
