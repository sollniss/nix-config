# systemd sandbox presets for the small helper units the service modules and
# the hosts define (provisioning oneshots, sync timers, normalizers), and for
# tightening upstream units.
#
# Exported from the flake as lib.sandbox, which is how modules and hosts alike
# get at it. Units merge their own settings into a preset with //.
rec {
  # Baseline. No network: unix sockets only. A unit that talks over loopback
  # or beyond adds its address families back, along with the IPAddressAllow or
  # PrivateNetwork that fits it (or starts from `loopback` below).
  base = {
    # No capabilities, no way to gain any.
    CapabilityBoundingSet = "";
    NoNewPrivileges = true;
    RestrictSUIDSGID = true;

    # Filesystem: the whole system read-only, homes, devices and /tmp hidden.
    ProtectSystem = "strict";
    ProtectHome = true;
    PrivateDevices = true;
    PrivateTmp = true;
    UMask = "0077";

    # Kernel and host state.
    ProtectClock = true;
    ProtectControlGroups = true;
    ProtectHostname = true;
    ProtectKernelLogs = true;
    ProtectKernelModules = true;
    ProtectKernelTunables = true;

    # Only the unit's own processes in /proc, and none of the rest of it.
    ProtectProc = "invisible";
    ProcSubset = "pid";

    RestrictAddressFamilies = [ "AF_UNIX" ];
    RestrictNamespaces = true;
    RestrictRealtime = true;
    LockPersonality = true;
    MemoryDenyWriteExecute = true;

    # Native syscalls only: on aarch64 this closes the 32-bit compat table.
    SystemCallArchitectures = "native";
    # The lines apply in order, so a unit can append an allow-list line to take
    # a single group back (++ [ "@chown" ]) and keep the rest denied.
    SystemCallFilter = [
      "@system-service"
      "~@privileged @resources"
    ];
    # Fail a blocked syscall with EPERM instead of killing the unit.
    SystemCallErrorNumber = "EPERM";
  };

  # The baseline plus IPv4 loopback and nothing beyond it, for the units that
  # provision a service over its local HTTP API.
  loopback = base // {
    RestrictAddressFamilies = [
      "AF_INET"
      "AF_UNIX"
    ];
    IPAddressDeny = "any";
    IPAddressAllow = "localhost";
  };

  # Nothing executable outside the store, so nothing a service writes
  # (database, caches, /tmp) can ever be exec'd or mapped as code, whatever
  # the mount options. Not part of the baseline: merged on its own into
  # upstream units that carry their own sandbox.
  #
  # Two systemd quirks, both verified on systemd 262:
  # - / alone misses the private /tmp, /var/tmp and /dev/shm, which systemd
  #   mounts afresh after applying it, so they are listed explicitly.
  # - Under RootDirectory= these are host paths, not paths in the chroot: an
  #   unprefixed "/" or "/tmp" is silently a no-op. Such a unit passes its
  #   RootDirectory to noExecIn.
  noExec = noExecIn "";
  noExecIn = root: {
    NoExecPaths = [
      (if root == "" then "/" else root)
      "${root}/tmp"
      "${root}/var/tmp"
      "${root}/dev/shm"
    ];
    ExecPaths = [ "${root}/nix/store" ];
  };
}
