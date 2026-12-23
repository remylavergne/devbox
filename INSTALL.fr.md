# Installer Devbox

**Documentation :** [Readme](README.fr.md) · [English](README.md) · Français · [Installation (EN)](INSTALL.md)

Devbox tourne dans sa propre image Docker : les seuls prérequis hôte sont Docker, Git, Make et Bash. Version 0.1.11.

## 1. Prérequis

- **Docker Desktop** (macOS) ou **Docker Engine** (Linux), démarré.
- **Git** et **make**.
- Un terminal Bash (le lanceur est en Bash).
- Accès Internet pendant la construction des images (paquets Debian, Neovim, Bun, fnm, Node, uv, zoxide, OMP, RTK, Caveman, Ponytail, Chromium). Un VPN d'entreprise peut gêner le build ; le proxy Devbox ne filtre pas les builds Docker.

Vérifications :

```bash
git --version
make --version
docker version
docker info
```

macOS : `xcode-select --install` fournit Git et make si absents.
Linux : votre utilisateur doit pouvoir accéder au daemon Docker ; aucun socket Docker n'est monté dans Devbox.

UID/GID du conteneur : `dev` = `1000:1000`. Sur un hôte Linux avec un autre UID, les fichiers des projets montés peuvent ne pas être modifiables. Aligner les propriétaires plutôt que d'élargir les permissions.

## 2. Récupérer les sources

### Option A — Clone Git (recommandé)

```bash
mkdir -p "$HOME/.local/share" "$HOME/.local/bin"
git clone <url-du-depot> "$HOME/.local/share/devbox"
cd "$HOME/.local/share/devbox"
```

Dépôt privé : utiliser l'authentification Git habituelle ; le dossier de travail reste `~/.local/share/devbox`.

### Option B — Depuis une archive extraite

Depuis le dossier extrait contenant le `Dockerfile` :

```bash
mkdir -p "$HOME/.local/share/devbox" "$HOME/.local/bin"
rsync -a ./ "$HOME/.local/share/devbox/"
cd "$HOME/.local/share/devbox"
```

`rsync -a` copie les fichiers cachés et conserve les permissions. Quoter les chemins contenant des espaces. Le dossier permanent doit rester en place : le lien `devbox` et le lanceur remontent jusqu'à lui.

## 3. Construire et installer le lanceur

```bash
make install
```

Cela exécute `./bin/devbox build`, qui construit :

- `devbox:local` (environnement Debian Trixie, OMP + extensions),
- `devbox-proxy:local` (image du proxy Squid),

puis crée le lien `~/.local/bin/devbox` → `~/.local/share/devbox/bin/devbox`.

Pour créer ou réparer uniquement le lien, sans reconstruire les images :

```bash
mkdir -p "$HOME/.local/bin"
ln -sfn "$HOME/.local/share/devbox/bin/devbox" "$HOME/.local/bin/devbox"
ls -l "$HOME/.local/bin/devbox"
```

Si un fichier ordinaire existe déjà à `~/.local/bin/devbox`, le sauvegarder d'abord.

## 4. Ajouter `~/.local/bin` au PATH

Ajouter une fois dans `~/.zshrc` (ou le profil de votre shell) :

```zsh
export PATH="$HOME/.local/bin:$PATH"
```

Ouvrir un nouveau terminal ou recharger :

```bash
source ~/.zshrc
command -v devbox
devbox --version     # Devbox 0.1.11
devbox --help
```

## 5. Configurer les secrets

Dossier de config hôte : `${XDG_CONFIG_HOME:-$HOME/.config}/devbox`, soit `~/.config/devbox`.

```bash
CFG="${XDG_CONFIG_HOME:-$HOME/.config}/devbox"
mkdir -p "$CFG/omp" "$CFG/skills"
(umask 077; touch "$CFG/secrets.env")
chmod 600 "$CFG/secrets.env"
$EDITOR "$CFG/secrets.env"
```

Format : une ligne `NOM=valeur` par variable, sans `export`. Exemples dans `secrets.env.example` :

```dotenv
OPENAI_API_KEY=
ANTHROPIC_API_KEY=
OPENROUTER_API_KEY=
GEMINI_API_KEY=
```

Seules les variables de ce fichier sont injectées dans les conteneurs (`docker run --env-file`). Ne jamais committer ce fichier ; ne jamais mettre de clés dans `models.yml`. Tous les processus du conteneur peuvent lire les secrets injectés.

`secrets.env` est optionnel. Conserver le fichier existant lors d'une réinstallation.

## 6. Optionnel : fournisseurs OMP partagés et skills personnels

Fournisseurs compatibles OpenAI personnalisés :

```bash
cp "$HOME/.local/share/devbox/config/omp/models.example.yml" "$CFG/omp/models.yml"
chmod 600 "$CFG/omp/models.yml"
$EDITOR "$CFG/omp/models.yml"
```

Adapter `baseUrl`, le nom de variable `apiKey` et le schéma à votre version d'OMP. Le fichier est monté en lecture seule sur `/home/dev/.omp/agent/models.yml` et partagé entre projets/profils. Absent, la configuration du volume OMP est utilisée. Les fournisseurs locaux sur réseau privé sont bloqués en `strict` ; tester avec `-n open` dans un projet jetable.

