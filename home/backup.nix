{ config, pkgs, ... }:

# Encrypted backups of the home folder to the external drive "Elements".
# They run when the drive is connected, and daily while it stays connected.
#
# The password is in ~/.config/restic/elements-password. Keep a copy somewhere
# else: without it, the backups can't be opened.
#
# List backups:    restic-elements snapshots
# Restore a file:  restic-elements restore latest --target ~/restored --include ~/vault/note.md
let
  home   = config.home.homeDirectory;
  drive  = "/run/media/${config.home.username}/Elements";
  stamp  = "${config.xdg.stateHome}/last-backup"; # modified after every successful backup
  notify = "${pkgs.coreutils}/bin/timeout 5 ${pkgs.libnotify}/bin/notify-send";
in
{
  services.restic = {
    enable = true;
    backups.elements = {
      repository   = "${drive}/restic-backup";
      passwordFile = "${home}/.config/restic/elements-password";

      paths = [ home ];
      exclude = [
        # caches and things that can be downloaded again
        "${home}/.cache"
        "${home}/.npm"
        "${home}/.platformio"
        "${home}/.local/share/pnpm"
        "${home}/.config/**/Cache"
        "${home}/.config/**/Code Cache"
        "${home}/.config/**/GPUCache"
        "node_modules"

        "${home}/.local/share/Trash"
        "${home}/.local/share/waydroid" # belongs to Android, not readable
      ];
      extraBackupArgs = [ "--one-file-system" ];

      pruneOpts = [ "--keep-daily 7" "--keep-weekly 5" "--keep-monthly 12" ];
      runCheck  = true;

      timerConfig = { OnCalendar = "daily"; Persistent = true; };

      backupPrepareCommand = ''
        ${notify} "Backup started" "Please keep Elements connected." || true
      '';
      backupCleanupCommand = ''
        if [ "$SERVICE_RESULT" = success ]; then
          touch ${stamp}
          ${notify} "Backup finished" "You can unmount Elements now." || true
        else
          ${notify} -u critical "Backup failed" "See: journalctl --user -u restic-backups-elements" || true
        fi
      '';
    };
  };

  systemd.user.services.restic-backups-elements = {
    Unit.ConditionPathIsMountPoint = drive;
    Install.WantedBy = [ "run-media-${config.home.username}-Elements.mount" ]; # when it's connected
    Service = {
      Nice = 10;
      IOSchedulingClass = "idle";
    };
  };

  # Remind me if there hasn't been a backup for two weeks
  systemd.user.services.backup-reminder = {
    Unit.Description = "Reminder to connect the backup drive";
    Service = {
      Type = "oneshot";
      ExecStart = pkgs.writeShellScript "backup-reminder" ''
        [ -n "$(${pkgs.findutils}/bin/find ${stamp} -mtime -14 2> /dev/null)" ] ||
          ${notify} -u critical "No backup for two weeks" "Connect Elements to make one."
      '';
    };
  };
  systemd.user.timers.backup-reminder = {
    Unit.Description = "Reminder to connect the backup drive";
    Timer = { OnStartupSec = "10min"; OnUnitActiveSec = "1d"; };
    Install.WantedBy = [ "timers.target" ];
  };
}
