{
  config,
  globals,
  lib,
  osConfig ? null,
  ...
}:
let
  nameservers = if osConfig != null then osConfig.networking.nameservers else [ ];
  isLocalDns =
    nameservers != [ ]
    &&
      builtins.match "(10|127|172\\.(1[6-9]|2[0-9]|3[01])|192\\.168)\\..*" (builtins.head nameservers)
      != null;
in
{
  programs.firefox = {
    enable = true;
    configPath = "${config.xdg.configHome}/mozilla/firefox";
    # Options https://mozilla.github.io/policy-templates/
    policies = {
      DisableFirefoxScreenshots = false;
      DisableFirefoxStudies = true;
      DisablePocket = true;
      DisableTelemetry = true;
      DisplayBookmarksToolbar = false;
      GenerativeAI.Enabled = false;
      FirefoxHome = {
        SponsoredTopSites = false;
      };

      PasswordManagerEnabled = false;
      HardwareAcceleration = true;
      TranslateEnabled = false;

      SearchEngines = {
        Remove = [
          "Bing"
          "Amazon.com"
          "DuckDuckGo"
          "eBay"
          "Ecosia"
          "Wikipedia (en)"
          "Perplexity"
        ];
        Add = [
          {
            Name = "YouTube";
            Description = "YouTube Videos";
            Alias = "yt";
            IconURL = "https://www.youtube.com/favicon.ico";
            Method = "GET";
            URLTemplate = "https://www.youtube.com/results?search_query={searchTerms}&search=Search";
            SuggestURLTemplate = "https://suggestqueries.google.com/complete/search?output=firefox&ds=yt&q={searchTerms}";
          }
          {
            Name = "MusicBrainz";
            Description = "MusicBrainz recording search";
            Alias = "mu";
            IconURL = "https://musicbrainz.org/static/images/entity/recording.png";
            Method = "GET";
            URLTemplate = "https://musicbrainz.org/search?query={searchTerms}&type=recording&method=indexed";
            #SuggestURLTemplate = "";
          }
          {
            Name = "Wadoku";
            Description = "和独辞典";
            Alias = "wa";
            IconURL = "https://www.wadoku.de/favicon.ico";
            Method = "GET";
            URLTemplate = "https://www.wadoku.de/search/{searchTerms}";
            #SuggestURLTemplate = "https://www.wadoku.de/autosuggest/all/?term={searchTerms}";
          }
          {
            Name = "英辞郎";
            Description = "英辞郎 on the Web";
            Alias = "alc";
            IconURL = "https://eow.alc.co.jp/favicon.ico";
            Method = "GET";
            URLTemplate = "https://eow.alc.co.jp/search?q={searchTerms}";
            #SuggestURLTemplate = "";
          }
          {
            Name = "LEO Eng-Ger";
            Description = "LEOs English-German online dictionary";
            Alias = "leo";
            IconURL = "https://dict.leo.org/img/favicons/ende.ico";
            Method = "GET";
            URLTemplate = "https://dict.leo.org/german-english/{searchTerms}";
            SuggestURLTemplate = "https://dict.leo.org/dictQuery/m-query/conf/ende/query.conf/strlist.json?q={searchTerms}&sort=PLa&shortQuery&noDescription&noQueryURLs";
          }
          {
            Name = "NixOS packages";
            Description = "Search NixOS packages";
            Alias = "nixp";
            IconURL = "https://search.nixos.org/favicon.png";
            Method = "GET";
            URLTemplate = "https://search.nixos.org/packages?channel=unstable&query={searchTerms}";
            #SuggestURLTemplate = "";
          }
          {
            Name = "NixOS options";
            Description = "Search NixOS options";
            Alias = "nixo";
            IconURL = "https://search.nixos.org/favicon.png";
            Method = "GET";
            URLTemplate = "https://search.nixos.org/options?channel=unstable&query={searchTerms}";
            #SuggestURLTemplate = "";
          }
          {
            Name = "Home Manager";
            Description = "Home Manager Options Search";
            Alias = "hm";
            IconURL = "https://home-manager-options.extranix.com/images/favicon.png";
            Method = "GET";
            URLTemplate = "https://home-manager-options.extranix.com/?release=master&query={searchTerms}";
            #SuggestURLTemplate = "";
          }
          {
            Name = "GitHub (Go)";
            Description = "GitHub Go code search";
            Alias = "goc";
            IconURL = "https://github.com/favicon.ico";
            Method = "GET";
            URLTemplate = "https://github.com/search?q={searchTerms}+language%3AGo&type=code";
            #SuggestURLTemplate = "";
          }
          {
            Name = "GitHub (Nix)";
            Description = "GitHub Nix language files search";
            Alias = "nixc";
            IconURL = "https://github.com/favicon.ico";
            Method = "GET";
            URLTemplate = "https://github.com/search?q={searchTerms}+language%3ANix&type=code";
            #SuggestURLTemplate = "";
          }
        ];
      };

      # ---- EXTENSIONS ----
      ExtensionSettings = {
        # blocks all extensions except the ones specified below.
        "*".installation_mode = "blocked";
        # uBlock Origin:
        "uBlock0@raymondhill.net" = {
          install_url = "https://addons.mozilla.org/firefox/downloads/latest/ublock-origin/latest.xpi";
          installation_mode = "force_installed";
          updates_disabled = "false";
          private_browsing = "true";
        };
        # SponsorBlock for YouTube
        "sponsorBlocker@ajay.app" = {
          install_url = "https://addons.mozilla.org/firefox/downloads/latest/sponsorblock/latest.xpi";
          installation_mode = "force_installed";
          updates_disabled = "false";
          private_browsing = "true";
        };
        # Decentraleyes
        "jid1-BoFifL9Vbdl2zQ@jetpack" = {
          install_url = "https://addons.mozilla.org/firefox/downloads/latest/decentraleyes/latest.xpi";
          installation_mode = "force_installed";
          updates_disabled = "false";
          private_browsing = "true";
        };
      };

      "3rdparty".Extensions = {
        "uBlock0@raymondhill.net".adminSettings = {
          selectedFilterLists = [
            "user-filters"
            "DEU-0"
            "JPN-1"

            # Built-in
            "ublock-filters"
            "ublock-badware"
            "ublock-privacy"
            "ublock-abuse"
            "ublock-quick-fixes"
            "ublock-unbreak"
            "ublock-badlists"

            # Ads
            "easylist"
            "adguard-generic"
            "adguard-mobile"

            # Privacy
            "easyprivacy"
            "adguard-spyware"
            "adguard-spyware-url"
            "block-lan"

            # Multipurpose
            "plowe-0"
            "dpollock-0"

            # Cookie notices
            "fanboy-cookiemonster"
            "ublock-cookies-easylist"
            "adguard-cookies"
            "ublock-cookies-adguard"

            # Social widgets
            "fanboy-social"
            "adguard-social"
            "fanboy-thirdparty_social"

            # Annoyances
            "easylist-chat"
            "easylist-newsletters"
            "easylist-notifications"
            "easylist-annoyances"
            "adguard-mobile-app-banners"
            "adguard-other-annoyances"
            "adguard-popup-overlays"
            "adguard-widgets"
            "ublock-annoyances"

            # URL Shortener tools (replaces clearurls)
            "https://raw.githubusercontent.com/DandelionSprout/adfilt/master/LegitimateURLShortener.txt"
          ];
        };
      };

      # ---- PREFERENCES ----
      # Set preferences shared by all profiles.
      Preferences = {
        "browser.contentblocking.category" = {
          Value = "strict";
          Status = "locked";
        };
        #"extensions.pocket.enabled" = lock-false;
        #"extensions.screenshots.disabled" = lock-true;
        # add global preferences here...
      };
    };

    # ---- PROFILES ----
    # Switch profiles via about:profiles page.
    # For options that are available in Home-Manager see
    # https://nix-community.github.io/home-manager/options.html#opt-programs.firefox.profiles
    profiles = {
      default = {
        # 0 is the default profile; see also option "isDefault"
        id = 0;
        # name as listed in about:profiles
        name = "default";
        # can be omitted; true if profile ID is 0
        isDefault = true;
        # specify profile-specific preferences here;
        # check about:config for options
        settings = {
          # disable link preview on long-click
          "browser.ml.linkPreview.enabled" = false;
          # restore open tabs on startup
          "browser.startup.page" = 3;
          # open new tabs in foreground
          "browser.tabs.loadInBackground" = false;
          # highlight all search results by default
          "findbar.highlightAll" = true;
          # dev console on the right
          "devtools.toolbox.host" = "right";
          # hide bookmark toolbar
          "browser.toolbars.bookmarks.visibility" = "never";
          "browser.bookmarks.addedImportButton" = false;
          # enable auto scroll with middle click
          "general.autoScroll" = true;
          # Treat names under the made-up TLD as hostnames, not search keywords.
          "browser.fixup.domainsuffixwhitelist.${globals.tld}" = true;
          # new tab page
          "browser.newtabpage.activity-stream.feeds.section.highlights" = false;
          "browser.newtabpage.activity-stream.showSponsoredTopSites" = false;
          #"browser.newtabpage.pinned" = [
          #  {
          #    title = "NixOS";
          #    url = "https://nixos.org";
          #  }
          #];
          "browser.download.lastDir" = "${config.home.homeDirectory}/Downloads";
          # vertical sidebar
          "sidebar.revamp" = true;
          "sidebar.verticalTabs" = true;
          # split tabs
          "browser.tabs.splitView.enabled" = true;

          # sync bookmarks, history and open tabs only
          "services.sync.declinedEngines" = "addons,passwords,prefs,addresses,creditcards";
          "services.sync.engine.bookmarks" = true; # default
          "services.sync.engine.history" = true; # default
          "services.sync.engine.tabs" = true; # default
          "services.sync.engine.addons" = false;
          "services.sync.engine.addresses" = false; # default
          "services.sync.engine.passwords" = false;
          "services.sync.engine.prefs" = false;
          "services.sync.engine.prefs.modified" = false;
          "services.sync.engine.creditcards" = false; # default

          # disable first time use flags
          "browser.aboutConfig.showWarning" = false;
          "browser.download.panel.shown" = true;
          "browser.eme.ui.firstContentShown" = true;
          "browser.engagement.ctrlTab.has-used" = true;
          "browser.engagement.downloads-button.has-used" = true;
          "browser.engagement.library-button.has-used" = true;
          "browser.engagement.sidebar-button.has-used" = true;
          "browser.toolbarbuttons.introduced.sidebar-button" = true;
          "devtools.everOpened" = true;
          "devtools.inspector.simple-highlighters.message-dismissed" = true;
          "sidebar.verticalTabs.dragToPinPromo.dismissed" = true;
          "trailhead.firstrun.didSeeAboutWelcome" = true;

          # Hardware acceleration
          #"media.hardware-video-decoding.force-enabled" = true;
          #"gfx.x11-egl.force-enabled" = true;
          #"widget.dmabuf.force-enabled" = true;

          # Hardening

          # https://wiki.archlinux.org/title/Firefox/Privacy#Disable/enforce_'Trusted_Recursive_Resolver'
          "network.dns.echconfig.enabled" = true;
          "network.dns.http3_echconfig.enabled" = true;
          # 5 = off by choice. 0 is "default", which a Mozilla DoH rollout may turn on,
          # bypassing the local resolver (and the *.pi names only it knows).
          "network.trr.mode" = if isLocalDns then 5 else 2;
          "network.trr.uri" = "https://dns.quad9.net/dns-query";

          # Disable media cache from writing to disk in Private Browsing
          "browser.privatebrowsing.forceMediaMemoryCache" = true;

          # Use Punycode in Internationalized Domain Names to eliminate possible spoofing
          "network.IDN_show_punycode" = true;

          # Require safe negotiation
          # Blocks connections to servers that don't support RFC 5746 [2] as they're potentially vulnerable to a
          # MiTM attack. A server without RFC 5746 can be safe from the attack if it disables renegotiations
          # but the problem is that the browser can't know that. Setting this pref to true is the only way for the
          # browser to ensure there will be no unsafe renegotiations on the channel between the browser and the server
          # Also see:
          #  <https://wiki.mozilla.org/Security:Renegotiation>
          #  <https://datatracker.ietf.org/doc/html/rfc5746>
          #  <https://cve.mitre.org/cgi-bin/cvename.cgi?name=CVE-2009-3555>
          # Note:
          #  SSL Labs (May 2024) reports over 99.7% of top sites have secure renegotiation
          #  - <https://www.ssllabs.com/ssl-pulse/>
          "security.ssl.require_safe_negotiation" = true;

          "privacy.fingerprintingProtection" = true;
          "privacy.trackingprotection.enabled" = true;
        };
      };
    };
  };

  xdg.mimeApps.defaultApplications = lib.genAttrs [
    "text/html"
    "application/xhtml+xml"
    "application/pdf"
    "x-scheme-handler/http"
    "x-scheme-handler/https"
    "x-scheme-handler/about"
    "x-scheme-handler/unknown"
  ] (_: "firefox.desktop");
}
