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
  runnerUnit = name: {
    requires = [ "ci-docker.service" ];
    # what the runner itself talks to; container.docker_host is what jobs get
    environment.DOCKER_HOST = "unix:///run/ci-docker/docker.sock";
    after = [
      "forgejo.service"
      "ci-docker.service"
    ];
    serviceConfig = {
      DynamicUser = lib.mkForce false;
      User = "ci-docker";
      Group = "ci-docker";
      SupplementaryGroups = lib.mkForce [ ];
      # their state predates them running as ci-docker, and systemd won't hand it over
      ExecStartPre = "+${pkgs.coreutils}/bin/chown -R ci-docker:ci-docker %S/forgejo-runner/${name}";
    };
  };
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

    # both runners drive ci-docker's rootless daemon, so a job that escapes its container lands
    # as ci-docker rather than root. they give up when forgejo's mid-restart, hence the order
    systemd.services.forgejo-runner-forgejo = runnerUnit "forgejo";
    systemd.services.forgejo-runner-docker = runnerUnit "docker";

    # the isolated slice keeps the daemon, and so every job, off the lan and the box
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
      "forgejo-runner-forgejo"
      "forgejo-runner-docker"
    ];

    services.forgejo-runner =
      let
        server = "https://${cfg.subdomain}.${flakeSettings.domains.primary}";
      in
      {
        package = pkgs.forgejo-runner;
        instances.forgejo = {
          enable = true;
          runtimes = {
            docker = true;
            podman = false;
          };
          secrets.server.connections.default.token_url =
            config.modules.security.sops.secrets.forgejo-runner-registration-token.path;
          settings = {
            server.connections.default = {
              url = server;
              inherit (cfg.runner) uuid;
            };
            # no docker socket in the jobs, so they can't touch each other or start containers
            container.docker_host = "-";
            # the cache would listen on the host, which isolated jobs can't reach
            cache.enabled = false;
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
          runtimes = {
            docker = true;
            podman = false;
          };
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
