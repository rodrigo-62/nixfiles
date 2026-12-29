{ config, pkgs, lib, inputs, ... }:

let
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
    (tesseract.override { enableLanguages = [ "por" "eng" ]; }) # text recognition (copy text from screen in mod+s)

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
    wl-mirror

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
    rsgain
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
    unstable.yt-dlp  # must stay current for YouTube
        
    # obsidian 1.15.1 crashes on electron 44/45 (its official release uses 43?)
    # (obsidian.override { electron = pkgs.electron_43; })
    obsidian
    sherlock
    exiftool
    # mat2

    proton-vpn
    firefox
    vesktop
    calibre
    gnome-calendar
    termdown
    lorien
    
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
    # (pkgs.lib.hiPrio httpx)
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
    audacity
    pandoc

    kdePackages.kdenlive
    kdePackages.breeze-icons # prevents missing toolbar icons on Sway
    glaxnimate               # for animated callouts/arrows

    onlyoffice-desktopeditors
    tor-browser
    opentimestamps-client
    godot
    readest
  ];

  features.programs.cli.fastfetch = {
    enable = true;
  };

  xdg.mimeApps = {
    enable = true;
    defaultApplications = {
      "application/pdf" = [ "firefox.desktop" ]; # [ "org.pwmt.zathura.desktop" ];

      # default browser
      "x-scheme-handler/http"  = [ "firefox.desktop" ];
      "x-scheme-handler/https" = [ "firefox.desktop" ];
      "text/html"              = [ "firefox.desktop" ];
      "application/xhtml+xml"  = [ "firefox.desktop" ];
    };
  };

}
