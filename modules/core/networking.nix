{
  pkgs,
  config,
  host,
  lib,
  options,
  inputs,
  ...
}:
let
  inherit (lib)
    mkDefault
    mkEnableOption
    mkOption
    types
    concatMapStrings
    ;
  cfg = config.modules.core.networking;
  lanSources = {
    iptables = "127.0.0.0/8,10.0.0.0/8,172.16.0.0/12,192.168.0.0/16,100.64.0.0/10";
    ip6tables = "::1/128,fe80::/10,fc00::/7";
  };
  # inserted ahead of nixos' own accept rules, so it applies whatever opened the port. -I puts
  # each rule on top, so the accepts land above the refuse; iptables can't negate a source list
  refuseOutsiders =
    proto: port:
    concatMapStrings (cmd: ''
      ${cmd} -I nixos-fw -p ${proto} --dport ${toString port} -j nixos-fw-refuse
      ${cmd} -I nixos-fw -p ${proto} --dport ${toString port} -s ${lanSources.${cmd}} -j nixos-fw-accept
    '') (lib.attrNames lanSources);
  portsOption =
    proto:
    mkOption {
      type = types.listOf types.port;
      default = [ ];
      example = [ 22 ];
      description = "${proto} ports that only private addresses (LAN, tailnet, containers, loopback) may reach, even when a module opens them to everyone. Matters for IPv6, where the host has a public address.";
    };
in
{
  imports = [ inputs.stevenBlackHosts.nixosModule ];
  options.modules.core.networking = {
    enable = mkEnableOption "networking";
    lanOnlyPorts = {
      tcp = portsOption "TCP";
      udp = portsOption "UDP";
    };
  };

  config = lib.mkIf cfg.enable {
    # loaded before the firewall starts, so iptables never asks for one mid-boot: on 7.3 that
    # deadlocked against udev and hung boot with the network down
    boot.kernelModules = [
      "nf_tables"
      "nft_compat"
      "nft_chain_nat"
      "nf_nat"
      "nf_conntrack"
      "nf_reject_ipv4"
      "nf_reject_ipv6"
      "xt_conntrack"
      "xt_tcpudp"
      "xt_pkttype"
      "xt_addrtype"
      "xt_comment"
      "xt_nat"
      "xt_MASQUERADE"
      "xt_LOG"
      "ipt_REJECT"
      "ip6t_REJECT"
      "ipt_rpfilter"
      "ip6t_rpfilter"
    ];
    # resolvconf restarts nscd whenever resolv.conf changes, which can happen a handful of times a
    # second while the network comes up. once the start limit trips nscd stays dead, and with it
    # every lookup of a dynamic user, so postgres refuses zipline and miniflux
    systemd.services.nscd.startLimitIntervalSec = 0;
    networking = {
      networkmanager.enable = true;
      hostName = host;
      nameservers = mkDefault [ "1.1.1.1" ];
      timeServers = options.networking.timeServers.default ++ [ "pool.ntp.org" ];
      stevenBlackHosts = {
        enableIPv6 = true;
        blockFakenews = true;
        blockGambling = true;
        blockPorn = true;
      };
      firewall = {
        enable = true;
        # containers only need dns from the host: aardvark-dns, on 1153 when technitium holds 53.
        # a compromised container shouldn't reach every service on the host
        interfaces."podman+" =
          let
            dns = [
              53
              1153
            ];
          in
          {
            allowedTCPPorts = dns;
            allowedUDPPorts = dns;
          };
        extraCommands =
          concatMapStrings (refuseOutsiders "tcp") cfg.lanOnlyPorts.tcp
          + concatMapStrings (refuseOutsiders "udp") cfg.lanOnlyPorts.udp;
      };
    };

    environment.systemPackages = with pkgs; [
      traceroute
      speedtest-cli
      networkmanagerapplet
      ncftp
      dig
      xh
      whois
    ];
  };
}
