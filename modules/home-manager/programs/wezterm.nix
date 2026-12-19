{
  config,
  lib,
  pkgs,
  ...
}:
let
  # Built-in mitos theme matching the catppuccin flavor (mitos ships the
  # catppuccin/helix port with extra mitos-only scopes).
  mitosTheme = "catppuccin_${config.catppuccin.flavor or "mocha"}";

  # Separate config for the scrollback pager: `-c` replaces the user config,
  # so it repeats the theme and drops the gutter (line numbers etc.).
  mitosPagerConfig = (pkgs.formats.toml { }).generate "mitos-pager.toml" {
    theme = mitosTheme;
    editor.gutters = [ ];
  };
in
{
  programs.wezterm = {
    enable = true;
    extraConfig = lib.mkMerge [
      # local config = wezterm.config_builder()
      # validates every assigment on every startup, which we don't need.
      (lib.mkBefore ''
        local config = {}
      '')
      # TODO: Switch mitos to nixpkgs once it's packaged with the ANSI pager
      # (https://github.com/mitos-editor/mitos/pull/1227); their flake has no
      # binary cache. Helix can't render ANSI escapes and won't for now:
      # https://github.com/helix-editor/helix/issues/1074 (closed as not planned)
      #
      # Ctrl+Shift+X: open a snapshot of the scrollback, with colors, in mitos'
      # read-only ANSI pager (zoomed split), with the cursor on the last line (the
      # prompt; `+`, undocumented in --help). Copy with `space y` (OSC 52), close
      # with `q` and the split closes, returning to the original pane.
      ''
        config.keys = {
          { key = 'X', mods = 'CTRL|SHIFT', action = wezterm.action_callback(function(window, pane)
            local dims = pane:get_dimensions()
            -- One line per screen row, from scrollback_top down to the bottom
            -- of the screen. Keep the rows up to the cursor row (the prompt),
            -- so `+` (last line) lands on it, whatever the rows below contain.
            -- Cursor y and scrollback_top are both stable row indices.
            local keep = pane:get_cursor_position().y - dims.scrollback_top + 1
            local rows = {}
            for row in pane:get_lines_as_escapes(dims.scrollback_rows):gmatch('([^\n]*)\n?') do
              if #rows >= keep then break end
              rows[#rows + 1] = row
            end
            local text = table.concat(rows, '\n')
            local name = os.tmpname()
            local f = io.open(name, 'w')
            f:write(text)
            f:close()
            -- Split instead of a new tab (no tab switch, so no flicker) and
            -- zoom the split to fill the tab. Closing mitos closes the pane,
            -- which ends the zoom and returns to the original pane.
            local pager = pane:split {
              direction = 'Bottom',
              args = {
                'sh', '-c', '"$0" -c "$2" --pager + < "$1"; rm -f "$1"',
                '${lib.getExe pkgs.mitos}', name, '${mitosPagerConfig}',
              },
            }
            pager:activate()
            pager:tab():set_zoomed(true)
          end) },
        }
      ''
      # tmux-style pane management behind a Ctrl+A leader. Movement uses the
      # same h/j/k/l as Helix's `Ctrl-w h/j/k/l`.
      ''
        config.leader = { key = 'a', mods = 'CTRL', timeout_milliseconds = 1000 }
        -- Each key works with or without Ctrl still held (like Helix's
        -- `Ctrl-w v` / `Ctrl-w Ctrl-v`), so it's bound as LEADER and LEADER|CTRL.
        for _, k in ipairs {
          -- The symbol is the divider: `\` (or `|`) side by side, `-` stacked.
          { key = '\\', action = wezterm.action.SplitHorizontal { domain = 'CurrentPaneDomain' } },
          { key = '|', shift = true, action = wezterm.action.SplitHorizontal { domain = 'CurrentPaneDomain' } },
          { key = '-', action = wezterm.action.SplitVertical { domain = 'CurrentPaneDomain' } },
          { key = 'h', action = wezterm.action.ActivatePaneDirection 'Left' },
          { key = 'j', action = wezterm.action.ActivatePaneDirection 'Down' },
          { key = 'k', action = wezterm.action.ActivatePaneDirection 'Up' },
          { key = 'l', action = wezterm.action.ActivatePaneDirection 'Right' },
          { key = 'z', action = wezterm.action.TogglePaneZoomState },
          { key = 'x', action = wezterm.action.CloseCurrentPane { confirm = false } },
        } do
          local shift = k.shift and '|SHIFT' or '''
          table.insert(config.keys, { key = k.key, mods = 'LEADER' .. shift, action = k.action })
          table.insert(config.keys, { key = k.key, mods = 'LEADER|CTRL' .. shift, action = k.action })
        end
        -- Exception: Ctrl+A twice sends a real Ctrl+A (increment number in
        -- Helix and fish-helix normal mode).
        table.insert(config.keys, { key = 'a', mods = 'LEADER|CTRL', action = wezterm.action.SendKey { key = 'a', mods = 'CTRL' } })
      ''
      (lib.mkAfter ''
        config.initial_cols = 120
        config.initial_rows = 28
        config.font_size = 12
        config.front_end = "WebGpu"
        config.window_close_confirmation = 'NeverPrompt'
        config.use_ime = true
        -- Breaks arrow keys in bash.
        -- config.enable_kitty_keyboard = true
        return config
      '')
    ];
  };

  # `ms` on PATH for testing the pager directly, e.g.
  # `git diff --color=always | ms --pager`.
  home.packages = [ pkgs.mitos ];
  xdg.configFile."mitos/config.toml".source = (pkgs.formats.toml { }).generate "mitos-config.toml" {
    theme = mitosTheme;
  };
}
