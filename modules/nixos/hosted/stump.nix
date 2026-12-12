# Stump: comic and ebook server with a web reader and OPDS for reader apps,
# served at http://books.pi.
#
# One joint owner account and one library, both provisioned over Stump's API
# on first start, so enabling prefs.hosted.books is all it takes.
{
  inputs,
  config,
  options,
  globals,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.prefs.hosted.books;

  domain = config.prefs.hosted.books.domain;
  port = config.services.stump.port;
  stateDir = config.services.stump.configLocation;

  # Stump has no way to trust a reverse proxy's identity header, so this is a
  # real login. LAN and VPN only, so the password is plain config (and public
  # along with it). Provisioning logs in with it and must keep matching the
  # account: change it in the web UI and here together, or not at all.
  account = {
    username = "books";
    password = "books";
  };
  libraryName = "Books";

  # Sandbox for the provisioning unit: the common baseline, plus loopback-only
  # networking, as it only ever talks to stump.
  sandbox = inputs.self.lib.sandbox;
  hardening = sandbox.loopback;
in
{
  options.prefs.hosted.books.domain = lib.mkOption {
    type = lib.types.str;
    default = "books.${globals.tld}";
    defaultText = lib.literalExpression ''"books.''${globals.tld}"'';
    description = "Name the book server is served under.";
  };

  options.prefs.hosted.books.library = lib.mkOption {
    type = lib.types.path;
    example = "/srv/nas/books";
    description = ''
      Directory holding the books. Stump only ever reads it; files get
      there by other means (scp, the NAS share, ...). Registered as a
      library and scanned once on first start; later additions show up
      after a scan from the web UI, or on their own once the library's
      file watcher is switched on there.

      Has to exist and be readable by the stump user.
    '';
  };

  imports = [ ./shared/nginx.nix ];

  config = {
    services.stump = {
      enable = true;
      ip = "127.0.0.1";
      openFirewall = false;

      environment = {
        # Take the scheme and client address from nginx's X-Forwarded-*
        # headers, so the login history shows real clients rather than
        # 127.0.0.1. Safe because nothing but loopback can reach the port.
        STUMP_TRUST_PROXY_HEADERS = "true";
        # The library is read-only to Stump (see below), so uploads could only
        # fail. Off hides them in the UI.
        STUMP_ENABLE_UPLOAD = "false";
        # Stump writes every log line twice, to the journal and to an
        # unrotated Stump.log in its state directory, with no setting to drop
        # just the file. Logging off entirely keeps that file from growing.
        STUMP_VERBOSITY = "0";
      };
    };

    # On top of the upstream unit's sandbox (no capabilities, private users,
    # devices and /tmp, kernel and cgroup protection):
    # - The whole filesystem read-only, the library included, so Stump can
    #   never modify, convert or delete a book. Its state directory stays
    #   writable.
    # - Nothing executable outside the store (sandbox.noExec). Stump runs no
    #   helpers, so nothing it writes, database and thumbnails included, can
    #   ever run as code.
    # - Loopback only. What Stump would fetch from the internet is all opt-in
    #   from the UI (update check, online metadata providers, Kobo store sync)
    #   and stays unavailable; reading, OPDS and local metadata need none of it.
    # - Syscalls limited to @system-service, failing with EPERM rather than
    #   killing the server should a code path need something else.
    systemd.services.stump = {
      serviceConfig = {
        ProtectSystem = "strict";
        IPAddressDeny = "any";
        IPAddressAllow = "localhost";
        ProtectProc = "invisible";
        ProcSubset = "pid";
        LockPersonality = true;
        MemoryDenyWriteExecute = true;
        SystemCallArchitectures = "native";
        SystemCallFilter = [
          "@system-service"
          "~@privileged @resources"
        ];
        SystemCallErrorNumber = "EPERM";
        UMask = "0077";
      }
      // sandbox.noExec;

      # The state directory and the library may each be their own mount, and
      # mounts like these are usually nofail. Without this, a missing disk
      # would have Stump start against an empty state directory (a fresh,
      # unclaimed instance) or an empty library (every book gone missing).
      unitConfig.RequiresMountsFor = [
        stateDir
        cfg.library
      ];
    };

    # A library owned nas:nas (files 0660, dirs setgid 2770), as on the NAS
    # share, is readable through the group; read access is all it grants here,
    # with the filesystem read-only to Stump above.
    users.users.stump.extraGroups = lib.optional (options.prefs.hosted ? nas) "nas";

    services.nginx = {
      enable = true;
      virtualHosts.${domain}.locations."/" = {
        proxyPass = "http://127.0.0.1:${toString port}";
        # Live updates (scan progress, jobs) arrive over a GraphQL websocket.
        proxyWebsockets = true;
        # Stump builds absolute links (OPDS feeds, thumbnails) from the Host
        # and X-Forwarded-Proto headers this sets.
        recommendedProxySettings = true;
        extraConfig = ''
          # Readers page through large CBZ/EPUB files; stream them instead of
          # spooling to disk first.
          proxy_buffering off;
        '';
      };
    };

    # Stump keeps its accounts and libraries in its database, with no
    # declarative option for either, so they are provisioned over the API.
    # Registering without credentials only works while the instance has no
    # user at all; after that this logs in as the owner and adds the library
    # unless one already points at its path. Idempotent, so a no-op on every
    # run after the first.
    systemd.services.stump-provision = {
      description = "Stump owner account and library registration";
      after = [ "stump.service" ];
      requires = [ "stump.service" ];
      wantedBy = [ "multi-user.target" ];
      path = [
        pkgs.curl
        pkgs.jq
      ];
      serviceConfig = hardening // {
        Type = "oneshot";
        RemainAfterExit = true;
        # Writes nothing, so no account of its own.
        DynamicUser = true;
      };
      script = ''
        set -euo pipefail

        api="http://127.0.0.1:${toString port}/api"
        creds=${lib.escapeShellArg (builtins.toJSON account)}
        path=${lib.escapeShellArg cfg.library}

        # Stump migrates its database before it accepts connections. Fails the
        # unit here, with curl's error, if it is still not up after ~5 minutes.
        curl -fsS --retry 150 --retry-delay 2 --retry-all-errors \
          -o /dev/null "$api/v2/ping"

        # The first account ever registered becomes the server owner.
        if [ "$(curl -fsS "$api/v2/claim" | jq -r .isClaimed)" = false ]; then
          curl -fsS -o /dev/null -X POST "$api/v2/auth/register" \
            -H 'Content-Type: application/json' --data "$creds"
          echo "Registered ${account.username} as server owner."
        fi

        # A bearer token instead of a session, so nothing is left logged in.
        # Fails here if the password was changed in the web UI only.
        token="$(curl -fsS -X POST \
          "$api/v2/auth/login?generate_token=true&create_session=false" \
          -H 'Content-Type: application/json' --data "$creds" \
          | jq -er .accessToken)"

        # gql QUERY VARIABLES: fails on HTTP and GraphQL errors alike.
        gql() {
          curl -fsS -X POST "$api/graphql" \
            -H "Authorization: Bearer $token" \
            -H 'Content-Type: application/json' \
            --data "$(jq -nc --arg q "$1" --argjson v "$2" '{query: $q, variables: $v}')" \
            | jq -e 'if .errors then error(.errors | tostring) else .data end'
        }

        if gql '{ libraries(pagination: {none: {unpaginated: true}}) { nodes { path } } }' '{}' \
             | jq -e --arg p "$path" 'any(.libraries.nodes[]; .path == $p)' >/dev/null; then
          exit 0
        fi

        # Stump's defaults otherwise (mixed media, one series per folder),
        # adjustable in the web UI; this never touches an existing library.
        # Scans right after creation (scanAfterPersist defaults to true).
        gql 'mutation($input: CreateOrUpdateLibraryInput!) { createLibrary(input: $input) { id } }' \
          "$(jq -nc --arg n ${lib.escapeShellArg libraryName} --arg p "$path" \
            '{input: {name: $n, path: $p}}')" >/dev/null

        echo "Registered library ${libraryName} at $path."
      '';
    };
  };
}
