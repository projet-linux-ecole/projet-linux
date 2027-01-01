#!/bin/bash
#
# nettoyer.sh — Supprime les comptes étudiants créés lors des tests
# Usage : sudo ./nettoyer.sh
#

set -euo pipefail

for login in salaoui ybenali achraibi sidrissi otazi; do
    if id "$login" &>/dev/null; then
        echo "Suppression de $login"
        userdel -r "$login" 2>/dev/null || true
    else
        echo "$login n'existe pas (déjà supprimé)"
    fi
done

for grp in gi1 gi2; do
    if getent group "$grp" >/dev/null; then
        groupdel "$grp" 2>/dev/null || echo "Groupe $grp non vide, conservé"
    fi
done

echo "Nettoyage terminé."
