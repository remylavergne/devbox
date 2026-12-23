# Devbox — Guide utilisateur v0.1.8

## v0.1.11 — API projets obligatoire (règles actuelles)

```bash
devbox add ethias /chemin/vers/depot # ou devbox add ethias depuis le dépôt
devbox project list
devbox project inspect ethias
devbox -P ethias -p eco omp
devbox -P ethias
```

Tout lancement de container exige `-P NOM` ou `--project NOM` enregistré, même pour Zsh. Les commandes administratives restent indépendantes. Le registre local `~/.config/devbox/projects/` (ou XDG_CONFIG_HOME) associe chaque nom à un chemin canonique ; le dossier enregistré est monté dans /workspace quel que soit le dossier courant. Un nom ne peut pas être réassigné silencieusement. `devbox project remove NOM` demande de retaper le nom, refuse les volumes utilisés et supprime uniquement les volumes réservés au projet et son enregistrement, jamais le code. Une suppression partielle est possible si Docker échoue en cours de route.

Volumes `devbox-project-NOM-omp-PROFIL`, `devbox-project-NOM-nvim`, `devbox-project-NOM-state`, `devbox-project-NOM-cache`. Le volume `devbox-fnm` reste global, ainsi que les images, le proxy, le réseau interne, les secrets, les providers et les skills. Les anciens volumes ne sont pas migrés ni supprimés. Les containers strict partagent le réseau et ne sont pas isolés entre eux. Éviter les sessions concurrentes du même projet/profil et les installations fnm concurrentes. Démarrer un premier proxy avant les autres sessions ; le démarrage concurrent à froid reste non validé.

Mise à jour : rsync des sources, make install, puis enregistrer chaque projet. Le proxy existant v0.1.9+ peut rester. Les exemples historiques sans projet ci-dessous nécessitent désormais `-P NOM` pour toute commande de container. Tests Docker réels à effectuer.

## Sommaire

