{
  config,
  sysadmin,
  ...
}:
{
  # applies to every host. anything only a machine with a screen needs goes in
  # modules/desktop/common.nix instead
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
    # pam would otherwise take passwords through keyboard-interactive
    settings.KbdInteractiveAuthentication = false;
    settings.PermitRootLogin = "no";
  };

  powerManagement.cpuFreqGovernor = "performance";
}
