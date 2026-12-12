{
  inputs,
  config,
  globals,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.prefs.hosted.nas;
  network = globals.network;
  hostname = config.prefs.nixos.hostname;
  self = config.prefs.nixos.self;
  # This host's stable IPv6 address, once hosted/slaac.nix assigns it.
  inherit (config.prefs.nixos.addresses) ula;

  domain = config.prefs.hosted.nas.domain;
  smbPort = 445;
  nfsPort = 2049;

  user = "nas";
  group = "nas";
  passwordPath = config.prefs.secrets.sambaPassword;

  # The fixed uid and gid of the share's owner.
  inherit (globals.nas) id;

  # Samba allow list.
  hostsAllow = [
    "127.0.0.1"
    "::1"
  ]
  ++ network.cidrs4
  ++ network.cidrs6;

  # NFS clients, pinned by address.
  nfsClients = lib.pipe network.hosts [
    (lib.filterAttrs (name: h: name != hostname && h.platform != null))
    builtins.attrValues
  ];
  nfsAddrs4 = map (h: h.ip) nfsClients;
  nfsAddrs6 = builtins.filter (a: a != null) (map (h: h.ip6) nfsClients);
  nfsAddrs = nfsAddrs4 ++ nfsAddrs6;

  # The NFS allow list.
  exportOptions = builtins.concatStringsSep "," [
    "rw"
    "sync"
    "no_subtree_check"

    # The NFS equivalent of Samba's `force user`.
    "all_squash"
    "anonuid=${toString id}"
    "anongid=${toString id}"

    # Only a privileged source port may mount.
    "secure"

    # Pin the fs id, so filehandles survive a remount.
    "fsid=1"
  ];
  exports = builtins.concatStringsSep " " (map (a: "${a}(${exportOptions})") nfsAddrs);

  sandbox = inputs.self.lib.sandbox.base;
in
{
  options.prefs.hosted.nas.domain = lib.mkOption {
    type = lib.types.str;
    default = "nas.${globals.tld}";
    defaultText = lib.literalExpression ''"nas.''${globals.tld}"'';
    description = "Name the file share is served under.";
  };

  options.prefs.hosted.nas.path = lib.mkOption {
    type = lib.types.path;
    default = "/srv/nas";
    example = "/mnt/nas";
    description = ''
      Directory exported over both protocols. There is one account and one
      share, so everyone who can log in sees and edits the same files, all
      of them owned by the same user, whichever protocol wrote them. The
      default lives on the root filesystem.

      When this path is also a fileSystems entry, the share only comes up
      once that filesystem is mounted.
    '';
  };

  config = {
    # SMB, for Windows.
    services.samba = {
      enable = true;

      # NetBIOS name service is legacy.
      nmbd.enable = false;
      # Only ever used to join an Active Directory domain.
      winbindd.enable = false;
      # Never let a non-root user publish a share of their own.
      usershares.enable = false;

      # Would open 139/445 tcp and 137/138 udp to everyone.
      # We write the rules ourselves.
      openFirewall = false;

      settings = {
        global = {
          security = "user";
          "server role" = "standalone server";
          workgroup = "WORKGROUP";
          # Default is "Samba %v", which hands out the version to anyone asking.
          "server string" = "";

          # Listen on 445 only, and on nothing but loopback and the LAN.
          # NetBIOS is off, so port 139 never opens.
          "smb ports" = smbPort;
          "disable netbios" = "yes";
          "bind interfaces only" = "yes";

          # Addresses, not interface names. Named this way Samba binds every
          # address the interface happens to hold, and on a host with a
          # delegated IPv6 prefix that includes the ISP GUAs: smbd ends up
          # listening for SMB on a publicly routable address. The nftables
          # rules and `hosts deny` below both still reject anything arriving
          # there, but not listening at all beats listening behind two filters.
          #
          # Nothing is lost by dropping those: the resolver answers ${domain}
          # with an A record only (see the cloaking rule at the end of this
          # file), and no other name service on this host advertises the
          # machine, so no client ever finds an IPv6 address to try.
          #
          # The tunnel is deliberately not here. Named as an interface it never
          # worked anyway (Samba's enumeration skips wg0, which is
          # point-to-point and carries no broadcast address), so listing its
          # addresses would not restore the share to VPN peers, it would open
          # it to them for the first time. That is a change in what the host
          # offers, not hardening, so it should be its own decision.
          interfaces = [
            "127.0.0.1"
            "::1"
            self.ip
          ]
          # Only once hosted/slaac.nix gives this host its stable ULA; the GUAs
          # above are the only other IPv6 addresses it has, and they are the
          # ones being avoided.
          ++ lib.optional (ula != null) ula;
          "hosts allow" = hostsAllow;
          "hosts deny" = "ALL";

          # Force SMB 3.1.1 or newer.
          "server min protocol" = "SMB3_11";
          "client min protocol" = "SMB3_11";

          # The anti-relay and anti-tamper control.
          "server signing" = "required";

          # No session encryption.
          # Pi has no hardware encryption and we trust the LAN anyways.
          "smb encrypt" = "off";

          # No LANMAN, no NTLMv1.
          "ntlm auth" = "ntlmv2-only";

          # Nothing is anonymous, and a bad password is a failure rather than a
          # silent downgrade to a guest session.
          "guest ok" = "no";
          "map to guest" = "never";
          "restrict anonymous" = 2;
          "invalid users" = [ "root" ];

          # Clients may write whatever they like into the share, so give them no
          # way to reach out of it.
          "follow symlinks" = "no";
          "wide links" = "no";

          # No printers.
          "load printers" = "no";
          printing = "bsd";
          "printcap name" = "/dev/null";
          "disable spoolss" = "yes";

          # Log to the journal rather than to files under /var/log/samba.
          logging = "systemd";
          "log level" = 1;
        };

        share = {
          path = cfg.path;
          comment = "";
          browseable = "yes";
          "read only" = "no";
          "guest ok" = "no";
          "valid users" = [ user ];

          # One pool, one owner.
          "force user" = user;
          "force group" = group;
          "create mask" = "0660";
          "force create mode" = "0660";
          "directory mask" = "2770";
          "force directory mode" = "2770";
        };
      };
    };

    # Upstream ships smbd with no confinement whatsoever: no capability bound,
    # no filesystem protection, no syscall filter. It is the only daemon on this
    # host that runs as root and listens on a socket, so a bug in it is a
    # straight path to root (it setuids to the connecting user once per session,
    # which is why User=/DynamicUser= are not an option here).
    #
    # RestrictSUIDSGID must stay off (its default), for the same reason it does
    # in nas-normalize below: the share forces `directory mode 2770`, and that
    # setgid bit is exactly what the seccomp filter behind RestrictSUIDSGID
    # blocks. Turning it on breaks every directory created over SMB.
    systemd.services.samba-smbd.serviceConfig = {
      # Kept: bind 445, setuid/setgid into the session user, and the file
      # ownership and mode calls the share's force-user/force-mode settings
      # imply. Everything else goes: CAP_SYS_MODULE, CAP_SYS_PTRACE,
      # CAP_SYS_RAWIO, CAP_NET_ADMIN and CAP_MKNOD, so a compromised smbd can
      # no longer load a kernel module, attach to another process, or rewrite
      # the firewall.
      #
      # CAP_SYS_ADMIN is dropped too, which would matter if the share ever
      # stored NT ACLs: `vfs objects = acl_xattr` writes them to the
      # security.NTACL xattr, and that namespace needs it. No vfs objects are
      # configured, so nothing writes there today.
      CapabilityBoundingSet = [
        "CAP_AUDIT_WRITE"
        "CAP_CHOWN"
        "CAP_DAC_OVERRIDE"
        "CAP_DAC_READ_SEARCH"
        "CAP_FOWNER"
        "CAP_FSETID"
        "CAP_KILL"
        "CAP_NET_BIND_SERVICE"
        "CAP_SETGID"
        "CAP_SETUID"
        "CAP_SYS_RESOURCE"
      ];
      NoNewPrivileges = true;

      # Read-only everywhere but the pool and Samba's own state.
      ProtectSystem = "strict";
      ReadWritePaths = [
        cfg.path
        "/var/lib/samba"
        "/var/cache/samba"
        "/var/lock/samba"
        "/var/log/samba"
      ];
      RuntimeDirectory = "samba";
      RuntimeDirectoryMode = "0755";

      # ProtectHome would also hide the pool if someone pointed it at a home
      # directory, so only take it when the two cannot collide.
      ProtectHome = !(lib.hasPrefix "/home" (toString cfg.path));

      PrivateDevices = true;
      PrivateTmp = true;
      ProtectClock = true;
      ProtectControlGroups = true;
      ProtectHostname = true;
      ProtectKernelLogs = true;
      ProtectKernelModules = true;
      ProtectKernelTunables = true;
      RestrictNamespaces = true;
      RestrictRealtime = true;
      LockPersonality = true;

      # Only smbd's own processes in /proc.
      ProtectProc = "invisible";

      # Upstream sets this to "infinity". A core dump from a root daemon that
      # has just handled an authentication lands the passdb contents and live
      # session keys in a file on disk; there is no debugging story here that
      # justifies keeping them.
      LimitCORE = lib.mkForce 0;

      # AF_NETLINK is needed for the interface enumeration behind
      # `bind interfaces only`.
      RestrictAddressFamilies = [
        "AF_INET"
        "AF_INET6"
        "AF_NETLINK"
        "AF_UNIX"
      ];

      SystemCallArchitectures = "native";
      # @system-service already excludes @module, @mount, @raw-io, @reboot and
      # @swap, and still allows the @setuid and @chown calls smbd depends on.
      #
      # quotactl has to be added back by hand: it sits in @privileged, not in
      # @system-service, and smbd calls it whenever a client asks for quota
      # information (which Windows Explorer does on opening a share).
      SystemCallFilter = [
        "@system-service"
        "quotactl"
      ];
      # Fail blocked syscalls with EPERM instead of killing the process.
      SystemCallErrorNumber = "EPERM";
    };

    # services.samba installs this unconditionally.
    # It is a client-side tool for mounting someone else's share,
    # which we don't need.
    security.wrappers."mount.cifs".enable = lib.mkForce false;

    # NFS, for Linux.
    services.nfs = {
      server = {
        # No clients pinned means nothing to serve.
        enable = nfsAddrs != [ ];
        exports = ''
          ${cfg.path} ${exports}
        '';
      };

      # NFSv4 only.
      settings.nfsd = {
        vers2 = false;
        vers3 = false;
        vers4 = true;
        "vers4.0" = false;
        "vers4.1" = true;
        "vers4.2" = true;
        udp = false;
        tcp = true;

        # The LAN address only, for the same reason as Samba's `interfaces`
        # above: without this nfsd listens on every address the host holds.
        # The ULA only joins once a pinned client has an IPv6 address to come
        # from.
        host = builtins.concatStringsSep "," (
          [ self.ip ] ++ lib.optional (nfsAddrs6 != [ ] && ula != null) ula
        );
      };
    };

    # The rest of the NFSv3 machinery, which both upstream NFS modules switch
    # on regardless of the versions served: the portmapper (port 111), and the
    # lock status daemon with its reboot notifier. NFSv4 has a single fixed
    # port and does its locking in-protocol, so neither has a job here, and
    # both run as root. nfs-server.service only Wants= them, and registering
    # with the portmapper is optional for v4, so it starts without.
    services.rpcbind.enable = lib.mkForce false;
    systemd.services.rpc-statd.enable = false;
    systemd.services.rpc-statd-notify.enable = false;

    # Setup for account, directory, and firewall.

    # isSystemUser keeps the account out of the login uid range, the locked
    # password and nologin shell keep it from being an identity anywhere but in
    # Samba's own passdb, and it is not in wheel.
    users.groups.${group}.gid = id;
    users.users.${user} = {
      isSystemUser = true;
      uid = id;
      inherit group;
      description = "NAS share";
      home = cfg.path;
      createHome = false;
      shell = pkgs.shadow; # nologin
      hashedPassword = "!";
    };

    systemd.tmpfiles.settings.nas-share.${cfg.path}.d = {
      inherit user group;
      mode = "2770";
    };

    # The pool is single-owner: everything ${user}:${group}, directories 2770
    # (setgid + group-writable) and files 0660 — exactly what the Samba share
    # forces on anything written through it, so every group member (Immich for
    # its XMP sidecars, Navidrome) can read and write. Samba enforces that with
    # `force create mode`/`force directory mode`; NFS has no equivalent. Over NFS
    # `all_squash` fixes the owner to ${user}:${group}, but the mode is whatever
    # the client's umask leaves: a folder created over the share lands 2755 —
    # setgid inherited from its parent, but no group write — which locks the
    # group, and so Immich's sidecar writes, out of every new folder. This puts
    # the mode back on a timer, touching only the entries that are actually wrong
    # so it stays cheap even on a large tree.
    #
    # A default POSIX ACL cannot replace this: the NFS client's umask still
    # clamps the mode at creation, so new folders would come out group-unwritable
    # regardless.
    systemd.services.nas-normalize = {
      description = "Normalize ownership and permissions across the NAS pool";
      after = [ "local-fs.target" ];
      unitConfig.RequiresMountsFor = [ cfg.path ];
      path = [
        pkgs.findutils
        pkgs.coreutils
      ];
      serviceConfig = sandbox // {
        Type = "oneshot";

        # Runs as root: it has to chown and chmod files it does not own, and set
        # the setgid bit on directories whose group it is not a member of. Keep
        # only the four capabilities that needs — chown, chmod-as-non-owner, set
        # the setgid bit (FSETID), and traversal of the group-only pool
        # directories — and drop the rest.
        CapabilityBoundingSet = [
          "CAP_CHOWN"
          "CAP_DAC_READ_SEARCH"
          "CAP_FOWNER"
          "CAP_FSETID"
        ];
        ReadWritePaths = [ cfg.path ];
        # RestrictSUIDSGID must be off: it seccomp-blocks the `chmod 2770`
        # setgid on a directory that this service exists to do.
        RestrictSUIDSGID = false;
        # The baseline filter drops @privileged, which holds the chown calls:
        # take those back, and only those.
        SystemCallFilter = sandbox.SystemCallFilter ++ [ "@chown" ];
      };
      script = ''
        set -euo pipefail
        root=${lib.escapeShellArg cfg.path}

        # Skip symlinks throughout: never chmod a link's target, and the share
        # refuses to follow them anyway.
        find "$root" -mindepth 1 ! -type l \( ! -user ${user} -o ! -group ${group} \) \
          -exec chown -h ${user}:${group} {} +
        find "$root" -mindepth 1 -type d ! -perm 2770 -exec chmod 2770 {} +
        find "$root" -mindepth 1 -type f ! -perm 0660 -exec chmod 0660 {} +
      '';
    };

    systemd.timers.nas-normalize = {
      wantedBy = [ "timers.target" ];
      timerConfig = {
        # Shortly after boot, then every 15 minutes — the same cadence as
        # Immich's library scan, so freshly dropped folders are already correct
        # by the time it imports and lets you edit them. Persistent catches a run
        # missed while the host was off.
        OnBootSec = "2min";
        OnUnitActiveSec = "15min";
        Persistent = true;
      };
    };

    # Samba keeps its own password database, so the account above needs a Samba
    # password as well as a unix one.
    systemd.services.samba-account = {
      description = "Samba share account provisioning";
      wantedBy = [ "samba.target" ];
      before = [ "samba-smbd.service" ];
      requiredBy = [ "samba-smbd.service" ];
      after = [
        # smbpasswd maps the Samba account onto a unix uid, so the unix user has
        # to exist first. On the very first boot after enabling this, that is not
        # a given: userborn is what creates it.
        "userborn.service"
        # /var/lib/samba/private is a tmpfiles rule of the upstream module.
        "systemd-tmpfiles-setup.service"
      ];
      path = [
        config.services.samba.package # smbpasswd, pdbedit
        pkgs.coreutils
        pkgs.gnugrep
      ];
      serviceConfig = sandbox // {
        Type = "oneshot";
        RemainAfterExit = true;

        # Runs as root, but with no capabilities: it only reads a root-only
        # secret and writes the passdb, both of which root owns.
        ReadWritePaths = [
          "/var/lib/samba"
          "/var/cache/samba"
          "/var/lock/samba"
        ];
      };
      script = ''
        set -euo pipefail

        if [ ! -r ${lib.escapeShellArg passwordPath} ]; then
          echo "No Samba password at ${passwordPath}." >&2
          echo "Write one out of band, and make it long, random and unique:" >&2
          echo "  install -Dm0400 -o root -g root /dev/stdin ${passwordPath}" >&2
          exit 1
        fi

        password="$(head -n1 ${lib.escapeShellArg passwordPath})"

        # -a adds, plain sets; -s takes the password on stdin, twice, and as root
        # never asks for the old one. Either way the result is the same account
        # holding the password that is in the file right now.
        if pdbedit --list | grep -q "^${user}:"; then
          printf '%s\n%s\n' "$password" "$password" | smbpasswd -s ${user} >/dev/null
        else
          printf '%s\n%s\n' "$password" "$password" | smbpasswd -s -a ${user} >/dev/null
        fi

        smbpasswd -e ${user} >/dev/null
      '';
    };

    # Fail daemons if mount fails.
    systemd.services.samba-smbd.unitConfig.RequiresMountsFor = [ cfg.path ];
    systemd.services.nfs-server.unitConfig.RequiresMountsFor = [ cfg.path ];
    systemd.services.nfs-mountd.unitConfig.RequiresMountsFor = [ cfg.path ];

    # SMB is open to the subnets.
    # NFS is not, so its accept list is the pinned clients, not the subnets.
    prefs.hosted.subnetOnlyPorts.tcp = [ smbPort ];

    networking.nftables.enable = true;
    networking.firewall.extraInputRules = ''
      ${lib.optionalString (
        nfsAddrs4 != [ ]
      ) "ip saddr { ${builtins.concatStringsSep ", " nfsAddrs4} } tcp dport ${toString nfsPort} accept"}
      ${lib.optionalString (
        nfsAddrs6 != [ ]
      ) "ip6 saddr { ${builtins.concatStringsSep ", " nfsAddrs6} } tcp dport ${toString nfsPort} accept"}
      tcp dport ${toString nfsPort} drop
    '';

    # Resolve ${domain} to this host for every client using the local resolver.
    prefs.hosted.dns.cloaking.${domain} = self.ip;
  };
}
