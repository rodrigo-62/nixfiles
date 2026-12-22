{ pkgs, lib, inputs, ... }:

{
  # imports = [ inputs.nix-index-database.homeModules.nix-index ];

  # typing a missing command says which package has it
  # programs.nix-index.enable = true;

  home.file.".p10k.zsh".source = ./.p10k.zsh;

  programs.zsh = {
    enable            = true;
    enableCompletion  = true;
    autosuggestion.enable      = true;
    syntaxHighlighting.enable  = true;

    initContent = lib.mkMerge [
      (lib.mkBefore ''
        # enable Powerlevel10k instant prompt
        if [[ -r "''${XDG_CACHE_HOME:-$HOME/.cache}/p10k-instant-prompt-''${(%):-%n}.zsh" ]]; then
          source "''${XDG_CACHE_HOME:-$HOME/.cache}/p10k-instant-prompt-''${(%):-%n}.zsh"
        fi
      '')
    
      ''
        init_direnv() {
          if [ -f flake.nix ]; then
            echo "use flake" > .envrc
          else
            echo "use nix" > .envrc
          fi
          direnv allow
        }

        say() {
          if [ $# -gt 0 ]; then
            echo "$*"
          else
            cat
          fi | piper --model "$HOME/piper-voices/en_US-lessac-medium.onnx" --output-raw \
             | pw-cat --playback --raw --rate 22050 --format s16 --channels 1 -
        }
      ''
    
      (lib.mkAfter ''
        # to customize prompt run "p10k configure" or edit "~/.p10k.zsh"
        [[ ! -f ~/.p10k.zsh ]] || source ~/.p10k.zsh
      '')
    ];

    shellAliases = {
      ls   = "ls --color=auto";
      ll   = "ls -lah --color=auto";
      # ls  = "eza --icons";
      # ll  = "eza -lah --icons --git";
      # cat = "bat";

      nrs   = "nh os switch ~/.nixfiles";              # rebuild
      nrsu  = "nh os switch ~/.nixfiles -U nixpkgs";   # update nixpkgs, then rebuild
      nrsua = "nh os switch ~/.nixfiles -u";           # update everything, then rebuild
      nrst  = "nh os switch ~/.nixfiles -t -L";        # rebuild, with full error traces and build logs

      nsv  = "nix-store --verify --check-contents";
      nso = "nix-store --optimise";
      ngc = "sudo nix-collect-garbage -d";

      yt  = "ytfzf --detach --ytdl-pref='bestvideo[height<=?720]+bestaudio/best'";
      yt2 = "ytfzf --ytdl-pref='bestvideo[height<=?720]+bestaudio/best'";

      histoff = "fc -p /dev/null 1000 0";
      histon  = "fc -P";      
      
      zathura = "zathura-sandbox";

      conf = "cd ~/.nixfiles && ls";

      perfon   = "echo performance | sudo tee /sys/firmware/acpi/platform_profile >/dev/null && echo \"profile: performance (45W)\"";
      perfoff  = "echo quiet | sudo tee /sys/firmware/acpi/platform_profile >/dev/null && echo \"profile: quiet (25W)\"";
      perfstat = "echo \"profile: $(cat /sys/firmware/acpi/platform_profile) | max_perf: $(cat /sys/devices/system/cpu/intel_pstate/max_perf_pct)%\"";
    };

    plugins = [
      {
        name = "powerlevel10k";
        src  = pkgs.zsh-powerlevel10k;
        file = "share/zsh-powerlevel10k/powerlevel10k.zsh-theme";
      }
    ];

    oh-my-zsh = {
      enable  = true;
      plugins = [
        "git"
        "sudo"
        "last-working-dir"
        "genpass"
        "copypath"
        "copyfile"
        "colored-man-pages"
        "web-search"
        "safe-paste"
      ];
    };
  };

  programs.direnv = {
    enable = true;
    enableZshIntegration = true;
    nix-direnv.enable = true;
  };

  programs.zoxide = {
    enable = true;
    enableZshIntegration = true;
    options = [ "--cmd cd" ];
  };

  programs.fzf = {
    enable = true;
    enableZshIntegration = true;
    defaultCommand = "fd --type f --strip-cwd-prefix";
  };
}
