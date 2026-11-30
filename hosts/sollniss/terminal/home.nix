{
  config,
  inputs,
  pkgs,
  ...
}:
let
  # Terminal-only config, so no UI stuff needed.
  homeManagerModules = with inputs.self.modules.homeManager; [
    base
    theme
    programs.shelltools
    programs.helix
    programs.fish
    programs.ssh

    programs.devtools
    dev.go
    dev.nix
  ];
in
{
  imports = homeManagerModules;

  home.stateVersion = "25.05";

  # Extra packages (helix gets neededPackages via extraPackages, but expose them
  # on PATH for CLI use and Zed remote server).
  home.packages =
    config.dev.go.neededPackages
    ++ config.dev.nix.neededPackages
    ++ (with pkgs; [
      # Go
      go-jet
      mockgen
      oapi-codegen

      # Cloud / infra
      awscli2
      ssm-session-manager-plugin
      terraform
    ]);

  # Also registers gh as the git credential helper for GitHub. Auth stays in
  # the unmanaged ~/.config/gh/hosts.yml.
  programs.gh = {
    enable = true;
    settings.aliases.co = "pr checkout";
  };

  programs.git.settings = {
    diff.tool = "default-difftool";
    difftool.default-difftool.cmd = "code --wait --diff $LOCAL $REMOTE";
    merge.tool = "code";
    mergetool.code.cmd = "code --wait --merge $REMOTE $LOCAL $BASE $MERGED";
  };

  dev.nix.homeConfiguration = "terminal";

  # nh home switch --impure
  programs.nh = {
    enable = true;
    clean.enable = true;
    clean.extraArgs = "--keep-since 7d --keep 2";
    homeFlake = "${config.prefs.flakePath}#homeConfigurations.${config.dev.nix.homeConfiguration}";
  };

  programs.starship.settings.aws.disabled = true;

  # Machine-specific setup that doesn't belong in the repo.
  programs.bash.initExtra = ''
    [ -f ~/.bashrc.local ] && . ~/.bashrc.local
  '';
  programs.bash.profileExtra = ''
    [ -f ~/.profile.local ] && . ~/.profile.local
  '';
  programs.fish.interactiveShellInit = ''
    test -f ~/.config/fish/local.fish; and source ~/.config/fish/local.fish
  '';
  programs.ssh.includes = [ "config.local" ];
}
