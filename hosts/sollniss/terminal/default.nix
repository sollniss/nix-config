{ inputs, lib, ... }:
let
  # Standalone home-manager on a non-NixOS machine whose local username varies,
  # so take it from the environment. Needs --impure.
  user = builtins.getEnv "USER";
in
{
  imports = [
    inputs.self.modules.homeManager.prefs
    ./home.nix
  ];

  prefs = {
    user.name =
      if user != "" then user else throw "terminal: $USER is empty, run home-manager with --impure";
    user.email = "sollniss@web.de";
    profile.graphical.enable = false;
  };

  # base derives the VCS identity from prefs.user.name, which is the local login here.
  programs.git.settings.user.name = lib.mkForce "sollniss";
  programs.jujutsu.settings.user.name = lib.mkForce "sollniss";
}
