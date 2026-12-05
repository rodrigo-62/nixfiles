{ config, pkgs, ... }:

{
  systemd.user.services.swayosd = {
    Unit = {
      Description    = "SwayOSD server";
      PartOf         = [ "graphical-session.target" ];
      After          = [ "graphical-session.target" ];
    };
    Service = {
      ExecStart = "${pkgs.swayosd}/bin/swayosd-server";
      Restart   = "on-failure";
    };
    Install.WantedBy = [ "graphical-session.target" ];
  };

  # Strudel at http://localhost:4322. Nothing runs until the page is opened; then systemd
  # starts a small file server for the built site (update it with `pnpm build` in the project).
  systemd.user.sockets.strudel = {
    Unit.Description = "Strudel (wakes up when the page is opened)";
    Socket.ListenStream = "127.0.0.1:4322";
    Install.WantedBy = [ "sockets.target" ];
  };

  systemd.user.services.strudel = {
    Unit.Description = "Strudel";
    Service = {
      ExecStart = "${pkgs.static-web-server}/bin/static-web-server --fd 0 --config-file ${
        (pkgs.formats.toml { }).generate "strudel.toml" {
          general = {
            root = "${config.home.homeDirectory}/code/projects/strudel-rec-firefox/website/dist";
            cache-control-headers = false; # replaced by no-cache below, so a new build shows at once
          };
          advanced.headers = [
            {
              source = "**";
              headers = {
                Cache-Control = "no-cache";
                # Strudel needs these two for shared memory
                Cross-Origin-Opener-Policy = "same-origin";
                Cross-Origin-Embedder-Policy = "credentialless";
              };
            }
          ];
        }
      }";
    };
  };

  # The login password unlocks the keyring, but it quits after two minutes unless this finishes starting it
  services.gnome-keyring = {
    enable = true;
    components = [ "secrets" ];
  };

  services.udiskie = {
    enable = true;
    tray = "never";
  };

  services.wlsunset = {
    enable = true;
    temperature.day = 5700;
    temperature.night = 5000;
  
    gamma = "0.9"; 
  
    latitude = "41.15";
    longitude = "-8.63";
  };

}
