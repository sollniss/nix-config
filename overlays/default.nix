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

  # gnustep-base fails at configure with Clang 23 ("-fconstant-string-class"),
  # so Hydra never cached it and sogo can't build. Backport of nixpkgs
  # 58bb696f ("gnustep-base: fix build for Clang 23"). Becomes a no-op once
  # our nixpkgs carries the patches itself; drop it then.
  (
    final: prev:
    let
      fixes = [
        # https://github.com/gnustep/libs-base/issues/589
        {
          rev = "bace6f54fd5fb882cb3adc79c87cc82d5c6d9c70";
          hash = "sha256-+dYOpMulyB2A4O2yILrE0EhrerEmhmN1jY4xwgdxcYo=";
        }
        # https://github.com/gnustep/libs-base/issues/809
        {
          rev = "4a61eee44f537e5f83f68d447c29a6e5b6e40fdc";
          hash = "sha256-f3v4JxHnUnIoyfecXx4B051OKyWXLLpHrUZbP9N4WYI=";
        }
      ];
    in
    {
      gnustep-base = prev.gnustep-base.overrideAttrs (old: {
        patches =
          let
            patches = old.patches or [ ];
            alreadyPatched = builtins.any (
              p: prev.lib.hasInfix (builtins.head fixes).rev (p.name or "")
            ) patches;
          in
          if alreadyPatched then
            patches
          else
            patches
            ++ map (
              f:
              final.fetchpatch {
                url = "https://github.com/gnustep/libs-base/commit/${f.rev}.patch";
                inherit (f) hash;
              }
            ) fixes;
      });
    }
  )
]
