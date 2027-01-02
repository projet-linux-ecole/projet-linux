#!/bin/bash
#
# creer_comptes.sh — Création automatique des comptes étudiants
# Version finale : comptes, mots de passe, journal, identifiants, simulation, bilan
#
# Usage : sudo ./creer_comptes.sh [-n] <fichier.csv>
#   -n : mode simulation (affiche ce qui serait fait, sans rien modifier)
#

set -euo pipefail

# ============================================================
# 1. Vérifications d'exécution
# ============================================================
if [[ $EUID -ne 0 ]]; then
    echo "Erreur : ce script doit être lancé en root (utilisez sudo)." >&2
    exit 1
fi

# Option -n (simulation)
simulation=0
if [[ "${1:-}" == "-n" ]]; then
    simulation=1
    shift
fi

if [[ $# -ne 1 ]]; then
    echo "Usage : $0 [-n] <fichier.csv>" >&2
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

# ============================================================
# 2. Fichiers système (journal + identifiants)
# ============================================================
journal="/var/log/creer_comptes.log"
identifiants="/root/identifiants_initiaux.csv"
groupes_dir="/srv/groupes"

# Journal : créer le fichier s'il n'existe pas
touch "$journal"

# Fonction de journalisation horodatée
log() {
    echo "$(date '+%Y-%m-%d %H:%M:%S') | $*" >> "$journal"
}

log "===== Début du script (simulation=$simulation) ====="

# Identifiants : créer avec droits root uniquement (600)
if [[ $simulation -eq 0 ]]; then
    (
        umask 077
        touch "$identifiants"
        chown root:root "$identifiants"
        chmod 600 "$identifiants"
    )
fi

# ============================================================
# 3. Compteurs pour le bilan
# ============================================================
nb_crees=0
nb_ignores=0
nb_erreurs=0

# ============================================================
# 4. Lecture du CSV
# ============================================================
while IFS=';' read -r login nom prenom groupe || [[ -n "$login" ]]; do

    # Sauter l'en-tête (première ligne)
    if [[ "$login" == "login" ]]; then
        continue
    fi

    # Nettoyage du \r éventuel (fichier venant de Windows)
    groupe="${groupe%$'\r'}"
    nom="${nom%$'\r'}"
    prenom="${prenom%$'\r'}"
    login="${login%$'\r'}"

    # Ignorer les lignes vides
    if [[ -z "$login" ]]; then
        continue
    fi

    echo "--- Étudiant : $login ($prenom $nom) - groupe $groupe ---"

    # --- Groupe ---
    if getent group "$groupe" >/dev/null; then
        echo "  Groupe '$groupe' existe déjà."
        log "Groupe $groupe : déjà existant"
    else
        if [[ $simulation -eq 1 ]]; then
            echo "  [SIMULATION] groupadd $groupe"
        else
            groupadd "$groupe"
            echo "  Groupe '$groupe' créé."
            log "Groupe $groupe : créé"
        fi
    fi

    # --- Répertoire de groupe (Partie B) ---
    rep_groupe="$groupes_dir/$groupe"
    if [[ ! -d "$rep_groupe" ]]; then
        if [[ $simulation -eq 1 ]]; then
            echo "  [SIMULATION] mkdir $rep_groupe + chown root:$groupe + chmod 2770"
        else
            mkdir -p "$rep_groupe"
            chown root:"$groupe" "$rep_groupe"
            chmod 2770 "$rep_groupe"
            echo "  Répertoire '$rep_groupe' créé (2770, SGID)."
            log "Répertoire $rep_groupe : créé (2770, SGID)"
        fi
    else
        echo "  Répertoire '$rep_groupe' existe déjà."
    fi

    # --- Compte utilisateur ---
    if id "$login" &>/dev/null; then
        echo "  Compte '$login' existe déjà — ignoré."
        log "Compte $login : déjà existant, ignoré"
        nb_ignores=$((nb_ignores + 1))
        continue
    fi

    if [[ $simulation -eq 1 ]]; then
        echo "  [SIMULATION] useradd -m -s /bin/bash -g $groupe -c \"$prenom $nom\" $login"
        echo "  [SIMULATION] mot de passe aléatoire + chage -d 0 + chmod 700 /home/$login"
        nb_crees=$((nb_crees + 1))
    else
        if useradd -m -s /bin/bash -g "$groupe" -c "$prenom $nom" "$login" 2>>"$journal"; then
            echo "  Compte '$login' créé."
            log "Compte $login : créé (groupe $groupe)"

            # Mot de passe aléatoire
            mdp="$(openssl rand -base64 12)"
            echo "$login:$mdp" | chpasswd
            echo "$login;$mdp" >> "$identifiants"

            # Forcer le changement à la première connexion
            chage -d 0 "$login"

            # Droits du home à 700
            chmod 700 "/home/$login"

            # umask 002 dans le profil pour que le groupe puisse modifier
            echo "umask 002" >> "/home/$login/.bashrc"

            nb_crees=$((nb_crees + 1))
            echo "  Mot de passe généré et changement forcé."
        else
            echo "  ERREUR lors de la création de '$login'." >&2
            log "Compte $login : ERREUR de création"
            nb_erreurs=$((nb_erreurs + 1))
        fi
    fi

done < "$csv"

# ============================================================
# 5. Bilan final
# ============================================================
echo ""
echo "===== BILAN ====="
echo "Comptes créés   : $nb_crees"
echo "Comptes ignorés : $nb_ignores"
echo "Erreurs         : $nb_erreurs"

log "Bilan : créés=$nb_crees ignorés=$nb_ignores erreurs=$nb_erreurs"
log "===== Fin du script ====="

exit 0
