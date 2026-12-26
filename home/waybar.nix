{ pkgs, ... }:

let
  t = import ./theme.nix;

  powerMenuScript = pkgs.writeShellScript "rofi-power-menu" ''
    entries="   Shutdown\n   Reboot\n   Suspend\n   Lock\n   Log out"
    
    theme_overrides='
      window { width: 270px; }
      listview { lines: 5; columns: 1; scrollbar: false; spacing: 6px; }
      element { padding: 8px 12px; }
    '
    
    selected=$(echo -e "$entries" | rofi -dmenu -i -p "Power" -theme-str "$theme_overrides")
    
    case $selected in
      "   Shutdown") exec systemctl poweroff;;
      "   Reboot") exec systemctl reboot;;
      "   Suspend") exec systemctl suspend;;
      "   Lock") exec swaylock;;
      "   Log out") exec swaymsg exit;;
    esac
  '';

  # "rec" while recording the screen (mod+Shift+r), "mirror" while mirroring (mod+m)
  activityStatus = pkgs.writeShellScript "waybar-activity" ''
    words=()
    if ${pkgs.procps}/bin/pgrep -f "^[^ ]*gpu-screen-recorder -w" > /dev/null; then
      [ -f "$XDG_RUNTIME_DIR/screen-record-paused" ] && words+=(paused) || words+=(rec)
    fi
    ${pkgs.procps}/bin/pgrep -x wl-mirror > /dev/null && words+=(mirror)
    echo "''${words[*]}"
  '';

  # cmus: "Artist - Title" (or what is known of it), hidden when stopped or not running
  cmusNowPlaying = pkgs.writeShellScript "waybar-cmus" ''
    # time limit, so a frozen cmus can't freeze the module
    info=$(${pkgs.coreutils}/bin/timeout 2 ${pkgs.cmus}/bin/cmus-remote -Q 2> /dev/null)

    status="" file="" stream="" artist="" albumartist="" title=""
    while IFS= read -r line; do
      case "$line" in
        "status "*)          status="''${line#status }" ;;
        "file "*)            file="''${line#file }" ;;
        "stream "*)          stream="''${line#stream }" ;;
        "tag artist "*)      artist="''${line#tag artist }" ;;
        "tag albumartist "*) albumartist="''${line#tag albumartist }" ;;
        "tag title "*)       title="''${line#tag title }" ;;
      esac
    done <<< "$info"

    ${pkgs.jq}/bin/jq -n -c \
      --arg status "$status" --arg file "$file" --arg stream "$stream" \
      --arg artist "$artist" --arg albumartist "$albumartist" --arg title "$title" '
      def clean: gsub("^\\s+|\\s+$"; "");
      ($title | clean) as $title
      | ($stream | clean) as $stream
      | ([$artist, $albumartist] | map(clean) | map(select(. != "")) | first // "") as $artist
      # the file name, for files without tags (and radio stations that send nothing)
      | ($file | sub("/+$"; "") | split("/") | last // ""
         | sub("\\.(mp3|flac|ogg|oga|opus|m4a|aac|alac|wav|wma|ape|wv|mpc|aiff?|mka|mp4|webm)$"; ""; "i")) as $name
      | if $stream != "" then $stream   # radio: the station sends "Artist - Song" itself
        elif $title != "" and $artist != "" then "\($artist) - \($title)"
        elif $title != "" then $title
        elif $artist != "" then $artist
        else $name end
      | . as $label
      | if $status == "" or $status == "stopped" or $label == "" then
          { text: "", class: "stopped" }
        else
          { text: (if ($label | length) > 42 then $label[0:39] + "..." else $label end),
            tooltip: $label,
            class: (if $status == "playing" then "playing" else "paused" end) }
        end'
  '';

in
{
  programs.waybar = {
    enable   = true;
    settings = [
      # BAR 1: MAIN (laptop)
      {
        name          = "main";
        output        = "eDP-1";
        
        layer         = "top";
        position      = "bottom";
        height        = 28;
        spacing       = 1;
        margin-bottom = 0;

        modules-left   = [ "sway/workspaces" ];
        modules-center = [];
        modules-right  = [
          "custom/activity" "custom/cmus" "cpu" "memory" "pulseaudio" "battery" "clock" "custom/power"
        ];

        "custom/activity" = {
          exec     = "${activityStatus}";
          interval = 2;
          tooltip  = false;
        };

        "sway/workspaces" = {
          disable-scroll = true;
          all-outputs    = false;
          format         = "{name}";
        };

        cpu = {
          interval = 2;
          format   = "CPU {usage}%";
          tooltip  = false;
        };

        memory = {
          interval = 2;
          format   = "RAM {percentage}%";
          tooltip  = false;
        };

        battery = {
          interval        = 30;
          format          = "{icon} {capacity}%";
          format-charging = " {capacity}%";
          format-full     = " {capacity}%";
          format-icons    = [ "" "" "" "" "" ];
          states          = { warning = 30; critical = 15; };
        };

        pulseaudio = {
          format       = "VOL {volume}%";
          format-muted = "muted";
          on-click     = "pavucontrol";
          scroll-step  = 5;
        };

        clock = {
          interval       = 60;
          format         = "{:%a %d %b %H:%M}";
          locale         = "en_US.UTF-8";
          tooltip-format = "{calendar}";
        };

        "custom/power" = {
          format   = "";
          on-click = "${powerMenuScript}";
          tooltip  = false;
        };

        "custom/cmus" = {
          exec        = "${cmusNowPlaying}";
          interval    = 3;
          return-type = "json";
          on-click    = "${pkgs.cmus}/bin/cmus-remote -u";
          tooltip     = true;
	  escape      = true;
        };
      }

      # BAR 2: SIDE MONITORS
      {
        name          = "minimal";
        output        = [ "HDMI-A-1" "DP-1" ]; 
        
        layer         = "top";
        position      = "bottom";
        height        = 28;
        spacing       = 1;
        margin-bottom = 0;

        modules-left   = [ "sway/workspaces" ];
        modules-center = [];
        modules-right = [ "custom/activity" "clock" ];

        "custom/activity" = {
          exec     = "${activityStatus}";
          interval = 2;
          tooltip  = false;
        };

        "sway/workspaces" = {
          disable-scroll = true;
          all-outputs    = false;
          format         = "{name}";
        };

        clock = {
          interval       = 60;
          format         = "{:%H:%M}"; 
          locale         = "en_US.UTF-8";
          tooltip-format = "{calendar}";
        };
      }
    ];
    
    style = ''
      @define-color fg     #${t.white};
      @define-color dim    #${t.grey};
      @define-color accent #${t.purple};
      @define-color brown  #${t.yellowbrown};
      @define-color urgent #${t.urgentred};

      * {
        border:        none;
        border-radius: 0;
        font-family:   "DM Sans",  "Inter", "FiraCode Nerd Font Mono";
        font-size:     13px;
        min-height:    0;
      }

      window#waybar {
        margin:           0;
        border-top:       1px solid #3D383D;
        background-color: #000000;
        color:            @fg;
      }

      #workspaces button {
        padding:          0 7px;
        background-color: transparent;
        background-image: none;
        color:            @dim;
        border-bottom:    2px solid transparent;
        transition:       all 0.2s ease;
        box-shadow:       none;
      }

      #workspaces button:hover {
        background-color: #3a3740;
        background-image: none;
        color:            @accent;
        box-shadow:       none;
        border-bottom:    2px solid @brown;
      }

      #workspaces button.focused,
      #workspaces button.active {
        background-color: #32303a;
        background-image: none;
        color:            #d4c8da;
        border-bottom:    3px solid @accent;
        box-shadow:       none;
      }

      #workspaces button.urgent {
        background-color: @urgent;
        background-image: none;
        color:            #e8e6f0;
        box-shadow:       none;
      }

      #cpu, #memory, #battery,
      #pulseaudio, #clock, #custom-power {
        padding:     1px 7px 0px 7px;
        color:       @fg;
        font-family: "FiraCode Nerd Font", "FiraCode Nerd Font Mono", "Inter";
        font-size:   15px;
      }

      #custom-activity {
        padding:   1px 7px 0px 7px;
        font-size: 13px;
        color:     @urgent;
      }

      #custom-cmus {
        padding:    1px 7px 0px 7px;
        font-size:  13px;
        transition: color 0.2s ease;
      }

      #custom-cmus.playing { color: @fg; }
      #custom-cmus.paused  { color: @dim; }

      #custom-cmus:hover {
        color: @accent;
      }

      #cpu {
        border-left:  1px solid #3a373e;
        padding-left: 11px;
      }

      #pulseaudio { color: #95aec7; }
      #battery    { color: #95c7ae; }
      #clock      { color: @fg; }

      #battery.warning  { color: @brown; }
      #battery.critical {
        color:            @fg;
        background-color: @urgent;
      }

      tooltip {
        background-color: #000000;
        border:           1px solid #2e2a2e;
        border-radius:    6px;
      }

      tooltip > label {
        color:   @fg;
        padding: 4px 8px;
      }

      #custom-power {
        color:         @fg;
        padding-left:  11px;
        padding-right: 15px;
        margin-left:   4px;
        border-left:   1px solid #3a373e;
        transition:    color 0.2s ease;
      }

      #custom-power:hover {
        color: @accent;
      }

    '';
  };

}
