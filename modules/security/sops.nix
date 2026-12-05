# For documentation on this module, see `/docs/secrets.md`.
{
  config,
  lib,
  pkgs,
  inputs,
  host,
  ...
}:
let
  inherit (lib) mkEnableOption mkAliasOptionModule;
  cfg = config.modules.security.sops;
in
{
  imports = [
    inputs.sops-nix.nixosModules.sops
    (mkAliasOptionModule [ "modules" "security" "sops" "secrets" ] [ "sops" "secrets" ])
  ];

  options.modules.security.sops.enable = mkEnableOption "sops-nix secret management";

  config = lib.mkIf cfg.enable {
    environment.systemPackages = with pkgs; [
      sops
      age
      ssh-to-age
    ];

    sops = {
      # each host can only decrypt its own file and shared.yaml, see .sops.yaml
      defaultSopsFile = ../../secrets/${host}.yaml;
      defaultSopsFormat = "yaml";
      age = {
        sshKeyPaths = [ "/etc/ssh/ssh_host_ed25519_key" ];
        keyFile = "/var/lib/sops-nix/key.txt";
        generateKey = true;
      };
    };
  };
}
