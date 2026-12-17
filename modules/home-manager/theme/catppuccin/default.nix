{
  inputs,
  config,
  pkgs,
  lib,
  ...
}:
let
  # Live catppuccin palette for the selected flavor.
  palette =
    (lib.importJSON "${config.catppuccin.sources.palette}/palette.json")
    .${config.catppuccin.flavor}.colors;
in
{
  imports = [
    inputs.catppuccin.homeModules.catppuccin
    ./filetools.nix
    ./wezterm.nix
  ];

  # Resolved catppuccin palette for the active flavor (color name -> { hex; rgb;
  # ... }), so sibling modules can theme from one source instead of each reading
  # palette.json. Follows `catppuccin.flavor`.
  options.theme.palette = lib.mkOption {
    type = lib.types.attrs;
    readOnly = true;
    internal = true;
    description = "Resolved catppuccin palette for the active flavor.";
  };

  config = {
    theme.palette = palette;

    catppuccin = {
      enable = true;
      autoEnable = true;
      flavor = "mocha";
      accent = "mauve";

      cursors.enable = config.prefs.profile.graphical.enable;

      #wezterm.apply = true;
      thunderbird.profile = "default";

      # The following programs can use terminal colors,
      # no need to style them separately.
      #eza.enable = false;
      #yazi.enable = true;
      #starship.enable = false;
    };

    # Firefox: use theme instead of "Firefox Color" extension.
    catppuccin.firefox.enable = false;
    programs.firefox.policies.ExtensionSettings = {
      "{76aabc99-c1a8-4c1e-832b-d4f2941d5a7a}" = {
        install_url = "https://addons.mozilla.org/firefox/downloads/latest/catppuccin-mocha-mauve-git/latest.xpi";
        installation_mode = "force_installed";
        updates_disabled = "false";
        private_browsing = "true";
      };
    };
    #}

    # Fish: use the terminal's default foreground instead of catppuccin's
    # explicit text color (identical in the catppuccin terminal schemes).
    # Fish clears lines with `ESC[K`/`ESC[J` while this color is active,
    # and WezTerm keeps it on the erased cells, so its scrollback export
    # padded command lines with colored spaces up to the window width.
    # mkAfter: must run after catppuccin's `fish_config theme choose`.
    programs.fish.interactiveShellInit = lib.mkAfter ''
      set -g fish_color_normal normal
    '';

    # GTK
    gtk = {
      enable = config.prefs.profile.graphical.enable;
      theme = {
        package = pkgs.catppuccin-gtk.override {
          accents = [ config.catppuccin.accent ];
          variant = config.catppuccin.flavor;
          size = "standard";
          #tweaks = [ "black" ];
        };
        name = "catppuccin-${config.catppuccin.flavor}-${config.catppuccin.accent}-standard";
      };
      gtk4.theme = config.gtk.theme;
    };

    # qt (not sure if this actually works)
    catppuccin.kvantum.apply = config.prefs.profile.graphical.enable;
    qt = {
      enable = config.prefs.profile.graphical.enable;
      platformTheme.name = "kvantum";
      style.name = "kvantum";
    };

    # KeePassXC: force system theme.
    programs.keepassxc.settings.GUI.ApplicationTheme = "classic";
  };
}
