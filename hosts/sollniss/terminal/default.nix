{
  config,
  inputs,
  lib,
  ...
}:
let
  # Standalone home-manager on a non-NixOS machine whose local login varies
  # (and doesn't belong in a public repo), so take it from the environment.
  # Needs --impure.
  env =
    name:
    let
      value = builtins.getEnv name;
    in
    if value != "" then value else throw "terminal: \$${name} is empty, run home-manager with --impure";
in
{
  imports = [
    inputs.self.modules.homeManager.prefs
    ./home.nix
  ];

  prefs = {
    user.name = "sollniss";
    user.email = "sollniss@web.de";
    profile.graphical.enable = false;
    flakePath = "${config.home.homeDirectory}/git/nix-config";
  };

  # base derives these from prefs.user.name, but the local login differs here.
  home.username = lib.mkForce (env "USER");
  home.homeDirectory = lib.mkForce (env "HOME");
}
