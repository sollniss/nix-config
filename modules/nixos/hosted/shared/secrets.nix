# The directories holding this host's out-of-band secrets (prefs.secrets).
#
# Imported by every module whose units generate a secret on first boot
# (WireGuard's private key, Immich's API key): their ReadWritePaths refuses to
# start a unit while the directory is missing, which it is on a fresh install.
{ config, lib, ... }:
{
  systemd.tmpfiles.settings.secrets =
    lib.genAttrs (map dirOf (lib.attrValues config.prefs.secrets))
      (_: {
        d = {
          user = "root";
          group = "root";
          mode = "0755";
        };
      });
}
