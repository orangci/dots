{
  pkgs,
  lib,
  ...
}:
{
  imports = [
    ./hardware.nix
  ]
  ++ lib.my.recursivelyImport [ ../../modules ];

  modules = {
    core.users.home-manager.stateVersion = "26.05";
    core.boot.enable = true;
    core.networking.enable = true;
    desktop = {
      common.enable = true;
      compositors.hyprland.enable = true;
      display-managers.sddm.enable = true;
      display-managers.sddm.theme = "stray";
      file-managers.thunar.enable = true;
      fonts.enable = true;
    };
    hardware = {
      drivers.intel.enable = true;
      bluetooth.enable = true;
      btrfs.enable = true;
      sound.enable = true;
      printing.enable = true;
    };
    security.sudo-rs.enable = true;
    security.sops.enable = true;
    programs.syncthing.enable = true;
    programs.pim.enable = true;
    gaming = {
      wine.enable = true;
      lutris.enable = true;
      steam.enable = true;
      minecraft.enable = true;
    };
  };

  services.tailscale.enable = true;

  # read by patchu-search (home/desktop/patchu-search.nix)
  modules.security.sops.secrets.patchu-api-key.owner = "orangc";

  # compressed swap in ram, so a busy firefox and minecraft squeeze instead of the oom killer stepping in
  zramSwap.enable = true;

  time.timeZone = "Asia/Riyadh";
  system.stateVersion = "26.05";
  # networking.nameservers = lib.mkForce [ "192.168.8.191" ];
  hardware.logitech.wireless.enable = true;
  # temporary-bypass: solaar's hid-parser caps flit_core below 4, which nixpkgs has outgrown; drop
  # once nixpkgs' hid-parser builds without it
  nixpkgs.overlays = lib.singleton (
    _: prev: {
      pythonPackagesExtensions = prev.pythonPackagesExtensions ++ [
        (_: pyprev: {
          hid-parser = pyprev.hid-parser.overridePythonAttrs (old: {
            postPatch = (old.postPatch or "") + ''
              substituteInPlace pyproject.toml --replace-fail "'flit_core >=3.2,<4'" "'flit_core >=3.2'"
            '';
          });
        })
      ];
    }
  );
  programs.kdeconnect.enable = true;
  programs.gpu-screen-recorder.enable = true;

  environment.systemPackages = with pkgs; [
    micro
    libnotify
    zoom-us
  ];

  boot.loader.systemd-boot.windows."windows10" = {
    title = "Michaelsoft Binbows";
    efiDeviceHandle = "FS0";
  };
}
