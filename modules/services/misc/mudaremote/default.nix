{
  config,
  lib,
  pkgs,
  inputs,
  system,
  ...
}:

let
  inherit (lib) mkIf mkEnableOption;
  cfg = config.modules.services.misc.mudaremote;
  inherit (inputs.self.packages.${system}) mudaremote;
in
{
  options.modules.services.misc.mudaremote = {
    enable = mkEnableOption "MudaRemote Mudae scripting/automation";
  };

  config = mkIf cfg.enable {
    modules.security.sandbox.mudaremote-main = { };
    modules.security.sops.secrets.mudaremote-account-tokens.path =
      "/var/secrets/mudaremote-account-tokens";

    # its own journal, so its chatter doesn't push everything else out of the main one
    environment.etc."systemd/journald@mudaremote.conf".text = ''
      [Journal]
      MaxRetentionSec=6h
      SystemMaxUse=256M
    '';

    systemd.services.mudaremote-main = {
      description = "MudaRemote Mudae automation";
      wantedBy = [ "multi-user.target" ];
      after = [ "network-online.target" ];
      wants = [ "network-online.target" ];
      # pick up new account tokens on deploy. the hash covers all of secrets.yaml, so any secret
      # change restarts it too
      restartTriggers = [ config.sops.secrets.mudaremote-account-tokens.sopsFileHash ];

      serviceConfig = {
        Type = "simple";
        WorkingDirectory = mudaremote;
        ExecStart = pkgs.writeShellScript "mudaremote-run" ''
          set -eu
          exec ${mudaremote.python}/bin/python ${mudaremote}/mudae_preset_editor.py --preset "Main" "Brick1" "Brick2" "CCP" "Makeine" "Mud" "drugs"
        '';
        EnvironmentFile = config.modules.security.sops.secrets.mudaremote-account-tokens.path;
        Restart = "on-failure";
        RestartSec = 10;
        DynamicUser = true;
        StateDirectory = "mudaremote";
        Environment = "HOME=%S/mudaremote";
        NoNewPrivileges = true;
        PrivateTmp = true;
        ProtectSystem = "strict";
        ProtectHome = true;
        # read with journalctl --namespace=mudaremote
        LogNamespace = "mudaremote";
      };
    };
  };
}
