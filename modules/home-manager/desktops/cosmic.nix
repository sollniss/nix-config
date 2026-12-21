{ ... }:
{
  # cosmic-portals.conf is `default=cosmic;gtk;`, and COSMIC's portal does not implement the
  # GNOME namespace, so button-layout falls through to dconf.
  dconf.settings."org/gnome/desktop/wm/preferences".button-layout = "appmenu:minimize,maximize,close";

  # COSMIC Files sidebar favorites
  xdg.configFile."cosmic/com.system76.CosmicFiles/v1/favorites".text = ''
    [
        Home,
        Documents,
        Downloads,
        Music,
        Pictures,
        Videos,
        Named(
            path: "/backup",
            name: "Backups",
        ),
        Named(
            path: "/mnt/nas",
            name: "NAS",
        ),
    ]
  '';
}
