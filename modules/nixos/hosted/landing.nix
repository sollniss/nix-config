# A landing page linking every web service hosted here: one link per vhost
# under the made-up TLD, generated from the vhost names, so it never needs
# editing when a service comes or goes. A single static file with nothing
# fetched from anywhere else.
{
  config,
  globals,
  inputs,
  lib,
  pkgs,
  ...
}:
let
  domain = config.prefs.hosted.landing.domain;
  tld = ".${globals.tld}";

  links = lib.sort (a: b: a < b) (
    lib.unique (
      lib.filter (n: lib.hasSuffix tld n && n != domain) (
        inputs.self.lib.nginx.vhostNames config.services.nginx.virtualHosts
      )
    )
  );

  page = pkgs.writeTextDir "index.html" ''
    <!doctype html>
    <html lang="en">
    <head>
    <meta charset="utf-8">
    <meta name="viewport" content="width=device-width, initial-scale=1">
    <title>${config.networking.hostName}</title>
    <style>
      :root { color-scheme: light dark; --bg: #eff1f5; --card: #e6e9ef; --text: #4c4f69; --dim: #6c6f85; --accent: #8839ef; }
      @media (prefers-color-scheme: dark) {
        :root { --bg: #1e1e2e; --card: #313244; --text: #cdd6f4; --dim: #a6adc8; --accent: #cba6f7; }
      }
      body { margin: 0; background: var(--bg); color: var(--text); font: 16px/1.5 system-ui, sans-serif; }
      main { max-width: 32rem; margin: 0 auto; padding: 3rem 1rem; }
      h1 { margin: 0 0 1.5rem; font-size: 1.25rem; font-weight: 600; color: var(--dim); }
      ul { list-style: none; margin: 0; padding: 0; display: grid; gap: 0.75rem; }
      a { display: flex; justify-content: space-between; align-items: baseline; gap: 1rem; padding: 1rem 1.25rem; border-radius: 0.75rem; background: var(--card); color: inherit; text-decoration: none; }
      a:hover, a:focus-visible { outline: 2px solid var(--accent); }
      b { font-size: 1.125rem; font-weight: 600; }
      span { color: var(--dim); font-size: 0.875rem; }
    </style>
    </head>
    <body>
    <main>
    <h1>${config.networking.hostName}</h1>
    <ul>
    ${lib.concatMapStringsSep "\n" (
      name:
      ''<li><a href="http://${name}/"><b>${lib.toSentenceCase (lib.removeSuffix tld name)}</b><span>${name}</span></a></li>''
    ) links}
    </ul>
    </main>
    </body>
    </html>
  '';
in
{
  imports = [ ./shared/nginx.nix ];

  options.prefs.hosted.landing.domain = lib.mkOption {
    type = lib.types.str;
    default = "home.${globals.tld}";
    defaultText = lib.literalExpression ''"home.''${globals.tld}"'';
    description = "Name the landing page is served under.";
  };

  config.services.nginx = {
    enable = true;
    # Static, straight from the store. Its name resolves like every other
    # vhost's, through the cloaking rule in ./shared/nginx.nix.
    virtualHosts.${domain}.root = page;
  };
}