Skills personnels :

```bash
mkdir -p "$CFG/skills"
# placer des dossiers <nom>/SKILL.md ici
```

Montés en lecture seule sur `/home/dev/.agents/skills`.

Le fichier Squid (`$CFG/squid.conf`) est créé automatiquement depuis `proxy/squid.conf` au premier lancement d'une commande qui en a besoin. Rien à faire à l'installation.

## 7. Enregistrer un projet et tester

Tout lancement exige un projet enregistré :

```bash
devbox add myapp /chemin/vers/myapp   # ou : cd /chemin/vers/myapp && devbox add myapp
devbox project list
devbox project inspect myapp
```

Test de base sans réseau :

```bash
devbox -P myapp -n offline sh -c 'pwd; whoami; echo "$SHELL"; node --version; npm --version; fnm --version; bun --version; uv --version; zoxide --version; nvim --version | head -1; omp --version; rtk --version; chromium --version'
```

Attendu : `/workspace`, utilisateur `dev`, outils avec leur version.

Test OMP (secrets requis pour des fournisseurs distants) :

```bash
devbox -P myapp omp
# dans OMP : /model, puis un petit prompt
```

## 8. Vérifier le réseau (strict par défaut)

Le premier lancement strict crée `devbox-internal`, crée/démarre `devbox-proxy` et s'arrête si le proxy n'est pas prêt.

```bash
devbox -P myapp -n strict curl -sI --max-time 10 https://registry.npmjs.org | head -1   # 200
devbox -P myapp -n strict curl -sI --max-time 10 https://github.com | head -1           # 403
docker network inspect devbox-internal --format 'Name={{.Name}} Internal={{.Internal}}'  # Internal=true
```

Avec un conteneur strict actif :

```bash
docker ps --format 'table {{.Names}}\t{{.Image}}\t{{.Networks}}'
# conteneur Devbox : devbox-internal uniquement
# devbox-proxy : bridge + devbox-internal
```

Vérifier aussi le mode offline :

```bash
devbox -P myapp -n offline curl -I --max-time 5 https://example.com   # doit échouer
```

Autoriser une destination :

```bash
devbox proxy allow llm.example.com
devbox proxy list
devbox proxy logs
```

`proxy allow` n'accepte qu'un nom DNS exact, valide la config dans un conteneur jetable et recharge le proxy actif. Voir le README pour l'édition manuelle de `squid.conf`.

## 9. Mise à jour

Fermer d'abord toutes les sessions Devbox.

```bash
cd "$HOME/.local/share/devbox"
git status --short
git pull --ff-only        # ou rsync des nouvelles sources dans ce dossier
make install
```

- Reconstruire dès que le Dockerfile ou un fichier embarqué change.
- Si l'image ou l'entrypoint du proxy change, recréer le proxy : `docker rm -f devbox-proxy` (recréé au prochain lancement strict). Inutile pour un rebuild ordinaire si l'image proxy n'a pas changé.
- Conserver `~/.config/devbox/` (registre, secrets, squid.conf, skills, models.yml) et tous les volumes.
- Un `~/.config/devbox/squid.conf` existant n'est jamais écrasé automatiquement. Comparer avec `proxy/squid.conf` avant de fusionner les changements amont :

```bash
CFG="${XDG_CONFIG_HOME:-$HOME/.config}/devbox"
diff -u "$CFG/squid.conf" "$HOME/.local/share/devbox/proxy/squid.conf"
```

Pour appliquer la référence amont après revue :

```bash
cp -p "$CFG/squid.conf" "$CFG/squid.conf.backup.$(date +%Y%m%d%H%M%S)"
cp "$HOME/.local/share/devbox/proxy/squid.conf" "$CFG/squid.conf"
docker rm -f devbox-proxy
```

## 10. Sauvegarde et désinstallation

Sauvegarder hors Git ce qui compte : `~/.config/devbox/secrets.env`, `models.yml`, skills privés et les volumes OMP/Neovim nécessaires. Les volumes peuvent contenir sessions, identifiants et versions Node.

Désinstallation (explicite, destructrice pour les données listées) :

```bash
# lanceur et sources
rm -f "$HOME/.local/bin/devbox"
rm -rf "$HOME/.local/share/devbox"

# images et proxy
docker rm -f devbox-proxy
docker rmi devbox:local devbox-proxy:local
docker network rm devbox-internal

# configuration (secrets, squid.conf, registre, skills)
rm -rf "${XDG_CONFIG_HOME:-$HOME/.config}/devbox"

# volumes de projet — lister d'abord, puis supprimer uniquement ce que vous acceptez de perdre
docker volume ls --filter name=devbox-
# docker volume rm devbox-project-NOM-...
# docker volume rm devbox-fnm
```

Supprimer les volumes efface sessions OMP persistantes, authentifications, plugins Neovim, caches et versions Node installées. Les sources des projets ne sont pas touchées.
