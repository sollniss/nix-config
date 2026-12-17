{
  inputs,
  config,
  options,
  globals,
  lib,
  ...
}:
let
  cfg = config.prefs.hosted.music;

  domain = config.prefs.hosted.music.domain;
  username = "music";

  # Host-side socket path. The nixpkgs module chroots navidrome into its
  # runtime directory (RootDirectory = /run/navidrome), so inside the service
  # this same socket lives at /navidrome.sock.
  socket = "/run/navidrome/navidrome.sock";

  # The chroot itself, read back from the upstream unit.
  navidromeRoot = config.systemd.services.navidrome.serviceConfig.RootDirectory;

  artistImageFolder = "${cfg.musicFolder}/.artist-images";
in
{
  options.prefs.hosted.music.domain = lib.mkOption {
    type = lib.types.str;
    default = "music.${globals.tld}";
    defaultText = lib.literalExpression ''"music.''${globals.tld}"'';
    description = "Name the music server is served under.";
  };

  options.prefs.hosted.music.musicFolder = lib.mkOption {
    type = lib.types.path;
    default = "/var/lib/navidrome/music";
    example = "/mnt/music";
    description = ''
      Directory holding the music library. Navidrome only ever reads it;
      files get there by other means (scp, the NAS share, ...).

      Created owned by navidrome with mode 700 when missing; a directory
      that already exists keeps its ownership and mode, and then merely
      has to be readable by the navidrome user.
    '';
  };

  imports = [ ./shared/nginx.nix ];

  config = {
    # Navidrome has no declarative users. Instead of registering an account
    # over the API, nginx asserts the identity on every request via the
    # Remote-User header; navidrome auto-creates that account on first
    # request (the first user ever becomes admin) with a random, never-used
    # password. Trust model: anyone who can reach nginx is ${username}.
    services.navidrome = {
      enable = true;

      # We manage firewall rules ourselves.
      openFirewall = false;

      settings = {
        # Path as seen from inside the service's chroot; ${socket} on the host.
        Address = "unix:/navidrome.sock";
        # Default value, but the group access above depends on it.
        UnixSocketPerm = "0660";

        ExtAuth.TrustedSources = "@";
        # Passwords are never consulted with header auth.
        # Don't offer to edit them in the UI.
        EnableUserEditing = false;

        MusicFolder = cfg.musicFolder;

        PreferSortTags = true;
        ArtistImageFolder = artistImageFolder;
        ArtistArtPriority = "artist.*, album/artist.*, image-folder";

        # Album play count = sum of track plays / track count.
        AlbumPlayCountMode = "normalized";
        # Don't append the subtitle tag to track titles in Subsonic clients.
        Subsonic.AppendSubtitle = false;
        # Single-user setup, sharing links are pointless.
        EnableSharing = false;

        # Disable stuff that accesses the internet.
        EnableExternalServices = false;
        EnableInsightsCollector = false;

        # With this on, the web UI edits the transcoding command lines, so an
        # admin session is one saved form away from running arbitrary commands
        # on this host. Off is the default; stated because it is the one
        # navidrome setting that must never flip.
        EnableTranscodingConfig = false;
      };
    };

    # Navidrome is only reachable over the unix socket and, with the external
    # services above disabled, never needs the network itself.
    systemd.services.navidrome.serviceConfig.IPAddressDeny = "any";

    # Nothing executable outside the store (navidrome itself, ffmpeg, taglib),
    # so nothing it writes — database, caches, /tmp — can ever run as code.
    # Relative to the chroot, as these are host paths (see sandbox.noExecIn).
    systemd.services.navidrome.serviceConfig = {
      inherit (inputs.self.lib.sandbox.noExecIn navidromeRoot) NoExecPaths ExecPaths;
    };

    # The nixpkgs module runs navidrome in a RootDirectory chroot but provides
    # no /tmp — its taglib helper creates one lazily. The quick scanner writes
    # its "scan-targets" list to os.TempDir() (= /tmp) and can win the race
    # against that lazy creation, failing intermittently with
    #   failed to create temp file: open /tmp/navidrome-scan-targets-*.txt: no such file or directory
    # A private tmpfs /tmp, mounted by systemd before the service starts,
    # guarantees the directory exists and removes the race.
    systemd.services.navidrome.serviceConfig.PrivateTmp = true;

    # Its state (database, cache) lives on the USB SSD, and the music folder is
    # on the NAS share, also the SSD. Both mounts are nofail, so gate the
    # service on them rather than let it start against empty mountpoints.
    systemd.services.navidrome.unitConfig.RequiresMountsFor = [
      "/var/lib/navidrome"
      cfg.musicFolder
    ];

    # Lets nginx connect to the 0660 socket.
    users.users.nginx.extraGroups = [ "navidrome" ];

    # A library on the NAS share is owned nas:nas (files 0660, dirs setgid
    # 2770); the group grants the read access navidrome needs, and nothing more.
    users.users.navidrome.extraGroups = lib.optional (options.prefs.hosted ? nas) "nas";

    services.nginx = {
      enable = true;
      virtualHosts.${domain} = {
        locations."/" = {
          proxyPass = "http://unix:${socket}";
          recommendedProxySettings = true;
          extraConfig = ''
            # An audio stream is consumed at playback speed, don't buffer.
            proxy_buffering off;

            # proxy_set_header replaces any client-supplied value, so the
            # identity cannot be forged from outside. With the header present
            # navidrome also ignores Subsonic u/p/t/s parameters, so mobile
            # clients work with any password.
            proxy_set_header Remote-User ${username};
          '';
        };
      };
    };
  };
}
