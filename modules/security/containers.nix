{ config, lib, ... }:
let
  inherit (lib) mkDefault mkOption types;
  containers = config.virtualisation.oci-containers.containers;
  podman = lib.getExe config.virtualisation.podman.package;
  networks = lib.unique (lib.concatMap (c: c.networks) (lib.attrValues containers));
  private = "10.0.0.0/8,172.16.0.0/12,192.168.0.0/16,100.64.0.0/10,169.254.0.0/16";
in
{
  # defaults for every oci container, on top of what each module sets
  options.virtualisation.oci-containers.containers = mkOption {
    type = types.attrsOf (
      types.submodule (
        { name, ... }:
        {
          # a stale :latest image is how umami was broken into
          pull = mkDefault "newer";
          # a container adds back the capabilities it can't start without
          extraOptions = [
            "--security-opt=no-new-privileges"
            "--cap-drop=all"
          ];
          # a network of its own, so containers can't reach one another unless they share one
          networks = mkDefault [ name ];
        }
      )
    );
  };

  # the uid range --userns=auto hands out, one slice per container, so a container's root
  # isn't the host's root
  config = lib.mkIf (containers != { }) {
    # what the rules below need, loaded ahead of the firewall (see core/networking)
    boot.kernelModules = [
      "br_netfilter"
      "xt_physdev"
    ];
    users.users.containers = {
      isSystemUser = true;
      group = "containers";
      subUidRanges = lib.singleton {
        startUid = 2147483647;
        count = 2147483648;
      };
      subGidRanges = lib.singleton {
        startGid = 2147483647;
        count = 2147483648;
      };
    };
    users.groups.containers = { };

    systemd.services = lib.mkMerge (
      map (network: {
        "podman-network-${network}" = {
          description = "Podman network ${network}";
          wantedBy = [ "multi-user.target" ];
          serviceConfig = {
            Type = "oneshot";
            RemainAfterExit = true;
          };
          script = "${podman} network exists ${network} || ${podman} network create ${network}";
        };
      }) networks
      ++ lib.mapAttrsToList (name: c: {
        "podman-${name}" = rec {
          requires = map (network: "podman-network-${network}.service") c.networks;
          after = requires;
        };
      }) containers
    );

    # technitium holds 0.0.0.0:53, so aardvark-dns can't bind a network's gateway on 53 when it
    # loses the race at boot. netavark forwards the containers' dns queries to this port instead
    virtualisation.containers.containersConf.settings.network.dns_bind_port = 1153;

    # containers get the internet, not the lan, the tailnet or each other's networks. the host
    # itself only answers them on dns, see core/networking
    networking.firewall.extraCommands = ''
      iptables -D FORWARD -i podman+ -j nixos-containers 2>/dev/null || true
      iptables -F nixos-containers 2>/dev/null || iptables -N nixos-containers
      iptables -A nixos-containers -m conntrack --ctstate ESTABLISHED,RELATED -j RETURN
      # docker's br_netfilter sends traffic within a bridge through here too; neighbours on one
      # network may talk
      iptables -A nixos-containers -m physdev --physdev-is-bridged -j RETURN
      iptables -A nixos-containers -d ${private} -j REJECT
      iptables -I FORWARD -i podman+ -j nixos-containers
    '';
    networking.firewall.extraStopCommands = ''
      iptables -D FORWARD -i podman+ -j nixos-containers 2>/dev/null || true
    '';
  };
}
