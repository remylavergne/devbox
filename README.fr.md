# Devbox

Environnement de développement Linux reproductible et isolé dans Docker, un espace de travail et des volumes persistants par projet enregistré, avec l'agent de code OMP et ses extensions.

Cibles : macOS ARM64 (principal), Linux AMD64/ARM64.

**Documentation :** [English](README.md) · Français · [Installation](INSTALL.fr.md) · [Installation (EN)](INSTALL.md)

Version actuelle : **0.1.11**.

## Démarrage rapide

Prérequis : Docker démarré, Git, Make, Bash. Node.js, Neovim ou une chaîne d'outils ne sont **pas** requis sur l'hôte.

```bash
git clone <url-du-depot> "$HOME/.local/share/devbox"
cd "$HOME/.local/share/devbox"
make install                              # construit les deux images + lien ~/.local/bin/devbox
export PATH="$HOME/.local/bin:$PATH"      # à ajouter une fois dans ~/.zshrc

devbox add myapp ~/Projects/myapp         # enregistre le chemin d'un projet
devbox -P myapp                           # Zsh dans /workspace, réseau strict par défaut
devbox -P myapp omp                       # agent OMP
```

Procédure complète : [INSTALL.fr.md](INSTALL.fr.md).

## Fonctionnement

- `bin/devbox` est un lanceur Bash côté hôte. Il résout les noms de projet depuis un registre local et démarre un conteneur éphémère (`docker run --rm -it`) à partir de l'image `devbox:local`, avec le dossier du projet enregistré monté sur `/workspace`.
- Chaque projet possède ses propres volumes Docker pour OMP (par profil), Neovim, l'état XDG et le cache. Le code reste sur l'hôte.
- Le conteneur tourne sous l'utilisateur non-root `dev` (UID/GID 1000) avec `--cap-drop ALL` et `no-new-privileges`. Aucun socket Docker, agent SSH ou `$HOME` complet n'est monté.
- Réseau : `strict` (défaut, tout passe par un proxy Squid sur un réseau Docker interne), `open` (réseau Docker normal), `offline` (aucun réseau).
- Configuration hôte dans `${XDG_CONFIG_HOME:-$HOME/.config}/devbox/` : registre des projets, `secrets.env`, `squid.conf`, skills personnels et éventuel fichier partagé OMP `models.yml`.

## Référence CLI

```text
devbox [options] [commande [arguments...]]
```

Les options se placent **avant** la commande. Tout ce qui suit la commande est transmis tel quel au processus dans le conteneur (ex. `devbox -P myapp omp --help`).

| Option | Valeurs | Défaut | Description |
|---|---|---|---|
| `-p, --profile` | `balanced`, `economy` (`eco`), `quality`, `vanilla` | `balanced` | Profil d'outils (voir Profils) |
| `-n, --network` | `strict`, `open`, `offline` | `strict` | Mode réseau |
| `-a, --approval` | `write`, `always-ask`, `always-ask-cached`, `yolo` | `write` | Mode d'approbation transmis au wrapper OMP |
| `-P, --project` | nom de projet enregistré | aucun | **Obligatoire** pour tout lancement de conteneur |
| `-h, --help` | | | Aide (sans Docker) |
| `-v, --version` | | | Version (sans Docker) |

Les options longues acceptent aussi `--option=valeur`. Un nom de projet doit correspondre à `[a-z0-9][a-z0-9_-]{0,47}`. `--` termine l'analyse des options.

Commandes :

| Commande | Description |
|---|---|
| *(aucune)* | Ouvrir Zsh dans le projet |
| `omp [args...]` | Lancer OMP (exige `-P`) |
| `<commande> [args...]` | Exécuter une commande dans le conteneur |
| `add NOM [CHEMIN]` | Enregistrer un projet (défaut : dossier courant) |
| `project list` | Lister les projets enregistrés |
| `project inspect NOM` | Afficher chemin et volumes réservés |
| `project remove NOM` | Supprimer les volumes du projet et son enregistrement |
| `proxy list\|reload\|logs\|allow DOMAINE` | Gérer le proxy Squid |
| `build` | Reconstruire `devbox:local` et `devbox-proxy:local` |
| `help`, `version` | Équivalents de `--help`, `--version` |

Exemples :

```bash
devbox add ethias /chemin/vers/depot  # ou : cd /chemin/vers/depot && devbox add ethias
devbox -P ethias                      # Zsh, profil balanced, réseau strict
devbox -P ethias -p eco -n open omp   # OMP, profil economy, réseau sans filtre
devbox -P ethias nvim .               # Neovim sur le projet
devbox -P ethias sh -c 'id; node --version'
devbox -n offline -P ethias node --version
```

## Projets

