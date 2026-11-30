{
  config,
  pkgs,
  lib,
  ...
}:
{
  home.packages = (
    with pkgs;
    [
      devenv
    ]
    ++ lib.lists.optionals config.prefs.profile.graphical.enable [
      gg-jj # jujutsu gui
      meld # merge gui
    ]
  );

  programs.jq = {
    enable = true;
  };

  programs.difftastic = {
    enable = true;
    git.enable = true; # For some reason this enables git.
    jujutsu.enable = config.programs.jujutsu.enable;
  };

  programs.mergiraf = {
    enable = true;
    enableGitIntegration = config.programs.git.enable;
    enableJujutsuIntegration = config.programs.jujutsu.enable;
  };

  programs.jujutsu = {
    enable = true;
    settings = {
      ui = {
        #diff-formatter = [
        #  (lib.getExe config.programs.difftastic.package)
        #  "--color=always"
        #  "$left"
        #  "$right"
        #];
        # On graphical hosts override mergiraf (set by programs.mergiraf) with
        # the interactive meld GUI; headless hosts keep mergiraf.
        merge-editor = lib.mkIf config.prefs.profile.graphical.enable (
          lib.mkForce [
            (lib.getExe pkgs.meld)
            "$left"
            "$base"
            "$right"
            "-o"
            "$output"
          ]
        );
      };
    };
  };

  programs.mcp = {
    enable = true;
  };

  programs.claude-code = {
    enable = true;
    enableMcpIntegration = true;

    # Merged into a writable settings.json on activation.
    # Removing a key here leaves it in the file.
    mutableSettings = true;
    settings = {
      language = "english";
      switchModelsOnFlag = false;
      permissions = {
        defaultMode = "auto";
        disableBypassPermissionsMode = "disable";
      };
    };
  };

  # Tools that embed Claude Code (e.g. Zed's Claude Code agent) run this binary
  # instead of the copy bundled with their SDK.
  home.sessionVariables = {
    CLAUDE_CODE_EXECUTABLE = lib.getExe config.programs.claude-code.finalPackage;
  };

  # Claude Code writes this desktop entry itself but can no longer register it in the
  # Home Manager owned mimeapps.list, so declare the association here.
  xdg.mimeApps.defaultApplications."x-scheme-handler/claude-cli" = "claude-code-url-handler.desktop";
}
