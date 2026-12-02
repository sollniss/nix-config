{
  config,
  osConfig ? null,
  pkgs,
  lib,
  ...
}:
{
  config = {
    home = lib.mkIf config.prefs.profile.graphical.enable {
      packages = with pkgs; [
        vlc # audio, video
        qimgv # images
        signal-desktop
      ];
    };

    xdg.mimeApps = lib.mkIf config.prefs.profile.graphical.enable {
      enable = true;
      defaultApplications =
        lib.genAttrs [
          "image/png"
          "image/jpeg"
          "image/gif"
          "image/webp"
          "image/bmp"
          "image/tiff"
          "image/avif"
          "image/heic"
          "image/jxl"
        ] (_: "qimgv.desktop")
        // lib.genAttrs [
          "video/mp4"
          "video/x-matroska"
          "video/webm"
          "video/quicktime"
          "video/x-msvideo"
          "video/mpeg"
          "audio/mpeg"
          "audio/flac"
          "audio/ogg"
          "audio/opus"
          "audio/x-wav"
          "audio/mp4"
          "audio/x-m4a"
        ] (_: "vlc.desktop");
    };

    programs = {
      home-manager.enable = true;
      bash.enable = true;

      git = {
        enable = true;
        settings = {
          # Plain-text diffs still come from git for some tools (editor
          # gutters, gh pr diff, git add -p).
          diff.algorithm = "histogram";
          # jj doesn't support submodules.
          alias.pullsub = "submodule update --recursive";
          user = lib.mkIf (config.prefs.user.email != null) {
            name = config.prefs.user.name;
            email = config.prefs.user.email;
          };
        };
      };

      nh = lib.mkIf (config.prefs.flakePath != null) {
        enable = true;
        flake = config.prefs.flakePath;
        # Under NixOS the system runs `nh clean all`, which also covers this
        # user's profiles. Only standalone home-manager cleans up itself.
        clean.enable = osConfig == null;
        clean.extraArgs = lib.mkDefault "--keep-since 7d --keep 5";
      };

      jujutsu.settings.user = lib.mkIf (config.prefs.user.email != null) {
        name = config.prefs.user.name;
        email = config.prefs.user.email;
      };
    };
  };
}
