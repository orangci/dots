{
  config,
  lib,
  ...
}:
let
  inherit (lib) mkIf;
  cfg = config.modules.services.tools.libretranslate;
in
{
  options.modules.services.tools.libretranslate = lib.my.mkServerModule {
    name = "LibreTranslate";
    subdomain = "translate";
  };

  config = mkIf cfg.enable {
    # temporary-bypass: flask-session caps flit_core below 4, which nixpkgs has outgrown; drop once
    # nixpkgs' flask-session builds without it
    nixpkgs.overlays = lib.singleton (
      _: prev: {
        pythonPackagesExtensions = prev.pythonPackagesExtensions ++ [
          (_: pyprev: {
            flask-session = pyprev.flask-session.overridePythonAttrs (old: {
              postPatch = (old.postPatch or "") + ''
                substituteInPlace pyproject.toml --replace-fail '"flit_core<4"' '"flit_core"'
              '';
            });
          })
        ];
      }
    );

    services.libretranslate = {
      enable = true;
      inherit (cfg) port;
      updateModels = true;
      enableApiKeys = false;
      extraArgs = {
        hide-api = false; # Hide the API request/response fields in the frontend
        metrics = true;
        batch-limit = 25; # max number of texts you can translate in a batch request
        req-limit = 20; # minutely request limit
      };
    };
  };
}
