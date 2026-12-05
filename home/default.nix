{ config, pkgs, lib, inputs, ... }:

let
  # kanshi runs separate exec entries in no fixed order, so place workspaces
  # from a single script, then go back to the workspaces that were on screen
  # (focused one last). This also runs on every sway reload.
  placeWorkspaces = places: "${pkgs.writeShellScript "place-workspaces" ''
    # stop mirroring (mod+m) when the screens change
    ${pkgs.sway}/bin/swaymsg -q '[app_id="at.yrlf.wl_mirror"] kill' 2> /dev/null

    # put the other screens right below the HDMI one, whatever its resolution
    below=$(${pkgs.sway}/bin/swaymsg -t get_outputs | ${pkgs.jq}/bin/jq -r '
      map(select(.active)) | (.[] | select(.name == "HDMI-A-1") | .rect.height) as $height
      | map(select(.name != "HDMI-A-1") | "output \(.name) position \(.rect.x) \($height)") | join("; ")')
    [ -z "$below" ] || ${pkgs.sway}/bin/swaymsg "$below"

    restore=$(${pkgs.sway}/bin/swaymsg -t get_workspaces | ${pkgs.jq}/bin/jq -r '
      map(select(.name != "mirror" and (.focused or (.visible and (.focus | length > 0))))) | sort_by(.focused)
      | map("focus output \(.output); workspace --no-auto-back-and-forth \"\(.name)\"") | join("; ")')

    ${lib.concatMapStringsSep "\n" ({ workspace, output }:
      "${pkgs.sway}/bin/swaymsg 'workspace ${workspace}, move workspace to output ${output}, focus output ${output}, workspace ${workspace}'"
    ) places}

    [ -z "$restore" ] || ${pkgs.sway}/bin/swaymsg "$restore"
  ''}";
in
{
  imports = [
    ./packages.nix
    ./services.nix
    ./sway.nix
    ./waybar.nix
    ./swaylock.nix
    ./terminal.nix
    ./shell.nix
    ./editors.nix
    ./gtk.nix
    ./media.nix
    ./git.nix
    ./ssh.nix
    ./gpg.nix
    ./rofi.nix
    ./fastfetch.nix
    ./mpv.nix
  ];

  home.username      = "parrhasius";
  home.homeDirectory = "/home/parrhasius";

  home.pointerCursor = {
    enable  = true;
    name    = "Bibata-Modern-Classic";
    package = pkgs.bibata-cursors;
    size    = 24;
    gtk.enable = true;
  };

  home.stateVersion = "25.11";

  wayland.windowManager.sway.config.input = {
    "type:tablet_tool" = {
      map_to_output = "DP-1";
    };

    "0:0:OpenTabletDriver_Virtual_Artist_Tablet" = {
      map_to_output = "DP-1";
    };

    "0:0:OpenTabletDriver_Virtual_Tablet" = {
      map_to_output = "DP-1";
    };
  };

  # Bind each output's primary workspace strictly so Sway picks 10 for DP-1 at boot:
  wayland.windowManager.sway.config.workspaceOutputAssign = [
    { workspace = "1";  output = "HDMI-A-1 eDP-1"; } # Monitor first; laptop if monitor is unplugged
    { workspace = "2";  output = "eDP-1"; }          # Second choice for laptop (used when monitor takes 1)
    { workspace = "10"; output = "DP-1"; }           # Strictly tablet (Sway auto-migrates if unplugged)
  ];

  # Ensure kanshi starts reliably with Sway on boot:
  wayland.windowManager.sway.config.startup = [
    { command = "${pkgs.systemd}/bin/systemctl --user try-restart kanshi"; always = true; }
  ];

  services.kanshi = {
    enable = true;
    systemdTarget = "sway-session.target";
    settings = [
      {
        profile.name = "all-three";
        profile.outputs = [
          { criteria = "HDMI-A-1"; position = "0,0"; }
          { criteria = "eDP-1";    position = "0,1080"; }
          { criteria = "DP-1";     position = "1920,1080"; }
        ];
        profile.exec = placeWorkspaces [
          { workspace = "2";  output = "eDP-1"; }
          { workspace = "10"; output = "DP-1"; }
          { workspace = "1";  output = "HDMI-A-1"; }
        ];
      }
      {
        profile.name = "tablet-only";
        profile.outputs = [
          { criteria = "eDP-1"; position = "0,0"; }
          { criteria = "DP-1";  position = "1920,0"; }
        ];
        profile.exec = placeWorkspaces [
          { workspace = "10"; output = "DP-1"; }
          { workspace = "1";  output = "eDP-1"; }
        ];
      }
      {
        profile.name = "monitor-only";
        profile.outputs = [
          { criteria = "HDMI-A-1"; position = "0,0"; }
          { criteria = "eDP-1";    position = "0,1080"; }
        ];
        profile.exec = placeWorkspaces [
          { workspace = "2"; output = "eDP-1"; }
          { workspace = "1"; output = "HDMI-A-1"; }
        ];
      }
      {
        profile.name = "laptop-only";
        profile.outputs = [
          { criteria = "eDP-1"; position = "0,0"; }
        ];
        profile.exec = placeWorkspaces [
          { workspace = "1"; output = "eDP-1"; }
        ];
      }
    ];
  };
}
