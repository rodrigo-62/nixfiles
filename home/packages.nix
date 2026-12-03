{ config, pkgs, lib, inputs, ... }:

let
  wrapFirejail = executable: pkg: extraArgs:
    pkgs.runCommand "${executable}-firejailed" {
      nativeBuildInputs = [ pkgs.makeWrapper ];
    } ''
      mkdir -p $out/bin
      
      # bring back the desktop files and icons for the launcher
      if [ -d "${pkg}/share" ]; then
        ln -s "${pkg}/share" "$out/share"
      fi
      
      # point explicitly to the NixOS SUID firejail wrapper
      makeWrapper ${pkg}/bin/${executable} $out/bin/${executable} \
        --run "exec /run/wrappers/bin/firejail ${extraArgs} ${pkg}/bin/${executable} \"\$@\""
    '';

  pythonScriptsEnv = pkgs.python3.withPackages (ps: with ps; [
    cryptography
    pwntools
    dirsearch
    
    pymupdf
    regex
    beautifulsoup4
    lxml
    numpy
    pygame
    pyperclip
    rich
    
    pytesseract
    pdf2image
    opencv4
  ]);

  autenticacao-gov-plugin-jar = pkgs.fetchurl {
    url  = "https://aplicacoes.autenticacao.gov.pt/plugin/plugin-autenticacao-gov.jar";
    hash = "sha256-LIwCw4NRSChxCMMPVL1jqe8dR8EQ79iifZayGMbpYkQ=";
  };

  autenticacao-gov-plugin = pkgs.writeShellScriptBin "autenticacao-gov-plugin" ''
    export _JAVA_AWT_WM_NONREPARENTING=1
    export LD_LIBRARY_PATH=${pkgs.pcsclite.lib}/lib''${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}
    exec ${pkgs.jre}/bin/java -jar ${autenticacao-gov-plugin-jar} "$@"
  '';

  unstable = import inputs.nixpkgs-unstable {
    system = pkgs.stdenv.hostPlatform.system;
    config.allowUnfree = true;
  };

in
{
  home.packages = with pkgs; [
    pythonScriptsEnv

    autenticacao-gov-plugin
    pcsc-tools
    
    foot 
    waybar
    swaylock
    swayidle
    swaybg
    wl-clipboard
    mako
    libnotify
    brightnessctl
    pavucontrol
    grim
    slurp
    satty
    playerctl
    bibata-cursors
    swayosd
    awww
    wl-screenrec

    neovim
    vim
    nano
    htop
    zip
    unzip
    ffmpeg
    lm_sensors
    btop
    duf
    hyprpicker
    cliphist
    cmus
    udiskie
    imv
    chafa
    eza
    bat

    imagemagick
    ffmpegthumbnailer
    poppler-utils
    
    jq
    p7zip
    fd
    ripgrep
    zoxide
    fzf

    lsof 
    psmisc
    testdisk
    mediainfo
    parted
    util-linux
    
    wireguard-tools 
    caligula 

    ytfzf
    unstable.yt-dlp  # stable 25.11 is EOL; yt-dlp must stay current for YouTube
        
    # Obsidian 1.15.1 crashes on Electron 44/45; its official release uses 43.
    (obsidian.override { electron = pkgs.electron_43; })
    sherlock
    exiftool
    mat2

    proton-vpn
    firefox # (wrapFirejail "firefox" firefox "")
    vesktop
    calibre
    gnome-calendar
    termdown
    lorien
    
    (reaper.override { jackLibrary = pipewire.jack; }) # JACK through PipeWire
    pipewire.jack # pw-jack, to run other JACK apps
    qpwgraph
    # sfizz
    # hydrogen
    # surge-xt
    # vital
    # chow-tape-model
    # dragonfly-reverb
    # lsp-plugins

    nmap
    # metasploit # msfconsole, msfvenon, etc. - long build/download
    # aircrack-ng
    # hashcat
    # gef
    # ghidra
    # waybackurls
    # ffuf
    subfinder
    nuclei
    # gowitness

    # massdns
    go
    ruby    
    odin

    assetfinder
    httprobe
    dnsx
    (pkgs.lib.hiPrio httpx)  # ProjectDiscovery httpx; python env also ships a `httpx` CLI
    # gobuster
    # kiterunner
    openssl

    blender
    unstable.claude-code
    gh
    sound-theme-freedesktop
    krita
    piper-tts
    chromium
  ];

  features.programs.cli.fastfetch = {
    enable = true;
  };

  xdg.configFile."firejail/firefox.local" = {
    force = true;
    text = ''
      noblacklist ''${HOME}/.config/mozilla
      noblacklist ''${HOME}/.mozilla
      noblacklist ''${HOME}/scripts
      whitelist ''${HOME}/.config/mozilla
      whitelist ''${HOME}/.mozilla
      whitelist ''${HOME}/scripts
      read-only ''${HOME}/scripts
    '';
  };

  xdg.mimeApps = {
    enable = true;
    defaultApplications = {
      "application/pdf" = [ "firefox.desktop" ]; # [ "org.pwmt.zathura.desktop" ];
    };
  };

}