Tout lancement exige un projet enregistré dans `~/.config/devbox/projects/` (ou `$XDG_CONFIG_HOME/devbox/projects/`). Chaque entrée associe un nom à un chemin absolu canonique.

- `devbox add NOM [CHEMIN]` canonicalise le chemin. `/`, `$HOME`, les chemins contenant `:` ou un saut de ligne sont refusés.
- Un nom ne peut pas être réassigné silencieusement à un autre chemin ; relancer `add` avec le même chemin ne fait rien.
- Quel que soit le dossier courant, la racine enregistrée est montée sur `/workspace`.
- `devbox project remove NOM` demande de retaper le nom, refuse si un volume réservé est encore utilisé par un conteneur, puis supprime uniquement les volumes réservés au projet et son enregistrement. Le code source n'est jamais touché. La suppression peut être partielle si Docker échoue en cours de route.

## OMP, profils et skills

`omp` dans le conteneur est un wrapper (`/opt/devbox/bin/omp`) qui exige `DEVBOX_PROJECT` et lance le vrai binaire avec `--config=/etc/devbox/omp/permissions.yml --approval-mode=$DEVBOX_APPROVAL`. Le fichier de politique provient de `config/omp/permissions.yml` des sources Devbox, monté en lecture seule ; il ne fixe actuellement que `tools.approvalMode: write`. Ce wrapper n'est **pas une frontière de sécurité** : un appel direct au binaire ou des options CLI peuvent le contourner.

Les profils règlent les modes des extensions embarquées :

| Profil | Caveman | Ponytail | RTK |
|---|---|---|---|
| `balanced` (défaut) | `full` | `full` | activé |
| `economy` (`eco`) | `ultra` | `full` | activé |
| `quality` | `off` | `lite` | désactivé |
| `vanilla` | `off` | `off` | désactivé |

- Caveman et Ponytail sont réglés via `CAVEMAN_DEFAULT_MODE` et `PONYTAIL_DEFAULT_MODE`.
- RTK est désactivé en supprimant son extension OMP (`~/.omp/agent/extensions/rtk.ts`) du volume du profil au démarrage. Les binaires et plugins restent installés ; `vanilla` désactive les optimisations automatiques, il ne désinstalle pas les extensions.
- Le bandeau au lancement affiche les réglages demandés, pas une activation vérifiée. Le comportement dépend des versions upstream installées.
- L'état OMP est séparé par projet et par profil : volumes `devbox-project-NOM-omp-PROFIL`. Secrets, config proxy, `models.yml` et skills personnels sont communs.

Fournisseurs OMP partagés (optionnel) :

- Créer `~/.config/devbox/omp/models.yml` sur l'hôte. Monté en lecture seule sur `/home/dev/.omp/agent/models.yml`, partagé entre projets et profils. Absent, la configuration du volume OMP est utilisée.
- Partir de `config/omp/models.example.yml`, adapter le schéma et l'URL à la version OMP installée, garder `chmod 600`, et ne jamais écrire de clé dans le YAML : référencer le nom de la variable et la définir dans `secrets.env`.
- Les fournisseurs locaux sur plages IP privées sont bloqués par le proxy strict ; les tester avec `-n open` dans un projet dédié sans secrets sensibles.

Skills personnels :

- Placer des dossiers `<nom>/SKILL.md` dans `~/.config/devbox/skills/`. Le dossier est monté en lecture seule sur `/home/dev/.agents/skills`.
- Le CLI `skills` est installé dans l'image pour récupérer des skills tiers ; les inspecter avant utilisation.

## Réseau et proxy

| Mode | Comportement |
|---|---|
| `strict` (défaut) | Conteneur sur le réseau interne `devbox-internal` ; HTTP(S) via `devbox-proxy` (Squid). Aucun repli vers `open` ; le lancement s'arrête si le proxy n'est pas prêt. |
| `open` | Réseau Docker normal, sans filtrage Devbox. |
| `offline` | `--network none`. Aucune API de modèle distante ou locale. |

En strict, le lanceur :

1. Crée le réseau interne `devbox-internal` si besoin.
2. Crée le conteneur `devbox-proxy` sur le réseau bridge s'il est absent et le connecte à `devbox-internal` avec l'alias `proxy`.
3. Le démarre si arrêté, puis attend jusqu'à ~10 s que TCP `127.0.0.1:3128` réponde dans le proxy. Abandon sinon.
4. Injecte `HTTP_PROXY`, `HTTPS_PROXY` et leurs variantes minuscules, plus `NODE_USE_ENV_PROXY=1`.

La politique Squid vient de `${XDG_CONFIG_HOME:-$HOME/.config}/devbox/squid.conf`. Le lanceur copie `proxy/squid.conf` à cet emplacement uniquement s'il est absent. Politique par défaut :

