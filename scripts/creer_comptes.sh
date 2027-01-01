#!/bin/bash
#
# creer_comptes.sh — Création automatique des comptes étudiants
# Version 3 : création des groupes et des répertoires de groupe
#

set -euo pipefail

# --- Vérifications ---
if [[ $EUID -ne 0 ]]; then
    echo "Erreur : ce script doit être lancé en root (utilisez sudo)." >&2
    exit 1
fi

if [[ $# -ne 1 ]]; then
    echo "Usage : $0 <fichier.csv>" >&2
    exit 2
fi

csv="$1"

if [[ ! -f "$csv" ]]; then
    echo "Erreur : le fichier '$csv' n'existe pas." >&2
    exit 2
fi

if [[ ! -r "$csv" ]]; then
    echo "Erreur : le fichier '$csv' n'est pas lisible." >&2
    exit 2
fi

# --- Répertoire racine des groupes ---
groupes_dir="/srv/groupes"
mkdir -p "$groupes_dir"

# --- Lecture du CSV ---
tail -n +2 "$csv" | while IFS=';' read -r login nom prenom groupe || [[ -n "$login" ]]; do
    groupe="${groupe%$'\r'}"

    if [[ -z "$login" ]]; then
        continue
    fi

    echo "--- Étudiant : $login ($prenom $nom) - groupe $groupe ---"

    # 1. Créer le groupe s'il n'existe pas
    if getent group "$groupe" >/dev/null; then
        echo "  Groupe '$groupe' existe déjà."
    else
        groupadd "$groupe"
        echo "  Groupe '$groupe' créé."
    fi

    # 2. Créer le répertoire de groupe avec SGID
    rep_groupe="$groupes_dir/$groupe"
    if [[ ! -d "$rep_groupe" ]]; then
        mkdir -p "$rep_groupe"
        chown root:"$groupe" "$rep_groupe"
        chmod 2770 "$rep_groupe"
        echo "  Répertoire '$rep_groupe' créé (droits 2770, SGID)."
    else
        echo "  Répertoire '$rep_groupe' existe déjà."
    fi
done
