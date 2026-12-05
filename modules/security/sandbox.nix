{ config, lib, ... }:
let
  inherit (lib) mkOption types;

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

  config.systemd.services = lib.mapAttrs (_: extra: {
    serviceConfig = lib.mapAttrs (_: lib.mkOverride 90) (baseline // extra);
  }) config.modules.security.sandbox;
}