- Liste blanche : `api.openai.com`, `api.anthropic.com`, `openrouter.ai`, `generativelanguage.googleapis.com`, `registry.npmjs.org`, `nodejs.org`.
- Liste noire : `.pastebin.com`, `.webhook.site`.
- Refuse les plages privées/boucle locale/link-local, les ports autres que 80/443, `CONNECT` hors 443, et tout ce qui n'est pas autorisé. Cache désactivé.
- Un `.` en préfixe dans `acl allowed dstdomain` inclut les sous-domaines.

Administration du proxy (hôte) :

```bash
devbox proxy list                  # affiche le squid.conf hôte actif
devbox proxy allow llm.example.com # ajoute un nom DNS exact, valide, recharge si actif
devbox proxy reload                # vérifie et recharge le proxy actif
devbox proxy logs                  # suit /var/log/squid/access.log dans le proxy
```

`proxy allow` accepte un nom DNS exact uniquement (pas d'URL, port, wildcard ni IP), sauvegarde le fichier, valide la config dans un conteneur jetable avec `devbox-proxy:local`, puis met à jour le fichier hôte et recharge le proxy s'il tourne. Les règles de refus restent prioritaires. Pour éditer `squid.conf` à la main :

- Éditer le fichier en place : un remplacement atomique (rename) peut laisser l'ancien inode monté, le conteneur garde alors l'ancienne config. En cas de doute, recréer le proxy : `docker rm -f devbox-proxy` (recréé au prochain lancement strict).
- Lancer `devbox proxy reload`. Les changements affectent toutes les sessions strict. Ne pas modifier depuis plusieurs terminaux simultanément.
- Les logs Squid peuvent contenir des URL et données sensibles.

Vérifications rapides :

```bash
devbox -P myapp -n strict curl -sI --max-time 10 https://registry.npmjs.org | head -1   # autorisé → 200
devbox -P myapp -n strict curl -sI --max-time 10 https://github.com | head -1           # refusé → 403
docker network inspect devbox-internal --format 'Internal={{.Internal}}'                # true
```

## Configuration hôte et secrets

```text
~/.config/devbox/            # ou $XDG_CONFIG_HOME/devbox
├── projects/NOM             # un fichier par projet : chemin absolu canonique
├── secrets.env              # optionnel, injecté via docker run --env-file
├── omp/models.yml           # optionnel, monté en lecture seule (fournisseurs partagés)
├── skills/NOM/SKILL.md      # optionnel, monté en lecture seule
└── squid.conf               # créé depuis proxy/squid.conf au premier usage
```

Clés d'API (`secrets.env`) :

```bash
CFG="${XDG_CONFIG_HOME:-$HOME/.config}/devbox"
mkdir -p "$CFG"
(umask 077; touch "$CFG/secrets.env")
$EDITOR "$CFG/secrets.env"
```

Format `NOM=valeur`, sans `export` ; voir `secrets.env.example`. Seules les variables de ce fichier sont transmises — les variables exportées sur l'hôte ne le sont pas. Elles sont injectées dans l'environnement, donc lisibles par tous les processus du conteneur. Pour lancer sans secrets, renommer temporairement le fichier (pas encore de `--no-secrets`).

```bash
mv "$CFG/secrets.env" "$CFG/secrets.env.disabled"
# ... essais ...
mv "$CFG/secrets.env.disabled" "$CFG/secrets.env"
```

## Outils inclus

| Catégorie | Outils |
|---|---|
| Shell | Zsh, complétion native, autosuggestions, syntax highlighting, zoxide |
| JavaScript | fnm, Node.js LTS, npm, Bun |
| Python | Python 3, uv |
| Édition | Neovim (release upstream, `NVIM_VERSION=stable` au build) |
| Recherche | ripgrep (`rg`), fd, fzf |
| Fichiers | bat, eza, tree |
| Données | jq, yq |
| Réseau | curl, wget, Git |
| Compilation | GCC, G++, Make, pkg-config, shellcheck, shfmt, tmux |
| Navigateur | Chromium + fonts-liberation (`CHROME_BIN=/usr/bin/chromium`) |
| IA | OMP, RTK, Caveman, Ponytail, CLI `skills` |

Neovim utilise `$HOME/.config/nvim` de l'hôte s'il existe (monté en lecture seule), sinon le fallback minimal de l'image (`config/nvim/init.lua`). Ce n'est pas une distribution IDE complète ; plugins/LSP Linux à installer dans le conteneur (persistés dans les volumes du projet).

Arguments de build : `OMP_VERSION` (défaut `latest`), `NVIM_VERSION` (défaut `stable`), `TARGETARCH` (`arm64` ou `amd64`, fourni par Docker buildx).

## Persistance et volumes

Volumes par projet (créés au premier usage) :

| Volume | Chemin dans le conteneur |
|---|---|
| `devbox-project-NOM-omp-balanced` / `-economy` / `-quality` / `-vanilla` | `/home/dev/.omp` |
| `devbox-project-NOM-nvim` | `/home/dev/.local/share/nvim` |
| `devbox-project-NOM-state` | `/home/dev/.local/state` (dont historique Zsh) |
| `devbox-project-NOM-cache` | `/home/dev/.cache` |

État global : volume `devbox-fnm` (`/home/dev/.local/share/fnm`, versions Node partagées), images, conteneur `devbox-proxy`, réseau `devbox-internal`, et tout `~/.config/devbox/`.

Seuls les chemins montés persistent. Les fichiers du projet et `node_modules` restent sur l'hôte. Les anciens volumes par utilisateur ne sont ni migrés ni supprimés automatiquement ; utiliser `devbox project remove` pour supprimer des volumes de projet.

## Mise à jour

```bash
cd "$HOME/.local/share/devbox"
git status --short && git pull --ff-only
make install
```

- Sauvegarder `secrets.env`, `models.yml`, skills privés et les volumes importants.
- Ne pas supprimer les volumes pour une mise à jour ordinaire.
- Si l'image ou l'entrypoint du proxy change, recréer le proxy après fermeture des sessions strict : `docker rm -f devbox-proxy` (recréé au prochain lancement strict).
- La configuration dans `~/.config/devbox/` est conservée. Le `squid.conf` existant n'est jamais écrasé automatiquement : comparer avec `proxy/squid.conf` et fusionner volontairement.

## Maintenance et dépannage

```bash
devbox --version
devbox --help
docker volume ls --filter name=devbox-
docker ps --format 'table {{.Names}}\t{{.Image}}\t{{.Networks}}'
docker logs --tail 100 devbox-proxy
docker exec devbox-proxy tail -n 50 /var/log/squid/access.log
```

| Symptôme | Vérification |
|---|---|
| `devbox: command not found` | `~/.local/bin` dans `PATH` ; le lien pointe vers `~/.local/share/devbox/bin/devbox`. |
| Projet manquant | `devbox add NOM CHEMIN` ; le chemin doit exister et être canonicalisable. |
| Erreur Docker | Docker Desktop/Engine démarré ; permissions du daemon sous Linux. |
| Internet refusé en strict | Mode, liste blanche `squid.conf`, `devbox proxy logs` ; certains clients ignorent `HTTP(S)_PROXY`. |
| Proxy indisponible | `docker logs devbox-proxy` ; fermer les sessions, `docker rm -f devbox-proxy`, relancer en strict. |
| Échec sandbox Chromium | Diagnostiquer la restriction Docker ; ne pas ajouter `--no-sandbox` en masse. |
| Permissions dans le workspace | UID/GID hôte Linux alignés sur UID 1000 du conteneur ; pas de `chmod 777`. |
| Échec en CI | Le lanceur passe toujours `-it` ; un TTY est actuellement requis. |
| OMP ne démarre pas | Vérifier volumes/extensions avec `omp --version` ; l'entrypoint nettoie l'ancien `network-guard.ts` et `rtk.ts` du profil désactivé. |

## Sécurité et limites

- Conteneur : utilisateur non-root `dev`, `--cap-drop ALL`, `no-new-privileges`, aucun socket Docker/clé SSH/`$HOME` complet.
- Le projet est monté en lecture-écriture, `.git` inclus. Config Neovim et skills hôte en lecture seule.
- Les secrets sont des variables d'environnement lisibles par les processus et plugins. Les modes d'approbation OMP sont indicatifs, pas une frontière d'isolation.
- Squid est un proxy allowlist HTTP/HTTPS statique, ni DLP ni pare-feu par conteneur : les conteneurs strict partagent `devbox-internal` ; DNS, domaines autorisés, redirections et réseau Docker Desktop ne sont pas durcis. Les destinations locales/privées sont refusées en strict.
- Éviter les sessions concurrentes d'un même projet/profil et les installations fnm concurrentes. Le démarrage concurrent à froid du proxy n'est pas validé.
- Le build télécharge des installateurs et versions flottantes (`OMP_VERSION=latest`, `NVIM_VERSION=stable`, etc.) : reproductibilité de configuration, pas bit-à-bit.
- Prototype : ne pas l'utiliser avec un agent non fiable ou des secrets sensibles.

Non implémenté : `devbox doctor`, `devbox update`, `devbox clean`, `devbox --no-secrets`, `devbox --port`, approbation réseau dynamique.

Voir [SKILL.md](SKILL.md) pour le contrat d'architecture/maintenance détaillé utilisé par les agents.
