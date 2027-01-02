#!/bin/bash
#
# creer_comptes.sh — Création automatique des comptes étudiants
# Version finale + bonus : option -h et validation des logins
#
# Usage : sudo ./creer_comptes.sh [-n] [-h] <fichier.csv>
#   -n : mode simulation (affiche ce qui serait fait, sans rien modifier)
#   -h : affiche cette aide et quitte
#

set -euo pipefail

# ============================================================
# Fonction d'aide
# ============================================================
usage() {
    cat <<'EOF'
Usage : creer_comptes.sh [-n] [-h] <fichier.csv>

Crée les comptes étudiants à partir d'un fichier CSV (séparateur ;).

Options :
  -n    Mode simulation : affiche ce qui serait fait, sans rien modifier.
  -h    Affiche cette aide et quitte.

Format du CSV attendu (avec ligne d'en-tête) :
  login;nom;prenom;groupe
  salaoui;Alaoui;Sara;gi1

Règles de validation des logins :
  - lettres minuscules et chiffres uniquement
  - longueur entre 3 et 16 caractères

Fichiers produits :
  - Journal : /var/log/creer_comptes.log
  - Identifiants initiaux : /root/identifiants_initiaux.csv (lisible par root uniquement)
  - Répertoires de groupe : /srv/groupes/<groupe> (droits 2770, SGID)

Codes de sortie :
  0  Succès
  1  Le script n'est pas lancé en root
  2  Argument manquant ou fichier CSV invalide/illisible
EOF
    exit 0
}

# ============================================================
# 1. Vérifications d'exécution
# ============================================================
if [[ $EUID -ne 0 ]]; then
    echo "Erreur : ce script doit être lancé en root (utilisez sudo)." >&2
    exit 1
fi

# Analyse des options
simulation=0
while [[ "${1:-}" == -* ]]; do
    case "$1" in
        -n) simulation=1; shift ;;
        -h|--help) usage ;;
        *) echo "Option inconnue : $1" >&2; usage ;;
    esac
done

if [[ $# -ne 1 ]]; then
    echo "Usage : $0 [-n] [-h] <fichier.csv>" >&2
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

touch "$journal"

log() {
    echo "$(date '+%Y-%m-%d %H:%M:%S') | $*" >> "$journal"
}

log "===== Début du script (simulation=$simulation) ====="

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

    # Sauter l'en-tête
    if [[ "$login" == "login" ]]; then
        continue
    fi

    # Nettoyage des \r éventuels (CSV Windows)
    login="${login%$'\r'}"
    nom="${nom%$'\r'}"
    prenom="${prenom%$'\r'}"
    groupe="${groupe%$'\r'}"

    # Ignorer les lignes vides
    if [[ -z "$login" ]]; then
        continue
    fi

    echo "--- Étudiant : $login ($prenom $nom) - groupe $groupe ---"

    # --- Validation du format du login (BONUS) ---
    if [[ ! "$login" =~ ^[a-z0-9]{3,16}$ ]]; then
        echo "  ERREUR : login invalide '$login' (attendu : minuscules et chiffres, 3 à 16 caractères)." >&2
        log "Compte $login : login invalide, ignoré"
        nb_erreurs=$((nb_erreurs + 1))
        continue
    fi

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

            mdp="$(openssl rand -base64 12)"
            echo "$login:$mdp" | chpasswd
            echo "$login;$mdp" >> "$identifiants"

            chage -d 0 "$login"
            chmod 700 "/home/$login"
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
