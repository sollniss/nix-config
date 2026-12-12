{
  inputs,
  osConfig ? null,
  lib,
  ...
}:
let
  hasOsPrefs = osConfig != null && osConfig ? prefs;
  # Under NixOS, home-manager takes its prefs from the host: exactly the
  # options modules/prefs/common.nix declares. The rest of the host's prefs
  # (nixos.*, hosted.*) does not exist on this side.
  #
  # The mkIf below does not make this conditional redundant: the module system
  # still evaluates the value under a false mkIf to learn which options it
  # names, and standalone there is no osConfig to read.
  inheritedPrefs =
    if hasOsPrefs then
      lib.getAttrs [
        "user"
        "flakePath"
        "profile"
        "secrets"
      ] osConfig.prefs
    else
      { };
in
{
  imports = [
    inputs.self.modules.homeManager.prefs
  ];

  config = lib.mkIf hasOsPrefs {
    prefs = lib.mkDefault inheritedPrefs;
  };
}
