{
  config,
  lib,
  inputs,
  pkgs,
  ...
}:
let
  inherit (lib) mkIf singleton mkEnableOption;
  cfg = config.modules.services.gaming.minecraft;
  rconPorts = lib.pipe config.services.minecraft-servers.servers [
    (lib.filterAttrs (_: s: s.enable && (s.serverProperties.enable-rcon or false)))
    (lib.mapAttrsToList (_: s: s.serverProperties."rcon.port" or 25575))
  ];
in
{
  imports = singleton inputs.nix-minecraft.nixosModules.minecraft-servers;
  options.modules.services.gaming.minecraft.enable = mkEnableOption "minecraft";

  config = mkIf cfg.enable {
    modules.security.sops.secrets.minecraft-rcon-password.path = "/var/secrets/minecraft-rcon-password";
    environment.systemPackages = [
      pkgs.rconc
      pkgs.packwiz
    ];
    services.minecraft-servers = {
      enable = true;
      eula = true;
      openFirewall = true;
      dataDir = "/var/lib/minecraft";
      environmentFile = config.modules.security.sops.secrets.minecraft-rcon-password.path;
    };
    # openFirewall opens rcon to the world as well; only the local backup scripts need it
    networking.firewall.extraCommands = lib.concatMapStrings (port: ''
      ip46tables -I nixos-fw -p tcp --dport ${toString port} ! -i lo -j nixos-fw-refuse
    '') rconPorts;
  };
}
