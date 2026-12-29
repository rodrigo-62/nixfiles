{ config, pkgs, lib, ... }:

{
  imports = [ ./hardware-configuration.nix ];

  # Boot
  boot.loader.systemd-boot.enable      = true;
  boot.loader.efi.canTouchEfiVariables = true;

  boot.kernelParams = [ "i915.enable_psr=0" "i915.enable_dc=0" ];
  boot.extraModprobeConfig = ''
    options btusb enable_autosuspend=n
  '';
  boot.kernelModules = [ "uinput" ];

  # Networking
  networking.hostName              = "nixos";
  networking.networkmanager.enable = true;
  networking.networkmanager.wifi.powersave = false;

  networking.networkmanager.ensureProfiles.environmentFiles = [ "/etc/nixos/eduroam.env" ];
  networking.networkmanager.ensureProfiles.profiles.eduroam = {
    connection = {
      id = "eduroam";
      type = "wifi";
    };
    wifi = {
      mode = "infrastructure";
      ssid = "eduroam";
    };
    wifi-security = {
      key-mgmt = "wpa-eap";
    };
    "802-1x" = {
      eap = "ttls";
      phase2-auth = "pap";
      identity = "$EDUROAM_IDENTITY";
      password = "$EDUROAM_PASSWORD";
      ca-cert = "${./utils/eduroam-ca.pem}";
      domain-suffix-match = "radius.up.pt";
    };
    ipv4.method = "auto";
    ipv6.method = "auto";
  };

  # Locale & time
  time.timeZone = "Europe/Lisbon";

  i18n.defaultLocale = "en_GB.UTF-8";
  i18n.extraLocaleSettings = {
    LC_ADDRESS        = "pt_PT.UTF-8";
    LC_IDENTIFICATION = "pt_PT.UTF-8";
    LC_MEASUREMENT    = "pt_PT.UTF-8";
    LC_MONETARY       = "pt_PT.UTF-8";
    LC_NAME           = "pt_PT.UTF-8";
    LC_NUMERIC        = "pt_PT.UTF-8";
    LC_PAPER          = "pt_PT.UTF-8";
    LC_TELEPHONE      = "pt_PT.UTF-8";
    LC_TIME           = "pt_PT.UTF-8";
  };

  console.keyMap = "uk";

  # Users
  programs.zsh.enable = true;
  users.users.parrhasius = {
    isNormalUser = true;
    description  = "Parrhasius";
    extraGroups  = [ "networkmanager" "wheel" "wireshark" "dialout" "kvm" "audio" "uinput" "vboxusers" ];
    shell        = pkgs.zsh;
  };

  # Nix
  nixpkgs.config.allowUnfree         = true;
  programs.nh = {
    enable = true;  # (see the nrs aliases)
    flake  = "/home/parrhasius/.nixfiles";
  };
  nix.settings.experimental-features = [ "nix-command" "flakes" ];

  nix.gc = {
    automatic = true;
    dates     = "daily";
    options   = "--delete-older-than 7d";
  };
  nix.settings.auto-optimise-store = true;

  # RAM
  zramSwap.enable = true;
  services.earlyoom.enable = true;
  services.earlyoom.freeMemThreshold = 10;
  systemd.slices."user".sliceConfig = {
    MemoryMax = "88%";
    MemorySwapMax = "88%"; 
  };

  # System-wide fonts 
  fonts.packages = with pkgs; [
    dm-sans
    inter
    nerd-fonts.fira-code
    nerd-fonts.hack
    nerd-fonts.meslo-lg
    noto-fonts
    noto-fonts-color-emoji
    corefonts     # Courier New, Georgia, Arial, Times New Roman, etc.
    eb-garamond   # Garamond
  ];

  fonts.fontconfig.defaultFonts = {
    sansSerif  = [ "DM Sans" ];
    monospace  = [ "FiraCode Nerd Font Mono" ];
  };

  # programs & system packages
  environment.systemPackages = with pkgs; [
    wget
    smartmontools
    nvme-cli
  ];

  programs.dconf.enable = true;
  services.gnome.evolution-data-server.enable = true;
  services.gnome.gnome-keyring.enable = true;  # password storage and graphical GPG prompts
  services.gnome.gcr-ssh-agent.enable = false; # (home-manager already runs ssh-agent)

  programs.localsend.enable = true;

  programs.gpu-screen-recorder.enable = true;

  programs.thunar = {
    enable = true;
    plugins = with pkgs; [
      thunar-archive-plugin
      thunar-volman
    ];
  };

  programs.appimage = {
    enable = true;
    binfmt = true;
  };

  systemd.user.services.polkit-gnome-authentication-agent-1 = {
    description = "polkit-gnome-authentication-agent-1";
    wantedBy = [ "graphical-session.target" ];
    wants = [ "graphical-session.target" ];
    after = [ "graphical-session.target" ];
    serviceConfig = {
      Type = "simple";
      ExecStart = "${pkgs.polkit_gnome}/libexec/polkit-gnome-authentication-agent-1";
      Restart = "on-failure";
      RestartSec = 1;
      TimeoutStopSec = 10;
    };
  };

  services.gvfs.enable = true;    # mount, trash, and remote filesystems
  services.tumbler.enable = true; # thumbnail support for images

  xdg.portal = {
    enable = true;
    extraPortals = [ 
      pkgs.xdg-desktop-portal-gtk 
      pkgs.xdg-desktop-portal-wlr
    ];
    config.common.default = [ "wlr" "gtk" ];
  };
  
  # Hardware
  hardware.enableAllFirmware = true;
  services.pulseaudio.enable = false;

  # Battery
  # (to charge fully: sudo tlp fullcharge)
  
  services.power-profiles-daemon.enable = false; # prevent conflicts with TLP
  services.thermald.enable = true;
  
  services.tlp = {
    enable = true;
    settings = {
      START_CHARGE_THRESH_BAT0 = 80;
      STOP_CHARGE_THRESH_BAT0  = 90;

      USB_AUTOSUSPEND         = 0;
      SOUND_POWER_SAVE_ON_AC  = 10;
      SOUND_POWER_SAVE_ON_BAT = 10;

      PLATFORM_PROFILE_ON_AC  = "quiet";
      PLATFORM_PROFILE_ON_BAT = "quiet";

      # 70% (~3.4 GHz) on AC, 60% (~2.9 GHz) on battery
      CPU_BOOST_ON_AC         = 1;
      CPU_MAX_PERF_ON_AC      = 70;
      CPU_BOOST_ON_BAT        = 1;
      CPU_MAX_PERF_ON_BAT     = 60;

      # prevent transient boost spikes
      CPU_HWP_DYN_BOOST_ON_AC  = 0;
      CPU_HWP_DYN_BOOST_ON_BAT = 0;

      CPU_SCALING_GOVERNOR_ON_AC  = "powersave";
      CPU_SCALING_GOVERNOR_ON_BAT = "powersave";
      CPU_ENERGY_PERF_POLICY_ON_AC  = "balance_power";
      CPU_ENERGY_PERF_POLICY_ON_BAT = "power";
    };
  };
    
  services.fwupd.enable = true; # firmware and BIOS updates: fwupdmgr refresh, fwupdmgr update

  # Tablet
  hardware.opentabletdriver.enable = true;
  hardware.opentabletdriver.blacklistedKernelModules = [ "hid_uclogic" "macjoy" ];
  hardware.uinput.enable           = true;

  hardware.bluetooth = {
    enable      = true;
    powerOnBoot = true;
    settings.General.Experimental = true;
  };

  hardware.graphics = {
    enable      = true;
    enable32Bit = true;
    extraPackages = with pkgs; [
      intel-media-driver # driver for 11th Gen (iHD)
      libvdpau-va-gl     # translation layer
      vpl-gpu-rt         # Intel QuickSync / Video Processing Library
    ];
  };

  environment.sessionVariables = {
    LIBVA_DRIVER_NAME  = "iHD";
    # (set here rather than in home-manager so sway and the apps it launches see them)
    EDITOR             = "hx";
    NIXOS_OZONE_WL     = "1";
    MOZ_ENABLE_WAYLAND = "1";
  };

  # Services
  services.libinput.enable = true;
  services.blueman.enable  = true;

  security.rtkit.enable = true;
  services.upower.enable = true; # battery level for WirePlumber etc.

  services.pipewire = {
    enable            = true;
    alsa.enable       = true;
    alsa.support32Bit = true;
    pulse.enable      = true;

    extraConfig.pipewire."10-clock-rate" = {
      "context.properties" = {
        "default.clock.rate"          = 44100;
        "default.clock.allowed-rates" = [ 44100 48000 ];
        "default.clock.quantum"       = 1024;
        "default.clock.max-quantum"   = 2048;
      };
    };

    wireplumber.enable = true;
    wireplumber.extraConfig = {
      "10-bluez" = {
        "wireplumber.settings" = {
          "bluetooth.autoswitch-to-headset-profile" = false;
        };
        "monitor.bluez.properties" = {
          "bluez5.roles"              = [ "a2dp_sink" "a2dp_source" ];
          "bluez5.codecs"             = [ "sbc_xq" "sbc" ];
          "bluez5.enable-sbc-xq"      = true;
          "bluez5.enable-hw-volume"   = true;
          "bluez5.dummy-avrcp-player" = true;
        };
      };
    };
  };

  # services.tailscale = {
  #   enable = true;
  # };

  services.udisks2.enable = true;
  services.flatpak.enable = true;

  services.smartd = {
    enable = true;
    autodetect = true;
  };

  services.speechd.enable = true;

  services.tor = {
    enable = true;
    client.enable = true; # starts a SOCKS proxy on port 9050     
    # torsocks.enable = true; 
  };

  services.pcscd.enable = true;

  # privileged programs
  programs.wireshark.enable = true;
  programs.wireshark.package = pkgs.wireshark;

  virtualisation.waydroid.enable = true;
  virtualisation.waydroid.package = pkgs.waydroid-nftables;
  
  # virtualisation.docker.enable = true;
  # virtualisation.docker.package = pkgs.docker;
  
  programs.nix-ld.enable = true; # so that pre-compiled Python binaries can run
  
  virtualisation.virtualbox.host.enable = true;

  # Sway (actual config is in home.nix)
  programs.sway = {
    enable              = true;
    wrapperFeatures.gtk = true;
  };

  # Login manager
  services.greetd = {
    enable = true;
    useTextGreeter = true; # keeps boot logs off the login screen
    settings.default_session = {
      command = "${lib.getExe pkgs.tuigreet} --time --remember --cmd sway";
      user    = "greeter";
    };
  };

  system.stateVersion = "25.11";
}
