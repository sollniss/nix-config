{ inputs }:
[
  # Override pkgs.claude-code with the always-latest build from claude-code-nix.
  inputs.claude-code.overlays.default

  # Override pkgs.helix with the always-latest build from its master branch.
  # Reference the flake's prebuilt package to get a cache hit.
  (final: prev: {
    helix = inputs.helix.packages.${prev.stdenv.hostPlatform.system}.default;
  })

  # pkgs.mitos from the ANSI pager PR branch (see flake.nix); compiles locally.
  # Patched so `ms --pager +` shows the last line at the bottom of the view
  # (like the terminal's scrollback) instead of centering it.
  (final: prev: {
    mitos = inputs.mitos.packages.${prev.stdenv.hostPlatform.system}.default.overrideAttrs (old: {
      patches = (old.patches or [ ]) ++ [ ./mitos-pager-align-bottom.patch ];
    });
  })
]
