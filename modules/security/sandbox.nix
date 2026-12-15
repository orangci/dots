{ config, lib, ... }:
let
  inherit (lib) mkOption types;
  cfg = config.modules.security;

  # new connections out of the isolated slice may go to the internet and to tailscale's dns,
  # nowhere else: not to loopback (or any of the host's own addresses, which route over lo),
  # the lan or the tailnet. replies to connections coming in, from caddy say, still pass
  isolationRules = cmd: dns: nets: ''
    ${cmd} -D OUTPUT -m cgroup --path isolated.slice -j nixos-isolated 2>/dev/null || true
    ${cmd} -F nixos-isolated 2>/dev/null || ${cmd} -N nixos-isolated
    ${cmd} -A nixos-isolated -m conntrack --ctstate ESTABLISHED,RELATED -j RETURN
    ${cmd} -A nixos-isolated -d ${dns} -p udp --dport 53 -j RETURN
    ${cmd} -A nixos-isolated -d ${dns} -p tcp --dport 53 -j RETURN
    ${cmd} -A nixos-isolated -o lo -j REJECT
    ${cmd} -A nixos-isolated -d ${nets} -j REJECT
    ${cmd} -I OUTPUT -m cgroup --path isolated.slice -j nixos-isolated
  '';

  # what every sandboxed unit gets. a module puts what its service can't live without in its
  # own entry, which replaces the matching key here
  baseline = {
    ProtectSystem = "strict";
    ProtectHome = true;
    PrivateTmp = true;
    PrivateDevices = true;
    NoNewPrivileges = true;
    CapabilityBoundingSet = "";
    AmbientCapabilities = "";
    ProtectKernelTunables = true;
    ProtectKernelModules = true;
    ProtectKernelLogs = true;
    ProtectControlGroups = true;
    ProtectClock = true;
    ProtectHostname = true;
    ProtectProc = "invisible";
    RestrictNamespaces = true;
    RestrictRealtime = true;
    RestrictSUIDSGID = true;
    LockPersonality = true;
    MemoryDenyWriteExecute = true;
    RemoveIPC = true;
    SystemCallArchitectures = "native";
    SystemCallFilter = [
      "@system-service"
      "~@privileged"
    ];
    SystemCallErrorNumber = "EPERM";
    RestrictAddressFamilies = [
      "AF_INET"
      "AF_INET6"
      "AF_UNIX"
    ];
  };
in
{
  options.modules.security.sandbox = mkOption {
    type = types.attrsOf (types.attrsOf types.anything);
    default = { };
    example = {
      kavita = {
        # .net compiles at runtime
        MemoryDenyWriteExecute = false;
      };
    };
    description = "Services to lock down with a shared sandbox baseline, each mapped to the `serviceConfig` settings it needs instead. These win over what the service's own module sets, so put every exception here rather than in `systemd.services.<name>.serviceConfig`.";
  };

  options.modules.security.isolate = mkOption {
    type = types.listOf types.str;
    default = [ ];
    example = [ "kavita" ];
    description = "Services that may not open connections to anything on the host, the LAN or the tailnet, only to the internet. Connections to them, from caddy and the like, still work. They run in `isolated.slice`, which the firewall matches on.";
  };

  config = {
    systemd.services = lib.mkMerge [
      (lib.mapAttrs (_: extra: {
        serviceConfig = lib.mapAttrs (_: lib.mkOverride 90) (baseline // extra);
      }) cfg.sandbox)
      (lib.genAttrs cfg.isolate (_: {
        # some upstream modules group their units in a slice of their own, immich among them
        serviceConfig.Slice = lib.mkForce "isolated.slice";
      }))
      # the cgroup match refuses a slice that doesn't exist yet. calling systemctl start from the
      # firewall script instead hung boot
      (lib.mkIf (cfg.isolate != [ ]) {
        firewall = {
          wants = [ "isolated.slice" ];
          after = [ "isolated.slice" ];
        };
      })
    ];
    # loaded ahead of the firewall (see core/networking)
    boot.kernelModules = lib.mkIf (cfg.isolate != [ ]) [ "xt_cgroup" ];
    systemd.slices.isolated = lib.mkIf (cfg.isolate != [ ]) {
      description = "Services kept off the host's other services";
    };

    networking.firewall = lib.mkIf (cfg.isolate != [ ]) {
      extraCommands =
        isolationRules "iptables" "100.100.100.100"
          "10.0.0.0/8,172.16.0.0/12,192.168.0.0/16,100.64.0.0/10,169.254.0.0/16"
        + isolationRules "ip6tables" "fd7a:115c:a1e0::53" "fc00::/7,fe80::/10";
      extraStopCommands = ''
        ip46tables -D OUTPUT -m cgroup --path isolated.slice -j nixos-isolated 2>/dev/null || true
      '';
    };
  };
}
