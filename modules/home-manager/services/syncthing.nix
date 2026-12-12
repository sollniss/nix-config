# Syncthing as a per-user peer. Which folders exist and who shares them is in
# globals/sync.nix; this only says where they live on this machine.
#
# A user service cannot open ports: the host also imports
# modules/nixos/services/syncthing-firewall.nix.
{
  config,
  globals,
  inputs,
  lib,
  osConfig ? null,
  ...
}:
let
  cfg = config.prefs.sync;
in
{
  options.prefs.sync = {
    host = lib.mkOption {
      type = lib.types.str;
      default = osConfig.networking.hostName;
      defaultText = lib.literalExpression "osConfig.networking.hostName";
      description = ''
        This machine's name, as its globals.network.hosts entry has it. Taken from the host
        under NixOS; has to be set by hand in a standalone home-manager.
      '';
    };

    folders = lib.mkOption {
      type = lib.types.attrsOf lib.types.path;
      default = { };
      example = lib.literalExpression ''{ photos = "''${config.home.homeDirectory}/sync/photos"; }'';
      description = ''
        Folders this machine participates in, as local paths keyed by their
        globals.sync.folders name. The machine must also be listed in the
        folder's hosts there, or the other participants will not share the
        folder back.
      '';
    };

    encryptionKeys = lib.mkOption {
      type = lib.types.attrsOf lib.types.path;
      default = { };
      example = lib.literalExpression "{ keepass = config.prefs.secrets.syncthingKeepass; }";
      description = ''
        File holding the encryption password of each folder that is shared
        with an untrusted host, keyed like folders.
      '';
    };
  };

  config.services.syncthing = {
    enable = true;
    settings = inputs.self.lib.syncthing.settings {
      inherit globals;
      inherit (cfg) folders encryptionKeys;
      self = cfg.host;
    };
  };
}
