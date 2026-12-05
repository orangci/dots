{
  config,
  lib,
  pkgs,
  ...
}:
let
  inherit (lib) singleton mkIf;
  cfg = config.modules.services.media.kavita;
  libraries = map (dir: "/srv/files/${dir}") [
    "books"
    "light-novels"
    "manga"
  ];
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
      # an empty /srv/files with only the libraries in it
      TemporaryFileSystem = "/srv/files:ro";
      BindPaths = libraries;
    };
    # the libraries are copyparty's; this lets its group, and so kavita, write all through them
    systemd.tmpfiles.rules = map (
      dir: "A+ ${dir} - - - - group:copyparty:rwX,default:group:copyparty:rwX"
    ) libraries;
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
