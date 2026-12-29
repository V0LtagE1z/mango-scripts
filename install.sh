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

# Migrate the standalone monitor installed before this integration was added
# to mango-scripts. Stop it before the repository-managed unit is enabled.
LEGACY_SERVICE="clonehero-session-watch.service"
LEGACY_UNIT="$SYSTEMD_DIR/$LEGACY_SERVICE"
LEGACY_MONITOR="$BIN_DIR/clonehero-session-watch"

systemctl --user disable --now "$LEGACY_SERVICE" >/dev/null 2>&1 || :

if [ -e "$LEGACY_UNIT" ]; then
    backup_if_present "$LEGACY_UNIT"
    rm -f -- "$LEGACY_UNIT"
    printf 'Serviço legado removido após backup: %s\n' "$LEGACY_UNIT"
fi

if [ -e "$LEGACY_MONITOR" ]; then
    backup_if_present "$LEGACY_MONITOR"
    rm -f -- "$LEGACY_MONITOR"
    printf 'Monitor legado removido após backup: %s\n' "$LEGACY_MONITOR"
fi

install_file 700 bin/gamemode-ppd-profile "$BIN_DIR/gamemode-ppd-profile"
install_file 755 bin/mango-game-session "$BIN_DIR/mango-game-session"
install_file 755 bin/mango-gamepad-activity.py "$BIN_DIR/mango-gamepad-activity.py"
install_file 755 bin/mango-idle-manager "$BIN_DIR/mango-idle-manager"
install_file 700 bin/mango-idle-power "$BIN_DIR/mango-idle-power"
install_file 755 bin/mango-screensaver "$BIN_DIR/mango-screensaver"
install_file 755 bin/mango-clonehero-session-watch "$BIN_DIR/mango-clonehero-session-watch"
install_file 644 systemd/user/mango-gamepad-activity.service "$SYSTEMD_DIR/mango-gamepad-activity.service"
install_file 644 systemd/user/mango-clonehero-session-watch.service "$SYSTEMD_DIR/mango-clonehero-session-watch.service"
install_file 600 config/gamemode.ini "$CONFIG_DIR/gamemode.ini"

systemctl --user daemon-reload
systemctl --user enable --now ydotool.service
systemctl --user enable --now mango-gamepad-activity.service
systemctl --user enable --now mango-clonehero-session-watch.service

printf '\nInstalação concluída. O mango-idle-manager continua sendo iniciado pelo autostart do MangoWC.\n'
printf 'O monitor do Clone Hero é iniciado automaticamente pelo systemd do usuário.\n'
printf 'Revise os caminhos específicos da máquina no README antes de usar em outro computador.\n'
