#!/bin/sh
set -eu

ROOT=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
BIN_DIR="$HOME/.local/bin"
CONFIG_DIR="$HOME/.config"
SYSTEMD_DIR="$CONFIG_DIR/systemd/user"
STAMP=$(date +%Y%m%d-%H%M%S)

backup_if_present() {
    target="$1"
    if [ -e "$target" ]; then
        cp -a "$target" "$target.backup-$STAMP"
        printf 'Backup: %s\n' "$target.backup-$STAMP"
    fi
}

install_file() {
    mode="$1"
    source="$2"
    target="$3"
    backup_if_present "$target"
    install -D -m "$mode" "$ROOT/$source" "$target"
    printf 'Instalado: %s\n' "$target"
}

install_file 700 bin/gamemode-ppd-profile "$BIN_DIR/gamemode-ppd-profile"
install_file 755 bin/mango-game-session "$BIN_DIR/mango-game-session"
install_file 755 bin/mango-gamepad-activity.py "$BIN_DIR/mango-gamepad-activity.py"
install_file 755 bin/mango-idle-manager "$BIN_DIR/mango-idle-manager"
install_file 700 bin/mango-idle-power "$BIN_DIR/mango-idle-power"
install_file 755 bin/mango-screensaver "$BIN_DIR/mango-screensaver"
install_file 644 systemd/user/mango-gamepad-activity.service "$SYSTEMD_DIR/mango-gamepad-activity.service"
install_file 600 config/gamemode.ini "$CONFIG_DIR/gamemode.ini"

systemctl --user daemon-reload
systemctl --user enable --now ydotool.service
systemctl --user enable --now mango-gamepad-activity.service

printf '\nInstalação concluída. O mango-idle-manager continua sendo iniciado pelo autostart do MangoWC.\n'
printf 'Revise os caminhos específicos da máquina no README antes de usar em outro computador.\n'
