{
  config,
  lib,
  pkgs,
  ...
}:
let
  inherit (lib) singleton mkIf;
  cfg = config.modules.services.media.kavita;
in
{
  options.modules.services.media.kavita = lib.my.mkServerModule {
    name = "Kavita";
    subdomain = "read";
  };

  config = mkIf cfg.enable {
    modules.security.sandbox.kavita = {
      # .net compiles at runtime
      MemoryDenyWriteExecute = false;
      ReadWritePaths = singleton "/var/lib/kavita";
      # private collections stay out of sight; the rest of /srv is read only
      InaccessiblePaths = [
        "-/srv/files/media/.cosine"
        "-/srv/files/school"
      ];
    };
    # so kavita can access copyparty directories
    users.users.kavita.extraGroups = mkIf config.modules.services.files.copyparty.enable (
      singleton "copyparty"
    );
    modules.security.sops.secrets.kavita-token.path = "/var/secrets/kavita-token";
    services.kavita = {
      enable = true;
      settings.Port = cfg.port;
      credentials.token_key = config.modules.security.sops.secrets.kavita-token.path;
    };
    # for downloading manga and for ebook-meta
    environment.systemPackages = [
      pkgs.mangal
      pkgs.calibre
    ];
  };
}