1. [Installation](#1-installation)
2. [Utilisation quotidienne](#2-utilisation-quotidienne)
3. [API Keys](#3-api-keys)
4. [OMP et profils](#4-omp-et-profils)
5. [Réseau et proxy Squid](#5-réseau-et-proxy-squid)
6. [Skills](#6-skills)
7. [Neovim](#7-neovim)
8. [Node.js et outils](#8-nodejs-et-outils)
9. [Persistance](#9-persistance)
10. [Maintenance et dépannage](#10-maintenance-et-dépannage)
11. [Sécurité et limites](#11-sécurité-et-limites)
12. [Évolutions prévues](#12-évolutions-prévues)

## 1. Installation

Prérequis : Docker Desktop démarré sur macOS (ou Docker Engine sous Linux), Bash et Make. Aucun Node.js, Neovim ou Git requis sur l'hôte pour lancer Devbox.

### Installation permanente dans `~/.local/share/devbox`

Décompresser l’archive ZIP (elle contient un dossier `devbox/`). Depuis le dossier extrait, celui qui contient le `Makefile` :

```bash
cd "$HOME/Downloads/devbox"  # Adapter au dossier réellement extrait
mkdir -p "$HOME/.local/share/devbox" "$HOME/.local/bin"
rsync -a ./ "$HOME/.local/share/devbox/"
cd "$HOME/.local/share/devbox"
make install
```

`rsync -a` copie aussi les fichiers cachés et conserve les permissions. Ne pas lancer la copie depuis un autre projet. Si le dossier extrait porte un nom contenant des espaces, conserver les guillemets. La copie met à jour les fichiers existants sans supprimer les fichiers supplémentaires.

`make install` construit les images `devbox:local` et `devbox-proxy:local`, puis crée le lien symbolique du lanceur. Pour créer ou réparer uniquement ce lien, sans rebuild :

```bash
mkdir -p "$HOME/.local/bin"
ln -sfn "$HOME/.local/share/devbox/bin/devbox" "$HOME/.local/bin/devbox"
ls -l "$HOME/.local/bin/devbox"
```

Si un fichier ordinaire existe déjà à cet emplacement, le sauvegarder avant de créer le lien. Le dossier permanent doit rester en place.

### Ajouter Devbox au PATH

Si nécessaire, ajouter cette ligne à `~/.zshrc` sur l’hôte (ou au fichier de configuration de votre shell) :

```zsh
export PATH="$HOME/.local/bin:$PATH"
```

Puis vérifier :

```bash
source ~/.zshrc
command -v devbox
devbox --version
devbox --help
```

### Mettre à jour une installation existante

Fermer les sessions Devbox actives, extraire la nouvelle archive dans un dossier distinct et répéter la copie `rsync -a` depuis ce dossier. Exécuter `make install` dans `~/.local/share/devbox` si les images doivent être reconstruites. Pour une mise à jour uniquement documentaire, aucun rebuild ni nouveau lien n’est nécessaire. Pour le correctif proxy v0.1.7, recréer également l’ancien container proxy après le build (voir la section dépannage). Ne pas supprimer les volumes Docker ni les fichiers de configuration dans `~/.config/devbox`.

## 2. Utilisation quotidienne

Depuis le dossier du projet sur l'hôte :

```bash
cd ~/Projects/mon-projet
devbox
```

Le shell Zsh s'ouvre dans `/workspace`, sous l'utilisateur `dev`. Le dossier courant est monté en lecture/écriture : les changements sont immédiatement visibles sur l'hôte. `exit` ferme le container. Chaque invocation crée un container temporaire (`--rm`). Les volumes restent persistants.

Syntaxe : `devbox [--network MODE] [--profile PROFIL] [commande] [arguments...]`.

Les options Devbox doivent précéder la commande. Sans commande, Zsh est lancé. Les valeurs par défaut sont `strict` et `balanced`.

| Commande | Action |
|---|---|
| `devbox --help` / `devbox -h` | Aide CLI sans Docker |
| `devbox --version` | Version du lanceur |
| `devbox` | Terminal Zsh |
| `devbox --project exemple omp` | OMP avec les extensions upstream |
| `devbox nvim .` | Neovim dans le projet |
| `devbox bash` | Terminal Bash |
| `devbox node --version` | Version Node |
| `devbox npm install` | Installation des dépendances |
| `devbox npm test` | Tests du projet |
| `devbox --network open npm install` | Installation sans filtrage réseau |
| `devbox --network offline nvim .` | Édition sans réseau |
| `devbox --network strict --project exemple omp` | OMP avec filtrage strict |
| `devbox build` | Reconstruction des deux images |

Le script utilise `-it` : son usage est prévu pour un terminal interactif, pas encore pour une CI. Git reste disponible dans le container pour les dépendances, mais vous pouvez gérer vos commits exclusivement sur l'hôte. Attention : `.git` est également monté avec le projet.

## 3. API Keys

Sur l'hôte :

```bash
CFG="${XDG_CONFIG_HOME:-$HOME/.config}/devbox"
mkdir -p "$CFG"
touch "$CFG/secrets.env"
chmod 600 "$CFG/secrets.env"
nano "$CFG/secrets.env"
```

Exemple (ne renseigner que les fournisseurs utilisés) :

```dotenv
ANTHROPIC_API_KEY=...
OPENAI_API_KEY=...
OPENROUTER_API_KEY=...
GEMINI_API_KEY=...
GROQ_API_KEY=...
```

Les noms exacts dépendent du fournisseur et de la version OMP. Utiliser des lignes `NOM=valeur`, sans `export`. Le script injecte automatiquement ce fichier via `docker run --env-file`, sans reconstruction. Les variables exportées sur l'hôte ne sont pas automatiquement transmises.

Ne jamais committer ce fichier ni afficher les clés dans les logs. Les processus du container et les plugins peuvent lire les secrets injectés. Pour une isolation plus forte, utiliser un proxy LLM externe.

### Démarrer sans secrets

L'option `--no-secrets` n'existe pas encore. Renommer temporairement le fichier depuis l'hôte (ne pas écraser une sauvegarde existante) :

```bash
mv "$CFG/secrets.env" "$CFG/secrets.env.disabled"
# Effectuer les essais sans secrets
# Puis restaurer :
mv "$CFG/secrets.env.disabled" "$CFG/secrets.env"
```

Cela ne supprime pas d'éventuels identifiants déjà enregistrés dans le volume OMP. Pour des essais non fiables, préférer un environnement et des volumes dédiés.

## 4. OMP et profils

```bash
devbox --project exemple omp
devbox --profile balanced --project exemple omp
```

Les trois intégrations sont installées directement depuis leurs projets officiels au build, sans API Keys :

| Outil | Dépôt officiel | Installation dans le Dockerfile |
|---|---|---|
| RTK | [rtk-ai/rtk](https://github.com/rtk-ai/rtk) | Installateur officiel puis `rtk init --agent omp --global --auto-patch` |
| Caveman | [JuliusBrussee/caveman](https://github.com/JuliusBrussee/caveman) | `npx -y github:JuliusBrussee/caveman#v5.1.0 -- --only omp --non-interactive` |
| Ponytail | [DietrichGebert/ponytail](https://github.com/DietrichGebert/ponytail) | `omp plugin marketplace add DietrichGebert/ponytail` puis `omp plugin install ponytail@ponytail` |

RTK réduit les sorties terminal, Caveman la verbosité et Ponytail encourage la simplicité du code. Aucun pack intermédiaire n'est installé. Seul Caveman est figé parmi ces trois outils. Les installations et leur coexistence restent à tester.

### Profils

| Profil | Caveman | Ponytail | RTK |
|---|---|---|---|
| balanced (défaut) | full | full | activé |
| economy (alias eco) | ultra | full | activé |
| quality | off | lite | désactivé |
| vanilla | off | off | désactivé |

```bash
devbox --help
devbox -h
devbox --version
devbox --profile eco --project exemple omp
devbox -p quality -n strict --project exemple omp
devbox --profile vanilla --project exemple omp
```

Les modes Caveman et Ponytail sont transmis via leurs variables upstream `CAVEMAN_DEFAULT_MODE` et `PONYTAIL_DEFAULT_MODE`. RTK est désactivé en retirant son hook officiel `agent/extensions/rtk.ts` uniquement dans les volumes quality et vanilla. Les binaires et plugins restent installés ; vanilla signifie désactivation des optimisations automatiques, pas suppression de toutes les extensions.  `devbox rtk gain` affiche les statistiques RTK.

Balanced conserve `devbox-omp-upstream`. Les autres profils utilisent `devbox-omp-upstream-economy`, `devbox-omp-upstream-quality` et `devbox-omp-upstream-vanilla`. Sessions et authentifications OMP sont donc distinctes entre profils ; les API Keys et autres volumes restent communs. Les modes effectifs doivent être vérifiés dans OMP : les intégrations upstream et le chemin RTK n'ont pas été testés dans Docker ici.

### Migration depuis v0.1.2

Le nouveau volume `devbox-omp-upstream` évite de réutiliser les anciens plugins. Le volume `devbox-omp` reste intact ; les sessions et réglages anciens ne sont pas migrés automatiquement. Ne pas recopier intégralement l'ancien volume, au risque de réintroduire les anciens plugins. Les secrets, skills personnels et autres volumes restent inchangés.

Les plugins sont installés dans l'image ; un volume OMP déjà initialisé peut masquer les mises à jour ultérieures de ces fichiers. Sauvegarder les sessions avant toute migration ou réinitialisation.

## 5. Réseau et proxy Squid

| Mode | Exemple | Comportement |
|---|---|---|
| strict (défaut) | `devbox --network strict --project exemple omp` | Proxy statique, sans confirmation réseau heuristique |
| open | `devbox --network open --project exemple omp` | Réseau Docker normal, sans filtrage Devbox |
| offline | `devbox --network offline` | Réseau Docker désactivé |

En strict, le container rejoint `devbox-internal`, un réseau Docker interne. Squid (`devbox-proxy`) est connecté également au réseau bridge. Les variables HTTP_PROXY, HTTPS_PROXY et leurs variantes minuscules sont configurées, ainsi que NODE_USE_ENV_PROXY=1. Certains clients peuvent ignorer ces variables et échouer.


### Modifier la whitelist / blacklist

Sur l'hôte, éditer `${XDG_CONFIG_HOME:-$HOME/.config}/devbox/squid.conf`. Ce fichier est créé au premier lancement (ou build).

Whitelist initiale : `api.openai.com`, `api.anthropic.com`, `openrouter.ai`, `generativelanguage.googleapis.com`, `registry.npmjs.org`, `nodejs.org`.

Blacklist initiale : `.pastebin.com`, `.webhook.site`. Squid refuse aussi certaines plages privées et les ports autres que 80/443 ; CONNECT est limité au port 443. Les autres destinations sont refusées par défaut.

Pour autoriser un domaine, compléter la ligne `acl allowed dstdomain` ; pour le bloquer, compléter `acl denied dstdomain`. Un préfixe `.` inclut les sous-domaines. N'autoriser que les destinations nécessaires.

```bash
nano "${XDG_CONFIG_HOME:-$HOME/.config}/devbox/squid.conf"
docker restart devbox-proxy
docker logs --tail 50 devbox-proxy
```

Si le proxy n'existe pas encore, il sera créé au prochain lancement strict. Après édition, vérifier que Squid utilise bien le nouveau fichier ; si nécessaire recréer le proxy (voir maintenance). Les changements affectent toutes les sessions utilisant ce proxy.

### Tester le réseau

```bash
devbox --network strict curl -I https://registry.npmjs.org
devbox --network strict curl -I https://example.com
```

Avec la configuration initiale, la première destination est autorisée, la seconde doit être refusée. Ce test ne constitue pas un audit de sécurité. En offline, les modèles distants ne sont pas accessibles. Les modèles locaux sur l'hôte ne sont pas automatiquement accessibles en strict/offline ; aucune exception spécifique n'est configurée.

## 6. Skills

### Skills personnels

Sur l'hôte, créer des dossiers contenant chacun un `SKILL.md` :

```text
~/.config/devbox/skills/
├── angular/SKILL.md
├── flutter/SKILL.md
├── golang/SKILL.md
└── clean-code/SKILL.md
```

Exemple :

```markdown
---
name: clean-code
description: Apply clean code principles when writing code.
---

- Prefer simple solutions.
- Follow existing project conventions.
- Avoid unnecessary abstractions.
- Write meaningful tests.
```

Le dossier global est monté en lecture seule dans `/home/dev/.agents/skills`, séparément des skills natifs des extensions. Redémarrer OMP après modification. Vérifier la découverte effective dans la version OMP installée. Les mécanismes de découverte des skills propres à un projet dépendent de la version OMP.

### Gestionnaire de packages

Le CLI [skills](https://github.com/vercel-labs/skills) est installé dans l'image. Pour récupérer des skills, utiliser un dossier temporaire dédié et désactiver l'injection des secrets comme décrit à la section 3.

```bash
mkdir -p /tmp/devbox-skills
cd /tmp/devbox-skills
devbox --network open skills add OWNER/REPO
```

Remplacer OWNER/REPO par le dépôt choisi. Sélectionner une installation locale au dossier temporaire si le CLI le propose. Inspecter les fichiers et copier les dossiers de skills retenus dans le dossier global sur l'hôte. Une installation globale directe peut échouer sur le montage en lecture seule ou ne pas persister. Vérifier les chemins générés par le CLI.

Alternative si Node.js est installé sur l'hôte : `npx skills add OWNER/REPO`.

AMP : aucun gestionnaire spécifique de ce nom n'a été identifié ni intégré. Tout gestionnaire produisant des dossiers au format SKILL.md peut être utilisé avec cette méthode. Les skills tiers peuvent contenir des instructions ou scripts dangereux ; les examiner avant utilisation.

## 7. Neovim

```bash
devbox nvim .
devbox nvim src/main.ts
```

Si `${XDG_CONFIG_HOME:-$HOME/.config}/nvim` existe sur l'hôte, il est monté en lecture seule dans le container. Sinon, le fichier `config/nvim/init.lua` fourni est utilisé. Neovim n'a pas besoin d'être installé sur l'hôte.

Neovim est installé depuis les releases officielles Linux ARM64/AMD64 (`NVIM_VERSION=stable`, surcharge possible via `docker build --build-arg NVIM_VERSION=v...`).

Le fallback est minimal, pas une distribution IDE complète. Les plugins qui écrivent dans la configuration peuvent échouer. Les plugins, parsers et LSP Linux doivent être installés séparément des binaires macOS ; le volume Neovim est prévu à cet effet. Les téléchargements peuvent nécessiter des domaines supplémentaires autorisés. Git est présent pour les gestionnaires de plugins.

## 8. Node.js et outils

fnm fournit Node.js LTS et npm. L'entrypoint active la version par défaut à chaque démarrage ; Zsh initialise fnm avec `--use-on-cd` pour les changements de dossier.

```bash
devbox
fnm list
fnm install 22
fnm use 22
node --version
```

La version 22 est un exemple ; choisir celle du projet. Les téléchargements nécessitent l'accès réseau approprié. Les versions installées persistent dans le volume fnm. Une commande directe `devbox npm ...` utilise la version par défaut, pas nécessairement celle de `.nvmrc` ou `.node-version` : vérifier ou sélectionner explicitement la version dans le shell.

| Catégorie | Outils inclus |
|---|---|
| Shell | Zsh, complétion native Tab, autosuggestions, syntax-highlighting, zoxide |
| JavaScript | fnm, Node LTS, npm, Bun |
| Python | Python 3, uv |
| Édition | Neovim |
| Recherche | ripgrep (rg), fd, fzf |
| Fichiers | bat, eza, tree |
| Données | jq, yq (version Debian) |
| Réseau | curl, wget |
| Compilation | GCC, G++, Make, pkg-config |
| Scripting | ShellCheck, shfmt |
| Terminal | tmux |
| IA | OMP, RTK, skills |

## 9. Persistance

Configuration hôte : `${XDG_CONFIG_HOME:-$HOME/.config}/devbox/` contient `secrets.env`, `squid.conf`, `skills/` et `omp/`. Aucun config.toml ni network-policy.json n'est lu par cette version.

| Volume Docker | Destination |
|---|---|
| devbox-omp-upstream | `/home/dev/.omp` |
| devbox-fnm | `/home/dev/.local/share/fnm` |
| devbox-nvim | `/home/dev/.local/share/nvim` |
| devbox-state | `/home/dev/.local/state` (dont historique Zsh) |
| devbox-cache | `/home/dev/.cache` |

Ces volumes sont partagés entre projets. Tous les caches et outils installés manuellement ne sont pas nécessairement persistants : seuls les chemins montés le sont. Les fichiers du projet, dont node_modules si installé dans le projet, restent sur l'hôte. Les modules natifs Linux peuvent être incompatibles avec une installation macOS du même projet.

```bash
docker volume ls --filter name=devbox-
```

Ne pas supprimer les volumes sans sauvegarde : ils peuvent contenir des sessions OMP, des identifiants, des plugins et des versions Node.

## 10. Maintenance et dépannage

### Vérifier l'installation

```bash
devbox --network offline
pwd
whoami
echo "$SHELL"
node --version
npm --version
fnm --version
bun --version
omp --version
rtk --version
nvim --version
uv --version
zoxide --version
```

Attendu : `/workspace`, utilisateur `dev`, shell `/bin/zsh`. Quitter avec `exit`.

### Reconstruire

```bash
devbox build
# ou depuis le dossier source :
make install
```

Le cache Docker est réutilisé. Les volumes existants ne sont pas remplacés automatiquement par les données des nouvelles images. Les dépendances utilisent encore des versions flottantes ; reconstruire ne garantit pas une mise à jour de toutes les couches mises en cache.

### Proxy bloqué ou image proxy mise à jour

Après avoir fermé les sessions Devbox actives :

```bash
docker logs --tail 100 devbox-proxy
docker rm -f devbox-proxy
```

Le prochain lancement strict recrée le proxy. Cette opération ne supprime pas les volumes de travail.

### Erreurs fréquentes

- `command not found: devbox` : vérifier le PATH et le lien symbolique.
- Docker indisponible : démarrer Docker Desktop ou le service Docker.
- Permission refusée dans le projet : sous Linux, vérifier les UID/GID (dev utilise normalement UID 1000). Ne pas appliquer un chmod 777 récursif.
- Accès Internet refusé : vérifier le mode réseau, la whitelist, les logs Squid et le support proxy du client.
- OMP échoue avant de démarrer : vérifier fnm, les extensions upstream et les logs OMP. L'entrypoint supprime Network Guard résiduel à chaque lancement.
- Neovim ne charge pas ses plugins : vérifier les chemins, la configuration en lecture seule et les dépendances Linux.
- Une commande directe échoue en CI : le script impose actuellement un terminal interactif.

## 11. Sécurité et limites

Le container utilise un utilisateur non-root, `--cap-drop ALL` et `no-new-privileges`. Aucun socket Docker, agent SSH ou dossier HOME complet n'est monté. Les configurations Neovim et skills hôte sont en lecture seule. Le projet reste toutefois accessible en écriture, y compris `.git` : sauvegarder les données importantes.

Les secrets sont lisibles par les processus internes. Le hook OMP est heuristique, copié dans un volume accessible en écriture, et ne constitue pas une frontière de sécurité. Squid applique une politique statique ; les autorisations dynamiques de confiance restent à développer. DNS, accès hôte, redirections, tunnels, destinations autorisées et comportement Docker Desktop nécessitent des tests de sécurité supplémentaires. Ne pas utiliser ce prototype avec un agent non fiable ou des secrets sensibles.

Les versions des dépendances et extensions ne sont pas toutes figées ni auditées. Le build vérifie les versions des exécutables principaux mais ne valide pas toutes les fonctionnalités. Le proxy est Squid, et non le proxy Go initialement envisagé. Le mode open ne fournit pas de filtrage Devbox.

## 12. Évolutions prévues

Les commandes suivantes ne sont **pas implémentées** dans v0.1.8 : `devbox doctor`, `devbox update`, `devbox clean`, `devbox skills list`, `devbox network allow`, `devbox --no-secrets`, `devbox --port`.

Autres améliorations : volumes par projet, autorisation réseau dynamique depuis une interface hôte de confiance, versions figées, gestion des UID/GID, tests ARM64/AMD64.

---

Documentation actualisée pour v0.1.8. Reconstruire l’image pour intégrer le nouveau shell.

## Configuration partagée des providers OMP (v0.1.7)

Le dossier `~/.config/devbox/omp/` est créé automatiquement. Créez `models.yml` sur l’hôte pour partager les providers entre tous les profils. Le fichier est monté en lecture seule ; éditez-le sur l’hôte. S’il est absent, la configuration du volume existant reste utilisée. Aucun volume n’est supprimé. Pour migrer une configuration existante, copiez son contenu avant de créer le fichier hôte.

```bash
mkdir -p ~/.config/devbox/omp
nvim ~/.config/devbox/omp/models.yml
chmod 600 ~/.config/devbox/omp/models.yml
```

Exemple de provider personnalisé (adapter URL et schéma à la version OMP installée) :

```yaml
providers:
  my-provider:
    baseUrl: https://api.example.com/v1
    api: openai-completions
    apiKey: MY_PROVIDER_API_KEY
    authHeader: true
    discovery:
      type: openai-models-list
```

Dans `~/.config/devbox/secrets.env`, ajouter `MY_PROVIDER_API_KEY=...` et protéger le fichier avec `chmod 600`. Ne pas placer les clés dans le YAML. Tester avec `devbox -p eco -n open --project exemple omp` puis `/model`. Le proxy peut bloquer la découverte en mode strict. Les changements de configuration ne nécessitent pas de rebuild ; relancer le container. Les sessions restent séparées par profil. Le schéma discovery et le comportement du montage en lecture seule restent à valider avec la version OMP effectivement installée.

## Permissions Neovim et volumes XDG (v0.1.7)

Le Dockerfile initialise les répertoires de données, état et cache avec le propriétaire `dev:dev` avant le passage à l'utilisateur non-root. Les nouveaux volumes nommés utilisent ces permissions lors de leur initialisation normale par Docker. Les volumes existants ne sont pas modifiés automatiquement.

Si le volume Neovim existant appartient à root, arrêter les sessions Devbox concernées puis exécuter :

```bash
docker run --rm -v devbox-nvim:/data debian:trixie-slim chown -R 1000:1000 /data
devbox bash -c 'ls -ld ~/.local/share/nvim'
```

Cette migration conserve les données. Ne pas supprimer le volume. Reconstruire l'image avec `make install` pour appliquer le correctif aux futures installations.

## Maintenance assistée par IA

Le fichier [SKILL.md](SKILL.md) à la racine constitue la spécification vivante du projet. Toute évolution doit mettre à jour ce fichier et le README dans la même modification, en distinguant les tests validés des tests restant à effectuer.

## Correctif Squid v0.1.7

Crash observé : Squid 6.13 quitte avec code 1 car l'utilisateur proxy ne peut pas ouvrir `/dev/stdout` pour access_log. Le lien causal avec le VPN n'est pas établi. Les journaux d'accès sont désormais écrits dans `/var/log/squid/access.log`, le cache log dans `/var/log/squid/cache.log` et `-d 1` expose les diagnostics sur stderr. Le Dockerfile initialise les permissions. Le lanceur migre la directive historique exacte dans la configuration hôte, avec sauvegarde, sans modifier les ACL. Les directives personnalisées différentes restent à vérifier manuellement.

Après fermeture des sessions actives : `make install`, puis `docker rm -f devbox-proxy` (si présent) pour recréer le proxy avec la nouvelle image au prochain lancement. Aucun volume de travail à supprimer. Le lanceur vérifie le processus et l'écoute TCP locale sur 3128 avant de démarrer Devbox en strict ; aucun repli vers open. Ce test ne garantit pas la connectivité externe ni l'application des ACL.

Diagnostic : `docker logs --tail 100 devbox-proxy`, `docker exec devbox-proxy tail -n 50 /var/log/squid/access.log` (proxy actif), ou `docker cp devbox-proxy:/var/log/squid/cache.log /tmp/devbox-squid.log` (même arrêté). Les logs d'accès restent dans le conteneur proxy et peuvent contenir des informations sensibles ; surveiller leur taille. Tester strict avec et sans VPN et vérifier un domaine autorisé et un domaine refusé. Build et tests runtime non exécutés dans l'environnement de génération.

## v0.1.8 — Shell simplifié

Starship et zsh-autocomplete sont retirés du Dockerfile et de config/zshrc. La complétion native via Tab, les suggestions historiques, la coloration syntaxique, fnm et zoxide restent disponibles. Le prompt natif affiche le répertoire et la branche Git, sans version Node permanente. Après mise à jour des sources, fermer les sessions et exécuter `make install` pour reconstruire les images, puis ouvrir une nouvelle session. Conserver les volumes et secrets existants. Le réseau strict reste le défaut ; les permissions OMP sont chargées automatiquement. Vérifier la saisie, Tab, les suggestions et le changement de version Node dans un nouveau container. Le correctif d’affichage reste à valider en terminal réel.

## v0.1.9 — Permissions natives et maintenance du proxy

Fermer toutes les sessions Devbox avant migration. Depuis le dossier extrait contenant le Dockerfile :

```bash
rsync -a ./ "$HOME/.local/share/devbox/"
cd "$HOME/.local/share/devbox"
rm -f config/omp/network-guard.ts
make install
docker rm -f devbox-proxy # seulement si le conteneur existe
devbox --version
devbox -p eco --project exemple omp
```

Ne pas supprimer les volumes ni les secrets. Le mode ask est retiré ; strict reste le défaut, open et offline restent disponibles. L'entrypoint nettoie l'ancien hook Network Guard dans chaque volume de profil au prochain lancement. Le diagnostic précédent a confirmé strict lors d'un tool_call sans popup ; la cause initiale n'a pas été reproduite.

Le wrapper `/opt/devbox/bin/omp` charge le fichier Git `config/omp/permissions.yml`, monté en lecture seule sous `/etc/devbox/omp/permissions.yml`, et transmet `--approval-mode` (write par défaut). `devbox -a always-ask --project exemple omp`, `devbox -a always-ask-cached --project exemple omp` et `devbox -a yolo --project exemple omp` sélectionnent les autres modes natifs. Le wrapper s'applique aussi dans Zsh. La politique ne contient que tools.approvalMode : les règles détaillées bash.patterns et tools.approval proposées auparavant ne sont pas validées et ne sont pas activées. Les permissions OMP ne constituent pas une frontière de sécurité ; un appel direct au binaire ou des options CLI peuvent les contourner. Squid reste indépendant. Vérifier `type -a omp`, `omp --help`, puis tester les confirmations et écritures dans un dépôt jetable sans remote. La priorité des overlays et le comportement des modes restent à vérifier en conditions réelles.

Commandes hôte :

```bash
devbox proxy list
devbox proxy allow llm.example.com
devbox proxy reload
devbox proxy logs
```

allow accepte un nom DNS exact, sauvegarde le fichier hôte, valide la syntaxe dans un conteneur jetable puis recharge le proxy actif ; sinon la règle sera utilisée au prochain démarrage. Aucun port ni IP privée n'est ouvert automatiquement. Les règles de refus existantes restent prioritaires dans la configuration standard. Éditer le fichier hôte en place (un remplacement atomique peut laisser un ancien inode monté ; recréer le proxy dans ce cas). Ne pas modifier simultanément la configuration depuis plusieurs terminaux. Les logs peuvent contenir des données sensibles. Versionner le modèle proxy/squid.conf et reporter les exceptions locales souhaitées dans Git sans secrets.

Le proxy neuf utilise shutdown_lifetime 3 seconds, un délai Docker de 40 secondes et un entrypoint supprimant le PID résiduel au démarrage. Les configurations hôte existantes sont conservées (ajouter manuellement shutdown_lifetime 3 seconds si souhaité). Recréer l'ancien conteneur après build pour appliquer le nouvel entrypoint et le délai. LANG et LC_ALL sont fixés à C.UTF-8 pour améliorer l'encodage ; le problème de saisie Zsh n'est pas encore validé.

Validation requise sur Mac : build, démarrage strict, domaine autorisé/refusé, reload, restart, permissions OMP et terminal interactif. Aucun Docker disponible dans l'environnement de génération.


## v0.1.10 — Chromium natif

Chromium et fonts-liberation sont installés depuis Debian Trixie avec
`--no-install-recommends`, pour ARM64 et AMD64. `CHROME_BIN=/usr/bin/chromium`
est défini dans l’image pour Karma/ChromeHeadless. Aucun téléchargement de
navigateur par npm n’est nécessaire pour Karma. Les autres frameworks peuvent
nécessiter une configuration explicite du chemin de l’exécutable.

Après extraction, synchroniser les sources et lancer `make install`. Le proxy
v0.1.9 et les volumes existants ne nécessitent aucune suppression.

Vérifier depuis le Mac :

```bash
devbox chromium --version
devbox sh -c 'echo "$CHROME_BIN"'
devbox chromium --headless --disable-gpu --dump-dom about:blank
```

Le dernier test vérifie le démarrage réel du navigateur. Les restrictions Docker
peuvent empêcher le sandbox Chromium de fonctionner ; ne pas ajouter
`--no-sandbox` automatiquement ni assouplir les protections Docker. Diagnostiquer
l’erreur avant toute modification. Le navigateur reste soumis au réseau strict ;
les outils de test peuvent nécessiter une configuration proxy/loopback adaptée.
Surcoût disque estimé : 350–620 Mo non compressés, à mesurer après build.
Aucun build Docker ni test navigateur réel n’a été exécuté lors de la préparation
 de cette archive. Les permissions OMP restent inchangées depuis v0.1.9.
