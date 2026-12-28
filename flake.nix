{
  description = "orangc's NixOS flake";
  inputs = {
    # unstable nixpkgs
    nixpkgs.url = "github:nixos/nixpkgs/nixos-unstable";
    nixpkgs-small.url = "github:NixOS/nixpkgs/nixos-unstable-small"; # moves faster, has less packages

    # when raf writes documentation for hjem, we'll be switching from home-manager to hjem
    home-manager = {
      url = "github:nix-community/home-manager/master";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    # unstable Hyprland
    hyprland.url = "github:hyprwm/Hyprland";

    # i don't know if i still want to be using stylix but we'll stick with it
    stylix.url = "github:danth/stylix";

    # ferris says hi!
    rust-overlay = {
      url = "github:oxalica/rust-overlay";
      inputs.nixpkgs.follows = "nixpkgs-small";
    };

    # quickshillin' it
    quickshell.url = "git+https://git.outfoxxed.me/quickshell/quickshell";

    # fancy nixy neovim
    nvf = {
      url = "github:notashelf/nvf";
      inputs.nixpkgs.follows = "nixpkgs-small";
    };

    # secrets management
    sops-nix = {
      url = "github:Mic92/sops-nix";
      inputs.nixpkgs.follows = "nixpkgs-small";
    };

    # for modules.services.gaming.minecraft
    nix-minecraft = {
      url = "github:infinidoge/nix-minecraft";
      inputs.nixpkgs.follows = "nixpkgs-small";
    };

    # walker (we be walkin') written by a bald man
    walker.url = "github:abenz1267/walker";

    # for hoyoverse games like genshin and honkai
    aagl.url = "github:ezKEa/aagl-gtk-on-nix";

    # for blocking gambling websites, porn, etc
    stevenBlackHosts = {
      url = "github:StevenBlack/hosts";
      inputs.nixpkgs.follows = "nixpkgs-small";
    };

    # hjem is a rafware alternative to home-mananager
    hjem = {
      url = "github:feel-co/hjem";
      inputs.nixpkgs.follows = "nixpkgs-small";
    };

    hjem-rum = {
      url = "github:snugnug/hjem-rum";
      inputs.nixpkgs.follows = "nixpkgs-small";
      inputs.hjem.follows = "hjem";
    };

    # copyparty is a file server that is awesome
    copyparty = {
      url = "github:9001/copyparty";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    # rosé pine for copyparty, pinned to a tag
    copyparty-rosepine = {
      url = "git+https://git.orangc.net/c/copyparty-theme?ref=refs/tags/v0.2.0";
      inputs.copyparty.follows = "copyparty";
    };

    # so nix-index, nix-locate, and comma can work
    nix-index-database = {
      url = "github:nix-community/nix-index-database";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    # all in one solution to a media server. for jellyfin, the *arr stack, et cetera
    nixflix = {
      url = "github:kiriwalawren/nixflix";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    # for declarative DNS
    # why my fork? it supports cloudflare proxying
    dns-nix = {
      url = "git+https://git.orangc.net/c/dns.nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    # documentation generator. peak rafware
    # temporary-bypass: 2.10.2's zstd-sys needs pkg-config, which its package lacks, and no cache has
    # a fixed build; drop once github:feel-co/ndg's ndg builds on its own
    ndg.url = "github:feel-co/ndg/3a350bcc44269b18e0dd078ea385e56d43fff4f2";

    # an extremely handsome and charming man is the maintainer of this cute little bot
    # hint: it's me, i'm the handsome man
    takina = {
      url = "git+https://git.orangc.net/c/takina?ref=master";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    auceptin = {
      url = "git+https://git.orangc.net/c/auceptin?ref=master";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    # no nixpkgs.follows, for the same reason as webpagc below
    patchu.url = "git+https://git.orangc.net/c/patchu?ref=master";

    # webpagc
    # no nixpkgs.follows: the site's pnpm deps hash depends on its own pinned nixpkgs
    webpagc.url = "git+https://git.orangc.net/c/webpage";

    # bro just keeps on yapping 🥀🥀
    notes-webpage = {
      url = "git+https://git.orangc.net/c/notes";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    noctalia = {
      url = "github:noctalia-dev/noctalia-shell";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    # the desktop shell, by yours truly
    perucia = {
      url = "git+https://git.orangc.net/c/perucia";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    # prayer time notifications
    # a webring for horzes
    horsering = {
      url = "git+https://git.orangc.net/c/horsering";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    # rosé pine themes for forgejo
    rose-pine-forgejo = {
      url = "git+https://git.orangc.net/c/rose-pine-forgejo";
      flake = false;
    };

    # myanimelist and book lists
    digitan = {
      url = "git+https://git.orangc.net/c/digitan";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  outputs =
    inputs@{
      nixpkgs,
      home-manager,
      ...
    }:
    let
      system = "x86_64-linux";
      pkgs = nixpkgs.legacyPackages.${system};
      flakeSettings = {
        username = "orangc";
        domains = {
          primary = "orangc.net";
          secondary = "orang.ci";
          email = "orangc.net";
          tailnet = "cormorant-emperor.ts.net";
        };
      };

      lib = nixpkgs.lib.extend (
        final: _prev: {
          my = import ./lib {
            lib = final;
            inherit flakeSettings;
          };
        }
      );

      myPkgs = import ./pkgs {
        inherit
          inputs
          pkgs
          lib
          system
          flakeSettings
          ;
      };

      exports = import ./lib/exportModules.nix {
        inherit lib inputs flakeSettings;
        mkMyLib =
          lib': flakeSettings':
          import ./lib {
            lib = lib';
            flakeSettings = flakeSettings';
          };
      };

      hosts = builtins.filter (host: (builtins.readDir ./hosts).${host} == "directory") (
        builtins.attrNames (builtins.readDir ./hosts)
      );

      mkNixosSystem =
        host:
        let
          users = import ./hosts/${host}/users.nix;
          # the user that owns the flake checkout, runs syncthing, administers services and so on
          sysadmin =
            lib.findFirst (user: user.sysadmin or false)
              (throw "hosts/${host}/users.nix: mark one user with `sysadmin = true;`")
              (builtins.attrValues users);
        in
        lib.nixosSystem {
          specialArgs = {
            inherit
              inputs
              system
              host
              flakeSettings
              users
              sysadmin
              ;
          };
          modules = [
            ./hosts/${host}/config.nix
            home-manager.nixosModules.home-manager
            # hjem.nixosModules.default
            {
              home-manager = {
                extraSpecialArgs = {
                  inherit
                    inputs
                    system
                    host
                    flakeSettings
                    users
                    sysadmin
                    ;
                };
                useUserPackages = true;
                backupFileExtension = "backup";
                # each user's homes/USERNAME.nix is imported by modules/core/users.nix
              };
            }
          ];
        };
    in
    {
      inherit lib;
      inherit (exports) nixosModules homeModules;
      packages.${system} = myPkgs;
      formatter.${system} = pkgs.nixfmt-tree;
      nixosConfigurations = lib.genAttrs hosts mkNixosSystem;
    };
}
