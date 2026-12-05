{
  config,
  lib,
  pkgs,
  ...
}:

let
  inherit (lib)
    mkIf
    ;

  cfg = config.modules.services.productivity.vscode;
  user = "code";
  home = "/home/${user}";
in
{
  options.modules.services.productivity.vscode = lib.my.mkServerModule {
    name = "VSCode Server";
    subdomain = "code";
    glanceIcon = "si:vscodium";
  };

  config = mkIf cfg.enable {
    modules.security.sops.secrets.vscode-server-connection-token = {
      path = "/var/secrets/vscode-server-connection-token";
      owner = user;
    };

    # its own user without wheel: whoever gets past the token gets a shell, but not root, and
    # not the sysadmin's home with its keys
    users.users.${user} = {
      isNormalUser = true;
      inherit home;
      homeMode = "700";
      shell = pkgs.fish;
    };

    services.openvscode-server = {
      enable = true;
      inherit (cfg) port;

      inherit user;
      group = "users";
      serverDataDir = "${home}/.vscode-server";
      extensionsDir = "${home}/.vscode-server/extensions";

      telemetryLevel = "crash";
      connectionTokenFile = config.modules.security.sops.secrets.vscode-server-connection-token.path;

      extraPackages = with pkgs; [
        git
        nix
        nixd
      ];
    };
  };
}
