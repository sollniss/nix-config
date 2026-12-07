{ lib, ... }:
{
  programs.foliate.enable = true;

  xdg.mimeApps.defaultApplications = lib.genAttrs [
    "application/epub+zip"
    "application/x-mobipocket-ebook"
    "application/vnd.amazon.mobi8-ebook"
    "application/x-fictionbook+xml"
    "application/x-zip-compressed-fb2"
    "application/vnd.comicbook+zip"
    "x-scheme-handler/opds"
  ] (_: "com.github.johnfactotum.Foliate.desktop");
}
