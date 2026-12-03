{ pkgs, inputs, ... }:

{
  programs.vscodium = {
    enable = true;

    profiles.default = {
      # extensions = [
      #   inputs.nix-vscode-extensions.extensions.${pkgs.stdenv.hostPlatform.system}.vscode-marketplace.monokai.theme-monokai-pro-vscode
      #   pkgs.vscode-extensions.jnoortheen.nix-ide
      # ];

      userSettings = {
        "workbench.colorTheme" = "Monokai Pro";
        "update.mode"          = "none";
        "editor.fontSize"      = 18;
        "window.zoomLevel"     = 1;
      };
    };
  };

  programs.helix = {
    enable  = true;
    package = pkgs.helix;

    settings = {
      theme = "base16_transparent";
      editor = {
        auto-info = false;
        lsp = {
          auto-signature-help = false;
        };
      };
    };

    extraPackages = [
      # Python
      pkgs.pyright # type checking
      pkgs.ruff    # fast formatting and linting
      
      # JavaScript / TypeScript
      pkgs.typescript-language-server # auto-complete, go-to-definition
      pkgs.typescript                              # required by typescript-language-server
      pkgs.biome                                   # formatting and linting

      pkgs.sqls    # auto-complete and SQL formatting

      # Markdown tools
      pkgs.prettier # aligns tables and normalizes spacing
      pkgs.marksman              # language server for headings and links
    ];

    languages = {
      language-server = {
        ruff = {
          command = "ruff";
          args = [ "server" ];
        };
        biome = {
          command = "biome";
          args = [ "lsp-proxy" ];
        };
      };

      language = [
        {
          name = "python";
          auto-format = true;
          language-servers = [ "pyright" "ruff" ];
        }
        {
          name = "javascript";
          auto-format = true;
          formatter = {
            command = "biome";
            args = [ "format" "--stdin-file-path=file.js" ];
          };
          language-servers = [ "typescript-language-server" "biome" ];
        }
        {
          name = "typescript";
          auto-format = true;
          formatter = {
            command = "biome";
            args = [ "format" "--stdin-file-path=file.ts" ];
          };
          language-servers = [ "typescript-language-server" "biome" ];
        }
        {
          name = "sql";
          auto-format = true;
          language-servers = [ "sqls" ];
        }
        {
          name = "markdown";
          auto-format = true;
          language-servers = [ "marksman" ];
          formatter = {
            command = "prettier";
            args = [ "--parser" "markdown" ];
          };
          soft-wrap = {
            enable = true;
            # wrap-indicator = ""; # optional - removes the arrow indicator
          };
        }
      ];
    };
  };
}
