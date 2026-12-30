{
  pkgs,
  lib,
  flakeSettings,
  sysadmin,
  ...
}:
let
  enableServerModule =
    port:
    {
      cf ? true,
      ts ? true,
      ntfy ? true,
      glance ? true,
    }:
    {
      enable = true;
      inherit port;
      cloudflared.enable = cf;
      internalTailscaleDomain.enable = ts;
      ntfyChecking.enable = ntfy;
      glance.enable = glance;
    };

in
{
  imports = [
    ./hardware.nix
  ]
  ++ lib.my.recursivelyImport [ ../../modules ];

  modules = {
    desktop.fonts.enable = true;
    core.boot.enable = true;
    core.networking.enable = true;
    hardware.drivers.intel.enable = true;
    hardware.btrfs.enable = true;
    programs.syncthing.enable = true;
    programs.pim = {
      enable = true;
      linger = true;
      ntfy = true;
    };
    security.sops.enable = true;
    security.sudo-rs.enable = true;
    # none of these have any business talking to the rest of the box. postgres and redis over
    # unix sockets are unaffected, and our own domains resolve to cloudflare, so these still
    # reach pocket-id and friends the long way round
    security.isolate = [
      "audiobookshelf"
      "auceptin"
      "copyparty"
      "digitan"
      "immich-machine-learning"
      "kavita"
      # temporary-bypass: libretranslate is off, see below; add it back along with the service
      # "libretranslate"
      "miniflux"
      "ntfy-sh"
      "pocket-id"
      "searx"
      "takina"
      "wakapi"
      "wastebin"
      "zipline"
    ];
    security.restic = {
      enable = true;
      paths = [
        "/home/${sysadmin.username}"
        "/srv/files"
        "/var/lib/immich"
        "/var/lib/forgejo"
        "/var/lib/vaultwarden"
        "/var/lib/matrix-synapse"
        "/var/lib/mautrix-discord"
        "/var/lib/davis"
        "/var/lib/patchu"
        "/var/lib/pocket-id"
        "/var/lib/kavita"
        "/var/lib/audiobookshelf"
        "/var/lib/opnform"
        "/var/lib/reviewbot"
        # DynamicUser services keep their state here, /var/lib/<name> is only a symlink
        "/var/lib/private/zipline"
        "/var/lib/private/ntfy-sh"
        "/var/lib/private/technitium-dns-server"
        "/var/lib/private/wakapi"
        "/var/lib/private/wastebin"
        "/var/lib/private/mudaremote"
        "/var/lib/private/auceptin"
        "/var/lib/private/digitan"
        "/var/backup/vaultwarden"
        "/var/backups/takina"
      ];
    };
    services = {
      databases.postgresql = {
        enable = true;
        users = [ "kaju" ];
        databases = [ "kaju" ];
      };
      infrastructure = {
        caddy.enable = true;
        cloudflared.enable = true;
        technitium.enable = true;
        tailscale.enable = true;
        pocket-id = enableServerModule 8801 { };
      };

      files = {
        copyparty = enableServerModule 8822 { };
        wastebin = enableServerModule 8809 { };
        zipline = enableServerModule 8819 { };
      };

      media = {
        audiobookshelf = enableServerModule 8826 { };
        digitan = enableServerModule 8828 { };
        immich = enableServerModule 8807 { };
        kavita = enableServerModule 8829 { };
      };

      misc = {
        matrix-synapse = (enableServerModule 8824 { }) // {
          serverName = flakeSettings.domains.primary;
        };
        mautrix-discord.enable = true;
        miniflux = enableServerModule 8827 { };
        vaultwarden = enableServerModule 8818 { };
        #horsering = enableServerModule 8834 { };
        takina.enable = true;
        reviewbot = {
          enable = true;
          webhook.expose = true;
        };
        # replaced by auceptin, which hosts mudaremote itself
        mudaremote.enable = false;
        auceptin = enableServerModule 8840 { glance = false; };
        patchu = enableServerModule 8838 {
          # caddy and cloudflared are wired by the module itself
          cf = false;
          ts = false;
        };
      };

      monitoring = {
        ntfy = (enableServerModule 8812 { ntfy = false; }) // {
          scripts.services.enable = true;
          scripts.temperature.enable = true;
          scripts.failure.enable = true;
        };
        glance = enableServerModule 8806 { glance = false; };
        #beszel = enableServerModule 8825 { };
        speedtest = enableServerModule 8816 { };
        umami = enableServerModule 8820 { };
        wakapi = enableServerModule 8833 { };
      };

      productivity = {
        forgejo = (enableServerModule 8805 { }) // {
          runner.uuid = "0fb6e3b5-9778-4cda-af22-0ef67ceb66f8";
          renovate.enable = true;
        };
        davis = enableServerModule 8831 { };
        opnform = enableServerModule 8836 { };
        # tailnet only: it's a shell as a wheel user behind a single token
        vscode = enableServerModule 8823 {
          cf = false;
          glance = false;
          ntfy = false;
        };
      };

      tools = {
        it-tools = enableServerModule 8808 { };
        # temporary-bypass: mupdf's python bindings fail to build since the 27.05 bump, and
        # argos-translate-files needs them through pymupdf; drop once nixpkgs' mupdf builds
        libretranslate = (enableServerModule 8832 { }) // {
          enable = false;
        };
        searxng = enableServerModule 8815 { };
      };

      webpages = {
        main = enableServerModule 8804 { };
        notes = enableServerModule 8814 { };
        ndg = enableServerModule 8813 { };
        fumos-net = enableServerModule 8835 { };
      };

      gaming.minecraft = {
        enable = true;
        feysac = {
          enable = true;
          packCommit = "f3eb9c67c3684531b09b2b455d0a19d276494c0c";
          packHash = "sha256-qIjEp5MIybqQB2HIEvr3OvkgqLX2l4IIUH+crwCUD7M=";
          maxRAM = 8;
          # pregen cooks the 4-core cpu at 5; raise it again once chunky is done
          maxCPU = 4;
          motd = "Lord of Mysteries";
          automatic-backups.enable = true;
        };
      };
    };
  };

  # the i7-6700 hits 100 °C under sustained load at its 4 ghz turbo
  powerManagement.cpufreq.max = 3200000;

  programs.dconf.enable = true;
  # root evaluates the flake under sudo and needs to fetch private inputs
  programs.git = {
    enable = true;
    config.credential.helper = "store --file /home/${sysadmin.username}/.git-credentials";
  };

  # passwordless nixos-rebuild in sudo makes a guessed password root
  modules.core.ssh.lanPasswords = false;
  users.users.${sysadmin.username}.openssh.authorizedKeys.keys = [
    # phone
    "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIDnHWaSKTpYEE9TWdlhclESZZYIzEZOrhtKKSo3AoEjH"
  ];

  services.smartd = {
    enable = true;
    devices = lib.singleton { device = "/dev/nvme0"; };
  };

  time.timeZone = "Asia/Riyadh";
  system.stateVersion = "25.05";
  # networking.nameservers = lib.mkForce [ "::1" ];
  # networking.resolvconf.enable = false;

  environment.systemPackages = with pkgs; [
    micro
    smartmontools # smartd drive health monitoring
  ];
}
