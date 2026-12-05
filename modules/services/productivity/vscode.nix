{
  config,
  lib,
  pkgs,
  sysadmin,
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
    };

    # shortcut: a one-off move of the sysadmin's extensions and settings from when it ran as
    # them, delete once the code user has them
    systemd.services.openvscode-server.serviceConfig.ExecStartPre =
      "+"
      + pkgs.writeShellScript "openvscode-server-migrate" ''
        set -eu
        old=/home/${sysadmin.username}/.vscode-server
        new=${home}/.vscode-server
        [ -e "$new/.migrated" ] && exit 0
        mkdir -p "$new/data"
        rm -rf "$new/extensions" "$new/data/User" "$new/data/Machine"
        cp -a "$old/extensions" "$new/extensions"
        cp -a "$old/data/User" "$old/data/Machine" "$new/data/"
        sed -i "s|$old|$new|g" "$new/extensions/extensions.json"
        chown -R ${user}:users "$new"
        touch "$new/.migrated"
      '';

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
