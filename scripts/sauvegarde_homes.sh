#!/bin/bash

# Vérifier root
if [[ $EUID -ne 0 ]]; then
    echo "Erreur : ce script doit être lancé en root." >&2
    exit 1
fi

BACKUP_DIR="/var/backups/etudiants"
LOG="/var/log/sauvegarde_etudiants.log"
DATE=$(date '+%Y-%m-%d %H:%M:%S')
STAMP=$(date '+%Y%m%d-%H%M%S')
ARCHIVE="$BACKUP_DIR/etudiants_$STAMP.tar.gz"

log() {
    echo "[$DATE] $*" >> "$LOG"
}

mkdir -p "$BACKUP_DIR"
log "Début de la sauvegarde"

if tar -czf "$ARCHIVE" /home /srv/groupes 2>/dev/null; then
    log "Archive créée : $ARCHIVE"
    echo "Sauvegarde créée : $ARCHIVE"
else
    log "ERREUR : échec de la création de l'archive"
    echo "Erreur lors de la création de l'archive." >&2
    exit 1
fi

# Rétention : garder les 7 archives les plus récentes
count=$(ls -1 "$BACKUP_DIR"/etudiants_*.tar.gz 2>/dev/null | wc -l)
if [[ "$count" -gt 7 ]]; then
    ls -1t "$BACKUP_DIR"/etudiants_*.tar.gz | tail -n +8 | while read -r old; do
        rm -f "$old"
        log "Ancienne archive supprimée : $old"
    done
fi

log "Fin de la sauvegarde"
echo "Sauvegarde terminée. Archives conservées : $(ls -1 "$BACKUP_DIR"/etudiants_*.tar.gz 2>/dev/null | wc -l)"
