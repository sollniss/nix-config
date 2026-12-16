{
  inputs,
  pkgs,
  config,
  globals,
  lib,
  ...
}:
let
  nixosModules = with inputs.self.modules.nixos; [
    core
    base
    hosted.ssh
    hosted.dnscrypt
    hosted.dynv6
    hosted.dhcp
    hosted.slaac
    hosted.wireguard
    hosted.sogo
    hosted.immich
    hosted.navidrome
    hosted.stump
    hosted.feishin
    hosted.nas
    hosted.syncthing
    hosted.landing
  ];

  sandbox = inputs.self.lib.sandbox.base;

  # Where the nightly database dumps go: a Syncthing folder (see ./default.nix).
  dumpDir = config.prefs.hosted.sync.folders.postgres-dumps;
in
{
  imports = nixosModules;

  system.stateVersion = "25.05";

  environment.etc."machine-id".text = "aebfd9ebc40f42ce9b30b54981e9d88e\n";

  #environment.systemPackages = with pkgs; [
  #  libraspberrypi
  #  raspberrypi-eeprom
  #];

  # Daily read-only snapshots of the NAS pool: 14 dailies plus 4 weeklies.
  # A deletion on the share - a client over SMB, Immich emptying its trash -
  # only becomes permanent once the last snapshot holding the file is pruned;
  # until then restoring is a plain cp out of /mnt/pool/snapshots. Snapshots
  # are copy-on-write and the share is append-mostly, so they cost next to
  # nothing. They live on the same disk, though: this protects against
  # deletion, not against the SSD failing.
  #
  # The upstream services.btrbk module insists on sudo or doas (it runs btrbk
  # as its own user and escalates for the btrfs calls), and sudo is disabled
  # on this host on purpose, so this is the same btrbk driven by a plain root
  # oneshot instead.
  systemd.services.btrbk-nas = {
    description = "Snapshot the NAS pool";
    # Without the pool mounted there is nothing to snapshot, so fail fast
    # instead of looking at an empty mountpoint on the SD card.
    unitConfig.RequiresMountsFor = [ "/mnt/pool" ];
    path = [ pkgs.btrfs-progs ];
    serviceConfig = sandbox // {
      Type = "oneshot";

      ExecStartPre = "${pkgs.coreutils}/bin/install -d -m 0700 -o root -g root /mnt/pool/snapshots";

      ExecStart = "${pkgs.btrbk}/bin/btrbk -c ${pkgs.writeText "btrbk-nas.conf" ''
        # Skip the snapshot when nothing changed since the last one.
        snapshot_create onchange
        # Timestamped names so a catch-up run on the same day cannot collide.
        timestamp_format long
        snapshot_preserve_min latest
        snapshot_preserve 14d 4w

        volume /mnt/pool
          snapshot_dir snapshots
          subvolume nas
      ''} run";

      # Snapshotting needs root and CAP_SYS_ADMIN, so the sandbox can only
      # fence in everything else: no network, nothing writable but the pool.
      PrivateNetwork = true;
      ReadWritePaths = [ "/mnt/pool" ];
      IOSchedulingClass = "idle";

      # Of root's capabilities, keep what the btrfs ioctls check (SYS_ADMIN
      # for listing and deleting subvolumes, FOWNER for snapshotting one it
      # does not own), plain root file access, and the chown of the install
      # above. No module loading, ptrace, raw I/O or network admin.
      CapabilityBoundingSet = [
        "CAP_SYS_ADMIN"
        "CAP_FOWNER"
        "CAP_DAC_OVERRIDE"
        "CAP_DAC_READ_SEARCH"
        "CAP_CHOWN"
      ];
      # PrivateDevices stays off: btrfs-progs may look at the block devices.
      # ProtectClock has to follow, as it implies DeviceAllow=char-rtc, and
      # any DeviceAllow turns /dev into an allow-list of just that. The clock
      # is out of reach regardless, with no CAP_SYS_TIME in the bounding set.
      PrivateDevices = false;
      ProtectClock = false;
      # Not the baseline's narrower filter: which calls btrfs-progs makes
      # beyond its ioctls is unconfirmed.
      SystemCallFilter = [ "@system-service" ];
    };
  };
  systemd.timers.btrbk-nas = {
    wantedBy = [ "timers.target" ];
    timerConfig = {
      OnCalendar = "daily";
      # Take the missed snapshot on the next boot if the pi was off at midnight.
      Persistent = true;
    };
  };

  # Nightly dump of the whole PostgreSQL cluster: SOGo's calendars and Immich's
  # albums and metadata, none of which exist anywhere but in the database.
  # The cluster sits on the one SSD, and the snapshots above neither cover its
  # subvolume nor would outlive the disk. The dumps land in a Syncthing folder
  # the desktop keeps a receive-only replica of, so they are off this host
  # within minutes. The last seven are kept, so a mistake has a week to be
  # noticed before every copy carries it.
  #
  # Restore into an empty cluster, as the postgres user:
  #   zstd -dc postgres-YYYY-MM-DD.sql.zst | psql -d postgres
  systemd.services.postgres-dump = {
    description = "Dump all PostgreSQL databases";
    after = [ "postgresql.service" ];
    requires = [ "postgresql.service" ];
    # Without the pool mounted, fail instead of dumping onto the SD card.
    unitConfig.RequiresMountsFor = [ dumpDir ];
    path = [
      config.services.postgresql.package
      pkgs.zstd
    ];
    serviceConfig = sandbox // {
      Type = "oneshot";

      # postgres for the peer-authenticated superuser connection the dump
      # needs, in Syncthing's group to get into the folder (2770, as every
      # Syncthing folder here).
      User = "postgres";
      Group = config.services.syncthing.group;

      # Only the unix socket.
      PrivateNetwork = true;
      ReadWritePaths = [ dumpDir ];
      IOSchedulingClass = "idle";
    };
    script = ''
      set -euo pipefail
      cd ${lib.escapeShellArg dumpDir}

      out="postgres-$(date +%F).sql.zst"
      trap 'rm -f "$out.tmp"' EXIT

      # Under a temporary name first, so a dump that fails halfway never
      # stands in for a complete one.
      pg_dumpall --clean --if-exists | zstd -q > "$out.tmp"
      mv -f "$out.tmp" "$out"

      # Keep the seven newest. By name rather than by age, so a week of
      # failed runs does not prune the last good dump.
      ls -1 postgres-*.sql.zst | head -n -7 | xargs -r rm -f --
    '';
  };
  systemd.timers.postgres-dump = {
    wantedBy = [ "timers.target" ];
    timerConfig = {
      # After Immich's own nightly jobs (02:00).
      OnCalendar = "*-*-* 03:00:00";
      Persistent = true;
    };
  };

  # The dumps hold every calendar entry and Immich's whole database, and the
  # folder's group is shared with the other services reading the NAS (Immich,
  # Navidrome, Stump). A default ACL keeps the group out of the files and lets
  # in the one user that has to read them, Syncthing's. With a default ACL the
  # creating process's umask no longer applies; these entries decide alone.
  systemd.tmpfiles.settings.postgres-dump.${dumpDir}."a+".argument = lib.concatStringsSep "," [
    "d:user::rwx"
    "d:user:${config.services.syncthing.user}:r--"
    "d:group::---"
    "d:other::---"
  ];

  # We run our own DNS with dnscrypt-proxy.
  services.resolved.enable = lib.mkForce false;

  # Use NTP server IPs directly to break the chicken-and-egg problem:
  # Pi has no hardware clock → boots with wrong time → DNSSEC fails →
  # DNS is broken → NTP can't resolve time servers → stuck.
  networking.timeServers = [
    "162.159.200.1" # time.cloudflare.com
    "162.159.200.123" # time.cloudflare.com
  ];

  # Disable sudo, we can only get root by ssh.
  security.sudo.enable = false;
  users.users.root = {
    hashedPassword = "!"; # Lock account.
    openssh.authorizedKeys.keys = [
      globals.network.hosts.nixos.userPubKey
    ];
  };

  # Minimize SD card writes by keeping logs in memory only.
  services.journald.settings.Journal = {
    Storage = "volatile";
    RuntimeMaxUse = "32M";
  };

  boot.kernel.sysctl = {
    # Suppress all but error-level kernel messages from being logged.
    "kernel.printk" = "3 3 3 3";

    # Yama: only CAP_SYS_PTRACE (root over ssh) may ptrace another process or
    # read its memory. A compromised service account can no longer attach to
    # its own sibling processes, say to lift the Immich API key out of a
    # running curl. There are no interactive users here to debug their own.
    "kernel.yama.ptrace_scope" = 2;

    # io_uring has been a steady source of kernel privilege escalations, and
    # nothing here uses it: Postgres defaults to io_method=worker, libuv's
    # io_uring path is off by default, Samba has no vfs_io_uring configured.
    # Callers get EPERM and fall back to plain syscalls.
    "kernel.io_uring_disabled" = 2;
  };

  # Only root may talk to the nix daemon. Deploys come in as root, and none of
  # the service accounts (immich, nas, sogo, ...) has any business building.
  nix.settings.allowed-users = [ "root" ];
}
