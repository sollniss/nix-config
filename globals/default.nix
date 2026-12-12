# Globals: the facts that are the same in every configuration of this flake.
#
# The network topology, the Syncthing folder registry, the names the services
# are reached under: whatever one machine serves and another one consumes. A
# server and its clients have to agree on these, so they are not anyone's
# option to set. flake.nix evaluates this module once and hands the result to
# every NixOS and home-manager configuration as the `globals` module argument.
#
# Per-host choices (what a host runs, where it keeps its files) are prefs, see
# modules/prefs.
{ config, lib, ... }:
let
  inherit (lib) mkOption types;

  subnetType = types.submodule {
    options = {
      cidr = mkOption { type = types.str; };
      prefixLength = mkOption { type = types.int; };
      gateway = mkOption { type = types.str; };
      cidr6 = mkOption {
        type = types.nullOr types.str;
        default = null;
      };
      prefixLength6 = mkOption {
        type = types.nullOr types.int;
        default = null;
      };
      gateway6 = mkOption {
        type = types.nullOr types.str;
        default = null;
      };
    };
  };

  hostType = types.submodule (
    { name, ... }:
    {
      options = {
        # The key under hosts is a fixed handle: it is what the rest of the
        # config refers to a host by. This is the name the host actually goes
        # by (its hostname, its flake output, its SSH alias, its Syncthing
        # device name), so renaming a host means setting this and nothing else.
        name = mkOption {
          type = types.str;
          default = name;
          description = "The host's name. Defaults to its key.";
        };
        ip = mkOption { type = types.str; };
        ip6 = mkOption {
          type = types.nullOr types.str;
          default = null;
        };
        subnet = mkOption { type = types.str; };
        dns = mkOption {
          type = types.listOf types.str;
          default = [ ];
        };
        platform = mkOption {
          type = types.nullOr types.str;
          default = null;
        };
        builder = mkOption {
          type = types.nullOr types.str;
          default = null;
        };
        signingKey = mkOption {
          type = types.nullOr types.str;
          default = null;
        };
        userPubKey = mkOption {
          type = types.nullOr types.str;
          default = null;
        };
        hostPubKey = mkOption {
          type = types.nullOr types.str;
          default = null;
        };
        wgPubKey = mkOption {
          type = types.nullOr types.str;
          default = null;
        };
        syncthingId = mkOption {
          type = types.nullOr types.str;
          default = null;
        };
      };
    }
  );

  syncFolderType = types.submodule {
    options = {
      id = mkOption { type = types.str; };
      hosts = mkOption { type = types.listOf types.str; };
      untrusted = mkOption {
        type = types.listOf types.str;
        default = [ ];
        description = ''
          Subset of hosts that participate without ever seeing the contents:
          they store and forward only ciphertext.
        '';
      };
      receiveOnly = mkOption {
        type = types.listOf types.str;
        default = [ ];
        description = ''
          Subset of hosts holding a backup replica: they receive changes but
          never propagate local ones back.
        '';
      };
    };
  };
in
{
  options = {
    network = {
      subnets = mkOption { type = types.attrsOf subnetType; };
      hosts = mkOption { type = types.attrsOf hostType; };

      # Derived from subnets, so everything that confines a service to "the
      # known subnets" (firewall, nginx, Samba, Syncthing) reads one list.
      cidrs4 = mkOption {
        type = types.listOf types.str;
        readOnly = true;
        default = map (s: s.cidr) (builtins.attrValues config.network.subnets);
        description = "IPv4 CIDR of every subnet.";
      };
      cidrs6 = mkOption {
        type = types.listOf types.str;
        readOnly = true;
        default = builtins.filter (c: c != null) (
          map (s: s.cidr6) (builtins.attrValues config.network.subnets)
        );
        description = "IPv6 CIDR of every subnet that has one.";
      };
    };

    sync = {
      folders = mkOption { type = types.attrsOf syncFolderType; };
      # Syncthing's standard ports. Both the hub and its peers bind and
      # firewall them.
      port = mkOption {
        type = types.port;
        default = 22000;
      };
      discoveryPort = mkOption {
        type = types.port;
        default = 21027;
      };
    };

    tld = mkOption {
      type = types.str;
      default = "pi";
      description = "Made-up top-level domain the hosted services are named under. The hosted resolver answers it.";
    };

    # A service's name is declared by its module (prefs.hosted.<service>.domain
    # under modules/nixos/hosted). Only the names another machine's
    # configuration builds on are here, so server and client cannot disagree.
    domains.calendar = mkOption {
      type = types.str;
      default = "calendar.${config.tld}";
      description = "Name the calendar is served under. Clients build their CalDAV URLs from it.";
    };

    calendar.users = mkOption {
      type = types.listOf types.str;
      default = [
        "d"
        "m"
      ];
      description = ''
        Calendar accounts, managed entirely by the config. The login form
        rejects empty passwords (the backend would accept them), so the
        password is the username: acceptable on a LAN/VPN-only service.
      '';
    };

    nas.id = mkOption {
      type = types.int;
      default = 399;
      description = ''
        Fixed uid and gid of the account owning the NAS share. NFS carries
        numeric ids, so a client that mounts the share gives its own nas group
        the same gid. 399 is out of reach of both NixOS (400-999) and nixpkgs'
        static ids.
      '';
    };
  };

  config = {
    network = import ./network.nix;
    sync = import ./sync.nix (lib.mapAttrs (_: host: host.name) config.network.hosts);
  };
}
