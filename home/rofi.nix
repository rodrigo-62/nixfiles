{ pkgs, ... }:

{
  programs.rofi = {
    enable  = true;
    package = pkgs.rofi;
    plugins = [ pkgs.rofi-calc ]; # calculator, in mod+s

    settings.font = "DM Sans";
    theme = ./rofi/deep-purple.rasi;
  };

  xdg.configFile."rofi/rofidmenu.rasi".source = ./rofi/rofidmenu.rasi;
}
