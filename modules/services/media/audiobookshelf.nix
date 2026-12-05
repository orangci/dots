{
  config,
  lib,
  ...
}:
let
  inherit (lib) mkIf singleton;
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
      # private collections stay out of sight; the rest of /srv is read only
      InaccessiblePaths = [
        "-/srv/files/media/.cosine"
        "-/srv/files/school"
      ];
    };
    # so audiobookshelf can access copyparty directories
    users.users.audiobookshelf.extraGroups = mkIf config.modules.services.files.copyparty.enable (
      singleton "copyparty"
    );
    services.audiobookshelf = {
      enable = true;
      inherit (cfg) port;
      host = "0.0.0.0";
    };
  };
}
