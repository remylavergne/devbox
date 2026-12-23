# Devbox — installation sur une nouvelle machine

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

## 1. Prérequis

Installer Git, Docker Desktop (macOS/Windows) ou Docker Engine (Linux), et make. Démarrer Docker. Sur macOS, `xcode-select --install` fournit notamment Git et make si absents. Sur Linux, vérifier les droits Docker ; l'accès au daemon équivaut généralement à des privilèges élevés. Ne pas monter son socket dans Devbox.

```sh
git --version
make --version
docker version
docker info
```

La construction télécharge des dépendances publiques : elle nécessite Internet et peut être soumise aux règles du VPN professionnel. Le proxy Devbox ne filtre pas les builds Docker. Plusieurs outils utilisent latest/stable ou des installateurs distants : reproductibilité de configuration, pas de versions binaires garanties.

## 2. Dépôt Git et installation

Sur la première machine, depuis le dossier Devbox extrait (celui contenant Dockerfile), initialiser Git si nécessaire. Examiner les fichiers et les changements avant le commit ; ne jamais ajouter des secrets, historiques ou configurations professionnelles sensibles.

```sh
git init
git status --short
git add .gitignore .dockerignore Dockerfile Makefile bin config proxy README.md SKILL.md INSTALL.md secrets.env.example
git diff --cached --stat
git diff --cached
git commit -m 'Document Devbox installation and OMP permissions'
```

Créer un dépôt privé chez votre hébergeur Git, puis configurer le remote et pousser depuis l'hôte (URL à remplacer). Si le dépôt existe déjà, conserver son historique et son remote.

```sh
git remote add origin <URL_DU_DEPOT>
git push -u origin HEAD
```

Sur le nouvel ordinateur :

```sh
mkdir -p "$HOME/.local/share" "$HOME/.local/bin"
git clone <URL_DU_DEPOT> "$HOME/.local/share/devbox"
cd "$HOME/.local/share/devbox"
make install
```

Sans dépôt distant, extraire l'archive et copier le contenu du dossier devbox dans ~/.local/share/devbox, puis lancer make install. Le Makefile construit les deux images et crée le lien ~/.local/bin/devbox. Ajouter une seule fois à ~/.zshrc (ou ~/.bashrc pour Bash) :

```sh
export PATH="$HOME/.local/bin:$PATH"
```

Ouvrir un nouveau terminal, puis `devbox --version` (0.1.11) et `devbox --help`.

## 3. Configuration personnelle et secrets

```sh
ROOT="$HOME/.local/share/devbox"
CFG="${XDG_CONFIG_HOME:-$HOME/.config}/devbox"
mkdir -p "$CFG/omp" "$CFG/skills"
(umask 077; touch "$CFG/secrets.env")
chmod 600 "$CFG/secrets.env"
```

Éditer secrets.env sur l'hôte avec un éditeur ; format NOM=valeur, sans export. Voir secrets.env.example. Ne pas copier de clés dans le dépôt, ni dans models.yml. Les secrets sont injectés dans le container et lisibles par ses processus. Ne transmettre que ceux nécessaires.

Pour un fournisseur personnalisé, utiliser config/omp/models.example.yml comme point de départ, copier vers "$CFG/omp/models.yml" uniquement si nécessaire, adapter URL, nom de variable et schéma, puis chmod 600. Ce fichier est monté en lecture seule et partagé entre profils. Les modèles locaux ne sont pas automatiquement accessibles en strict/offline ; ne pas élargir les ACL privées globalement. Tester d'abord dans un projet de test avec un fournisseur approuvé.

## 4. Politique OMP native

Voir la section v0.1.9 ci-dessous.
## 5. Réseau et validation

Strict est le mode réseau par défaut. Strict utilise Squid statique ; open utilise le réseau Docker normal ; offline utilise network none (pas de LLM distant).

La référence versionnée est proxy/squid.conf. Le lanceur copie ce fichier vers "$CFG/squid.conf" uniquement s'il est absent. Pour appliquer une modification Git à une machine existante, comparer les deux fichiers, sauvegarder la version locale, puis copier volontairement la référence. Ne pas écraser les ACL locales sans revue.

```sh
diff -u "$CFG/squid.conf" "$ROOT/proxy/squid.conf"
# Après revue, si vous souhaitez appliquer la référence :
cp -p "$CFG/squid.conf" "$CFG/squid.conf.backup.$(date +%Y%m%d%H%M%S)"
cp "$ROOT/proxy/squid.conf" "$CFG/squid.conf"
# Fermer les sessions strict avant de recréer le proxy :
docker rm -f devbox-proxy
```

Le prochain lancement strict recrée le proxy. Si le proxy n'existe pas, ignorer uniquement l'erreur indiquant son absence. Depuis un dossier de test :

```sh
devbox -n strict curl -I --max-time 10 https://registry.npmjs.org
devbox -n strict curl -I --max-time 10 https://github.com
docker network inspect devbox-internal --format 'Name={{.Name}} Internal={{.Internal}}'
```

Attendu avec ACL initiales : npm 200, GitHub 403, Internal=true. Avec une session active, `docker ps --format 'table {{.Names}}\t{{.Image}}\t{{.Networks}}'` doit montrer Devbox sur devbox-internal uniquement et Squid sur bridge et devbox-internal. Dans la session, `curl --noproxy '*' -I --max-time 10 https://example.com` doit échouer ; l'échec DNS observé ne prouve pas le blocage de toutes les connexions IP. Tester aussi offline et les refus explicites dans un environnement autorisé. Les domaines autorisés peuvent recevoir des données : Squid n'est pas un DLP.

## 6. Outils et usage quotidien

Depuis le projet voulu (seul le dossier courant est monté dans /workspace, en lecture-écriture) :

```sh
devbox -n strict
# Dans le container :
node --version
nvim --version
omp --version
id
```

fnm utilise les versions déclarées par le projet lorsque disponibles ; installer une version manquante si nécessaire avec les accès réseau approuvés. Neovim utilise la configuration hôte si présente, sinon le fallback de l'image. Les skills personnels sont lus depuis "$CFG/skills" ; versionner les skills non sensibles dans un dépôt puis les copier dans ce dossier. Les profils balanced, eco/economy, quality, vanilla ont des volumes OMP séparés ; activation réelle Caveman/Ponytail/RTK à vérifier. Les caches, sessions, authentifications et versions Node installées ne sont pas restaurés par Git.

## 7. Mise à jour et sauvegarde

```sh
cd "$HOME/.local/share/devbox"
git status --short
git pull --ff-only
make install
```

Fermer les sessions avant mise à jour. Recréer le proxy si son image ou sa configuration change. Ne pas supprimer les volumes pour une mise à jour ordinaire. Sauvegarder séparément et de manière sécurisée secrets.env, models.yml, skills privés et données OMP nécessaires. Ne jamais committer les sauvegardes de secrets. Voir README.md pour dépannage, volumes et détails.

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
