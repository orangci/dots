{
  config,
  lib,
  pkgs,
  inputs,
  flakeSettings,
  sysadmin,
  ...
}:
let
  inherit (lib) mkIf my;
  cfg = config.modules.services.productivity.forgejo;
  # the runner's actions cache
  cachePort = cfg.port + 35;
in
{
  options.modules.services.productivity.forgejo =
    my.mkServerModule {
      name = "Forgejo";
      subdomain = "git";
    }
    // {
      runner.uuid = lib.mkOption {
        type = lib.types.str;
        example = "c9e50be9-a7c3-4aee-ba35-624c4ff8c519";
        description = "UUID of the Forgejo runner, from the `uuid` field of its `.runner` file (`/var/lib/gitea-runner/forgejo/.runner` on hosts migrated from gitea-actions-runner). Not secret; the token is.";
      };
    };

  config = mkIf cfg.enable {
    modules.security.sandbox.forgejo-dump = {
      ReadWritePaths = [ config.services.forgejo.stateDir ];
      # the database is sqlite
      RestrictAddressFamilies = [ "AF_UNIX" ];
      IPAddressDeny = "any";
    };
    services.forgejo = {
      enable = true;
      package = pkgs.forgejo;
      dump = {
        # Backup configuration
        enable = true;
        type = "tar.gz";
        file = "forgejo-backup"; # Filename
        # Interval uses this specification: https://www.freedesktop.org/software/systemd/man/latest/systemd.time.html
        interval = "weekly";
      };

      settings = {
        DEFAULT.APP_NAME = "forgejo";
        # info logs every request, which crawlers turn into most of the journal
        log.LEVEL = "Warn";
        session.COOKIE_SECURE = true;
        service.DISABLE_REGISTRATION = true; # set to true after the first run
        time.DEFAULT_UI_LOCATION = config.time.timeZone;
        badges.GENERATOR_URL_TEMPLATE = "https://img.shields.io/badge/{{.label}}-{{.text}}-{{.color}}?style=for-the-badge";
        server = {
          ROOT_URL = "https://${cfg.subdomain}.${flakeSettings.domains.primary}/";
          DOMAIN = "${cfg.subdomain}.${flakeSettings.domains.primary}";
          HTTP_PORT = cfg.port;
          PROTOCOL = "http";
          LANDING_PAGE = "explore";
        };
        repository = {
          PREFERRED_LICENSES = "AGPL-3.0,GPL-3.0,ISC,CC-BY-SA-4.0,BSD-3-Clause,Unlicense";
          DISABLE_STARS = true;
          DEFAULT_BRANCH = "master";
          DEFAULT_REPO_UNITS = "repo.code,repo.issues,repo.pulls,repo.actions";
        };
        "repository.pull-request" = {
          DEFAULT_MERGE_STYLE = "rebase";
          DEFAULT_UPDATE_STYLE = "rebase";
        };
        ui = {
          DEFAULT_THEME = "rose-pine-rose";
          DEFAULT_SHOW_FULL_NAME = true;
          THEMES = "rose-pine-auto-foam,rose-pine-auto-gold,rose-pine-auto-iris,rose-pine-auto-love,rose-pine-auto-pine,rose-pine-auto-rose,rose-pine-dawn-foam,rose-pine-dawn-gold,rose-pine-dawn-iris,rose-pine-dawn-love,rose-pine-dawn-pine,rose-pine-dawn-rose,rose-pine-foam,rose-pine-gold,rose-pine-iris,rose-pine-love,rose-pine-moon-foam,rose-pine-moon-gold,rose-pine-moon-iris,rose-pine-moon-love,rose-pine-moon-pine,rose-pine-moon-rose,rose-pine-pine,rose-pine-rose,catppuccin-mocha-rosewater,catppuccin-mocha-flamingo,catppuccin-mocha-pink,catppuccin-mocha-mauve,catppuccin-mocha-red,catppuccin-mocha-maroon,catppuccin-mocha-peach,catppuccin-mocha-yellow,catppuccin-mocha-green,catppuccin-mocha-teal,catppuccin-mocha-sky,catppuccin-mocha-sapphire,catppuccin-mocha-blue,catppuccin-mocha-lavender,catppuccin-rosewater-auto,catppuccin-flamingo-auto,catppuccin-pink-auto,catppuccin-mauve-auto,catppuccin-red-auto,catppuccin-maroon-auto,catppuccin-peach-auto,catppuccin-yellow-auto,catppuccin-green-auto,catppuccin-teal-auto,catppuccin-sky-auto,catppuccin-sapphire-auto,catppuccin-blue-auto,catppuccin-lavender-auto,forgejo-auto";
        };
        "ui.meta" = {
          AUTHOR = sysadmin.username;
          DESCRIPTION = "${sysadmin.username}'s selfhosted instance of forgejo";
        };
        other = {
          SHOW_FOOTER_TEMPLATE_LOAD_TIME = false;
          SHOW_FOOTER_POWERED_BY = false;
          SHOW_FOOTER_VERSION = false;
        };
      };
    };
    modules.security.sops.secrets = {
      forgejo-runner-registration-token.path = "/var/secrets/forgejo-runner-registration-token";
      # 40 hex characters; the docker runner's uuid below is its first 16 as ascii
      forgejo-runner-docker-secret.owner = "forgejo";
    };

    # registering is idempotent, so forgejo (re)registers the docker runner every start. it's
    # scoped to the sysadmin's repos
    systemd.services.forgejo.serviceConfig.ExecStartPost =
      lib.singleton "${lib.getExe config.services.forgejo.package} forgejo-cli actions register --name docker --scope c --secret-file ${config.sops.secrets.forgejo-runner-docker-secret.path}";

    # the runners give up when forgejo's mid-restart
    systemd.services.forgejo-runner-forgejo.after = [ "forgejo.service" ];
    systemd.services.forgejo-runner-docker = {
      requires = [ "ci-docker.service" ];
      after = [
        "forgejo.service"
        "ci-docker.service"
      ];
      # the rootless daemon's socket is ci-docker's alone, and the host's docker group no business
      serviceConfig = {
        DynamicUser = lib.mkForce false;
        User = "ci-docker";
        Group = "ci-docker";
        SupplementaryGroups = lib.mkForce [ ];
      };
    };

    # a rootless docker for the docker runner: its jobs hold the socket, so escaping one lands
    # as ci-docker rather than root, and the isolated slice keeps it off the lan and the box
    users.users.ci-docker = {
      isSystemUser = true;
      group = "ci-docker";
      home = "/var/lib/ci-docker";
      subUidRanges = lib.singleton {
        startUid = 200000;
        count = 65536;
      };
      subGidRanges = lib.singleton {
        startGid = 200000;
        count = 65536;
      };
    };
    users.groups.ci-docker = { };
    # the runner's state predates it running as ci-docker
    systemd.tmpfiles.rules = lib.singleton "Z /var/lib/forgejo-runner/docker - ci-docker ci-docker -";
    systemd.services.ci-docker = {
      description = "Rootless Docker for CI";
      wantedBy = [ "multi-user.target" ];
      wants = [ "network-online.target" ];
      after = [ "network-online.target" ];
      # newuidmap and newgidmap
      path = [ "/run/wrappers" ];
      environment = {
        HOME = "/var/lib/ci-docker";
        XDG_RUNTIME_DIR = "/run/ci-docker";
      };
      serviceConfig = {
        Type = "notify";
        NotifyAccess = "all";
        Delegate = true;
        KillMode = "mixed";
        User = "ci-docker";
        Group = "ci-docker";
        StateDirectory = "ci-docker";
        RuntimeDirectory = "ci-docker";
        RuntimeDirectoryMode = "0700";
        # the systemd driver wants a user session, which ci-docker hasn't got
        ExecStart = "${pkgs.docker}/bin/dockerd-rootless --exec-opt native.cgroupdriver=cgroupfs";
        Restart = "always";
        RestartSec = 2;
        LimitNOFILE = "infinity";
        LimitNPROC = "infinity";
      };
    };
    modules.security.isolate = [
      "ci-docker"
      "forgejo-runner-docker"
    ];

    virtualisation.docker.enable = true;
    networking.firewall = {
      interfaces = lib.genAttrs [ "docker0" "br-+" ] (_: {
        allowedTCPPorts = lib.singleton cachePort;
      });
      # jobs get the internet and tailscale's dns, not the lan, the tailnet or other containers.
      # docker jumps to DOCKER-USER ahead of its own accepts, and leaves what's in it alone
      extraCommands = ''
        iptables -N DOCKER-USER 2>/dev/null || true
        iptables -D DOCKER-USER -j nixos-docker 2>/dev/null || true
        iptables -F nixos-docker 2>/dev/null || iptables -N nixos-docker
        iptables -A nixos-docker -m conntrack --ctstate ESTABLISHED,RELATED -j RETURN
        iptables -A nixos-docker -m physdev --physdev-is-bridged -j RETURN
        iptables -A nixos-docker -d 100.100.100.100 -p udp --dport 53 -j RETURN
        iptables -A nixos-docker -d 100.100.100.100 -p tcp --dport 53 -j RETURN
        iptables -A nixos-docker -d 10.0.0.0/8,172.16.0.0/12,192.168.0.0/16,100.64.0.0/10,169.254.0.0/16 -j REJECT
        iptables -I DOCKER-USER -j nixos-docker
      '';
      extraStopCommands = ''
        iptables -D DOCKER-USER -j nixos-docker 2>/dev/null || true
      '';
    };

    services.forgejo-runner =
      let
        server = "https://${cfg.subdomain}.${flakeSettings.domains.primary}";
      in
      {
        package = pkgs.forgejo-runner;
        instances.forgejo = {
          enable = true;
          secrets.server.connections.default.token_url =
            config.modules.security.sops.secrets.forgejo-runner-registration-token.path;
          settings = {
            server.connections.default = {
              url = server;
              inherit (cfg.runner) uuid;
            };
            # no docker socket in the jobs: with one, any job, or any action it pulls in, is root
            # here. each job still gets a docker network of its own
            container.docker_host = "-";
            # a fixed port, so the firewall can let the job networks reach the cache and nothing else
            cache.port = cachePort;
            runner = {
              capacity = 5;
              labels = [
                "ubuntu-latest:docker://william/action-runners:ubuntu-24.04"
                "ubuntu-24.04:docker://william/action-runners:ubuntu-24.04"
                "ubuntu-22.04:docker://william/action-runners:ubuntu-22.04"
                "nixos-latest:docker://nixos/nix"
              ];
            };
          };
        };
        # for workflows that build images: `runs-on: docker` gets ci-docker's socket
        instances.docker = {
          enable = true;
          secrets.server.connections.default.token_url =
            config.modules.security.sops.secrets.forgejo-runner-docker-secret.path;
          settings = {
            server.connections.default = {
              url = server;
              uuid = "32333233-3363-6230-3633-393136303061";
            };
            container.docker_host = "unix:///run/ci-docker/docker.sock";
            cache.enabled = false;
            runner = {
              capacity = 1;
              labels = lib.singleton "docker:docker://william/action-runners:ubuntu-24.04";
            };
          };
        };
      };
    systemd.services.forgejo.preStart =
      let
        catppuccinTheme = pkgs.fetchzip {
          url = "https://github.com/catppuccin/gitea/releases/download/v1.0.2/catppuccin-gitea.tar.gz";
          sha256 = "sha256-rZHLORwLUfIFcB6K9yhrzr+UwdPNQVSadsw6rg8Q7gs=";
          stripRoot = false;
        };
      in
      lib.mkAfter ''
        rm -rf ${config.services.forgejo.stateDir}/custom/public/assets
        mkdir -p ${config.services.forgejo.stateDir}/custom/public/assets/css
        cp -r --no-preserve=mode,ownership ${catppuccinTheme}/* ${config.services.forgejo.stateDir}/custom/public/assets/css
        cp -r --no-preserve=mode,ownership ${inputs.rose-pine-forgejo}/dist/* ${config.services.forgejo.stateDir}/custom/public/assets/css
        mkdir -p ${config.services.forgejo.stateDir}/custom/public/assets/img
        cp -r --no-preserve=mode,ownership ${./public/assets/img}/* ${config.services.forgejo.stateDir}/custom/public/assets/img
      '';
  };
}
