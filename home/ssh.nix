{ config, pkgs, ... }:

{
  programs.ssh = {
    enable = true;
    enableDefaultConfig = false; 

    settings = {
      "github.com" = {
        HostName = "github.com";
        User = "git";
        IdentityFile = "~/.ssh/id_ed25519";
        IdentitiesOnly = true;
      };

      "github.com-old" = {
        HostName = "github.com";
        User = "git";
        IdentityFile = "~/.ssh/id_ed25519_old";
        IdentitiesOnly = true;
      };

      "*" = {
         # global defaults here
         AddKeysToAgent = "yes";
      };

    };
  };

  services.ssh-agent.enable = true;
}
