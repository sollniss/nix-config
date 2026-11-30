{
  config,
  ...
}:
{
  programs.helix = {
    extraPackages = config.dev.go.neededPackages;

    languages.language = [
      {
        name = "go";
        language-servers = [
          "gopls"
          "golangci-lint-lsp"
        ];
        auto-format = true;
      }
    ];
  };
}
