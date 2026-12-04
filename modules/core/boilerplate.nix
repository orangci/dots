{
  config,
  lib,
  sysadmin,
  ...
}:
let
  inherit (config.modules.core.ssh) lanPasswords;
in
{
  options.modules.core.ssh.lanPasswords = lib.mkOption {
    type = lib.types.bool;
    default = true;
    description = "Whether SSH accepts passwords from loopback, the LAN and the tailnet. Keys work everywhere regardless. Turn it off where a password would be enough for root, exempli gratia with passwordless sudo rules.";
  };

  # applies to every host. anything only a machine with a screen needs goes in
  # modules/desktop/common.nix instead
  config = {
    time.hardwareClockInLocalTime = true;
    users.mutableUsers = true;
    programs = {
      nh = {
        enable = true;
        flake = "/home/${sysadmin.username}/dots"; # sets NH_FLAKE
      };
      fuse.userAllowOther = true;
      gnupg.agent = {
        enable = true;
        enableSSHSupport = true;
      };
    };

    security.polkit.enable = true;

    modules.core.networking.lanOnlyPorts.tcp = config.services.openssh.ports;
    services.openssh = {
      enable = true;
      settings.PasswordAuthentication = false;
      settings.PermitRootLogin = "no";
      extraConfig = lib.mkIf lanPasswords ''
        Match Address 127.0.0.0/8,::1,192.168.0.0/16,100.64.0.0/10,fd7a:115c:a1e0::/48
          PasswordAuthentication yes
      '';
      # pam would otherwise take passwords through keyboard-interactive
      settings.KbdInteractiveAuthentication = lib.mkIf (!lanPasswords) false;
    };
    security.pam.services.sshd.unixAuth = lib.mkIf lanPasswords (lib.mkForce true);

    powerManagement.cpuFreqGovernor = "performance";
  };
}
