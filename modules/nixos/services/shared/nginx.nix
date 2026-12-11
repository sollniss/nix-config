# Shared front-end for the web services hosted here (SOGo, Immich, ...).
#
# Imported by every module that adds a virtual host, so the hardening and the
# firewall rules below are stated once instead of once per service. Everything
# is keyed off services.nginx.enable, so it disappears with the last service
# that turns nginx on.
{
  config,
  lib,
  pkgs,
  ...
}:
let
  network = config.prefs.network;
  landing = config.prefs.hosted.landing;

  # The nftables allowlist (prefs.hosted.subnetOnlyPorts below), restated at
  # the HTTP layer: loopback plus every known subnet, so a firewall change
  # alone cannot expose a vhost.
  allowed = [
    "127.0.0.1"
    "::1"
  ]
  ++ network.cidrs4
  ++ network.cidrs6;
  allowRules = lib.concatMapStringsSep "\n" (c: "allow ${c};") allowed;

  # Every name a vhost answers to under the made-up .pi TLD.
  piNames = lib.filter (lib.hasSuffix ".pi") (
    lib.concatLists (
      lib.mapAttrsToList (
        name: vhost:
        [ (if vhost.serverName != null then vhost.serverName else name) ] ++ vhost.serverAliases
      ) config.services.nginx.virtualHosts
    )
  );

  # The landing page (prefs.hosted.landing): one link per web service hosted
  # here, generated from the vhost names, so it never needs editing when a
  # service comes or goes. A single static file with nothing fetched from
  # anywhere else.
  landingDomain = "home.pi";
  landingLinks = lib.sort (a: b: a < b) (lib.unique (lib.filter (n: n != landingDomain) piNames));
  landingPage = pkgs.writeTextDir "index.html" ''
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
      ''<li><a href="http://${name}/"><b>${lib.toSentenceCase (lib.removeSuffix ".pi" name)}</b><span>${name}</span></a></li>''
    ) landingLinks}
    </ul>
    </main>
    </body>
    </html>
  '';
in
{
  config = lib.mkIf config.services.nginx.enable {
    services.nginx = {
      # Static, straight from the store. Its name resolves like every other
      # vhost's, through the cloaking rule at the end of this file.
      virtualHosts = lib.mkIf landing.enable {
        ${landingDomain}.root = landingPage;
      };

      recommendedOptimisation = true;
      recommendedGzipSettings = true;

      # Log through syslog so the access log lands in the journal instead of a
      # file.
      commonHttpConfig = ''
        access_log syslog:server=unix:/dev/log,nohostname combined;
      '';

      # The allowlist is inherited by every vhost and location,
      # but only those that carry no access directives of their
      # own: nginx replaces inherited allow/deny wholesale rather than
      # stacking them, so no location below this may ever say "allow all".
      # The assertion below turns any such directive into an eval failure.
      appendHttpConfig = ''
        ${allowRules}
        deny all;
      '';
    };

    # Guard the guarantee above: an allow/deny inside a vhost or location
    # would silently replace the inherited allowlist rather than add to it,
    # so fail the eval instead. The submodules have no dedicated access
    # options, so extraConfig is the only place such a directive can hide.
    assertions =
      let
        hasAccessDirective =
          s: builtins.any (l: builtins.match "[ \t]*(allow|deny)[ \t].*" l != null) (lib.splitString "\n" s);
        offenders = lib.concatLists (
          lib.mapAttrsToList (
            vhostName: vhost:
            lib.optional (hasAccessDirective vhost.extraConfig) "virtualHosts.\"${vhostName}\""
            ++ lib.concatLists (
              lib.mapAttrsToList (
                locName: loc:
                lib.optional (hasAccessDirective loc.extraConfig) "virtualHosts.\"${vhostName}\".locations.\"${locName}\""
              ) vhost.locations
            )
          ) config.services.nginx.virtualHosts
        );
      in
      [
        {
          assertion = offenders == [ ];
          message = ''
            nginx: allow/deny found in ${builtins.concatStringsSep ", " offenders}.
            Access directives in a vhost or location replace the http-level
            LAN/VPN allowlist (modules/nixos/services/shared/nginx.nix) instead of
            adding to it. Remove them; the allowlist is inherited.
          '';
        }
      ];

    # Only allow HTTP access from known subnets.
    prefs.hosted.subnetOnlyPorts.tcp = [ 80 ];

    # Resolve every .pi name a vhost answers to (photos.pi, music.pi, ...) to
    # this host for every client using the local resolver, so a service module
    # only has to name its vhost.
    prefs.hosted.dns.cloaking = lib.genAttrs piNames (_: config.prefs.nixos.self.ip);
  };
}
