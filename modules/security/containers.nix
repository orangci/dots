{ config, lib, ... }:
let
  inherit (lib) mkDefault mkOption types;
  containers = config.virtualisation.oci-containers.containers;
in
{
  # defaults for every oci container, on top of what each module sets
  options.virtualisation.oci-containers.containers = mkOption {
    type = types.attrsOf (
      types.submodule {
        # a stale :latest image is how umami was broken into
        pull = mkDefault "newer";
        extraOptions = [ "--security-opt=no-new-privileges" ];
      }
    );
  };

  # the uid range --userns=auto hands out, one slice per container, so a container's root
  # isn't the host's root
  config = lib.mkIf (containers != { }) {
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
  };
}
