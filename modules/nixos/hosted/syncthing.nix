{
  config,
  inputs,
  options,
  globals,
  lib,
  ...
}:
let
  cfg = config.prefs.hosted.sync;
  network = globals.network;

  # Whether ./nas.nix is imported on this host: its options exist only then.
  nasHosted = options.prefs.hosted ? nas;

  # Devices and folders, derived from the registry like on every other
  # participant.
  settings = inputs.self.lib.syncthing.settings {
    inherit globals;
    inherit (cfg) folders;
    self = config.networking.hostName;
    # Only the VPN server (./wireguard.nix) can reach a VPN peer at its tunnel
    # address.
    dialVpnPeers = config.prefs.nixos.addresses.vpn4 != null;
  };

  # Syncthing does not coordinate overlapping folders: a folder rooted inside
  # another would be scanned and synced by both, so every folder ignores the root of
  # any other configured folder nested beneath it, making the child the only
  # path its contents sync through.
  nestedIgnores =
    path:
    map (child: "/" + lib.removePrefix (path + "/") child) (
      builtins.filter (child: child != path && lib.hasPrefix (path + "/") child) (
        lib.attrValues cfg.folders
      )
    );
in
{
  # The ports, open to the known subnets only.
  imports = [ ../services/syncthing-firewall.nix ];

  options.prefs.hosted.sync.folders = lib.mkOption {
    type = lib.types.attrsOf lib.types.path;
    default = { };
    example = {
      photos = "/srv/nas/photos/phone";
    };
    description = ''
      Folders this host participates in, as local paths keyed by their
      globals.sync.folders name. This host must also be listed in the
      folder's hosts there, or the other participants will not share
      the folder back.
    '';
  };

  config = {
    services.syncthing = {
      enable = true;

      # The shared firewall renderer below opens the ports subnet-only;
      # openDefaultPorts would open them to everyone.
      openDefaultPorts = false;

      settings = settings // {
        folders = lib.mapAttrs (
          name: folder:
          folder
          // {
            ignorePatterns = nestedIgnores folder.path;
            # Don't sync modes in either direction.
            ignorePerms = true;
          }
        ) settings.folders;
      };
    }
    # Run as the share's owner when the NAS lives on this host.
    // lib.optionalAttrs nasHosted {
      user = "nas";
      group = "nas";
    };

    # The upstream module only creates its state directory for the default
    # syncthing user (via createHome), so with the user overridden above the
    # database and keys would have nowhere to go.
    systemd.tmpfiles.settings.syncthing.${config.services.syncthing.dataDir}.d = {
      user = config.services.syncthing.user;
      group = config.services.syncthing.group;
      mode = "0700";
    };

    # Pre-create the folder roots: left to Syncthing they come out 0700,
    # which on the NAS share would lock the group (Immich) out of everything
    # synced into them. 2770 is the share's directory convention.
    systemd.tmpfiles.settings.syncthing-folders = lib.mapAttrs' (
      name: path:
      lib.nameValuePair path {
        d = {
          user = config.services.syncthing.user;
          group = config.services.syncthing.group;
          mode = "2770";
        };
      }
    ) cfg.folders;

    # The folders live on nofail mounts, with the disk missing,
    # don't start and quietly resync everything onto the SD card underneath the mountpoint.
    systemd.services.syncthing.unitConfig.RequiresMountsFor = lib.attrValues cfg.folders;

    # Upstream confines syncthing's capabilities and namespaces, but leaves it
    # the whole filesystem its user can write, every syscall, and the internet.
    # It takes files from other devices (the phone above all), so pin all three
    # down to what the options above already promise:
    #
    # - Writable only where it syncs and where it keeps its own state.
    # - Talking only to the known subnets, with the kernel enforcing what
    #   globalAnnounce/relays/NAT off only ask for. localhost is its GUI and
    #   API (syncthing-init), link-local and multicast its IPv6 local
    #   discovery, 255.255.255.255 its IPv4 one.
    # - Syscalls limited to @system-service, failing with EPERM rather than
    #   killing the daemon should a code path need something else.
    #
    # Deliberately not ProcSubset=pid: nothing here needs the rest of /proc, but
    # it is not worth finding out the hard way which Go library reads it.
    systemd.services.syncthing.serviceConfig = {
      ProtectSystem = "strict";
      ProtectHome = true;
      ReadWritePaths = lib.unique (
        lib.attrValues cfg.folders
        ++ [
          config.services.syncthing.dataDir
          config.services.syncthing.configDir
          config.services.syncthing.databaseDir
        ]
      );

      # Upstream subtracts a handful; a non-root daemon needs none at all.
      CapabilityBoundingSet = lib.mkForce "";

      IPAddressDeny = "any";
      IPAddressAllow = [
        "localhost"
        "link-local"
        "multicast"
        "255.255.255.255/32"
      ]
      ++ network.cidrs4
      ++ network.cidrs6;
      # AF_NETLINK to enumerate interfaces for local discovery.
      RestrictAddressFamilies = [
        "AF_INET"
        "AF_INET6"
        "AF_NETLINK"
        "AF_UNIX"
      ];

      ProtectClock = true;
      ProtectKernelLogs = true;
      ProtectProc = "invisible";
      LockPersonality = true;
      SystemCallArchitectures = "native";
      SystemCallFilter = [ "@system-service" ];
      SystemCallErrorNumber = "EPERM";
    };
  };
}
