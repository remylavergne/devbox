---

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

## Mission
Créer un environnement de développement générique, portable, isolé et reproductible, utilisable pour un projet enregistré avec `devbox add exemple CHEMIN` puis `devbox -P exemple` ou `devbox -P exemple omp`. Cible principale macOS ARM64 (M4 Max), cible secondaire Linux AMD64. Ne pas imposer de stack applicative. Git est un outil technique, pas une obligation de versionner le projet utilisateur.

## Architecture à reconstruire
- Dockerfile : Debian trixie-slim, utilisateur dev UID/GID 1000, HOME=/home/dev, WORKDIR=/workspace. Installer Zsh, autosuggestions, syntax highlighting, complétion native Tab et prompt Zsh vcs_info, fnm avec Node LTS, Bun, uv, zoxide, Neovim upstream stable, Git, curl, wget, ripgrep, fd, fzf, jq, yq, bat, eza, tree, tmux, shellcheck, shfmt, build-essential, pkg-config, Python 3.
- Installer OMP via `bun install -g @oh-my-pi/pi-coding-agent@${OMP_VERSION} skills`. Installer directement RTK (rtk-ai/rtk, `rtk init --agent omp --global --auto-patch`), Caveman (JuliusBrussee/caveman, v5.1.0 dans la référence, `--only omp --non-interactive`) et Ponytail (`omp plugin marketplace add DietrichGebert/ponytail`, `omp plugin install ponytail@ponytail`). Ne pas réintroduire Seenark. Vérifier les interfaces upstream avant toute mise à niveau.
- bin/devbox : lanceur Bash hôte, résolution des symlinks, options avant la commande, chemins quotés, montage du dossier courant dans /workspace, Docker --rm -it, --cap-drop ALL, no-new-privileges. Image devbox:local. bin/entrypoint : initialise fnm, supprime Network Guard résiduel, applique la désactivation RTK demandée, exec de la commande.
- Makefile : build des images devbox:local et devbox-proxy:local ; install crée le symlink ~/.local/bin/devbox. Installation durable recommandée dans ~/.local/share/devbox.
- config/zshrc, config/nvim/init.lua : shell et configuration Neovim de secours ; monter la configuration Neovim hôte en lecture seule si présente.
- proxy/Dockerfile et proxy/squid.conf : proxy Squid et politique statique ; Network Guard supprimé.

## Contrat CLI
`devbox [options] [commande [arguments...]]` ; sans commande, Zsh. `-h/--help/help` et `-v/--version/version` fonctionnent sans Docker ; `build` reconstruit les images. `-p/--profile` et `-n/--network` acceptent aussi la forme longue avec = ; rejeter les valeurs invalides. Transmettre les arguments après la commande sans les interpréter.

| Profil | Caveman | Ponytail | RTK |
|---|---|---|---|
| balanced (défaut) | full | full | on |
| economy (eco) | ultra | full | on |
| quality | off | lite | off |
| vanilla | off | off | off |

Le lanceur transmet CAVEMAN_DEFAULT_MODE, PONYTAIL_DEFAULT_MODE, DEVBOX_RTK. Le bandeau décrit les réglages demandés, pas leur activation vérifiée. RTK off supprime actuellement extensions/rtk.ts dans le volume du profil ; vérifier le chemin et le comportement upstream. Ne pas promettre que vanilla désinstalle les extensions.

## Configuration et persistance
CFG=${XDG_CONFIG_HOME:-$HOME/.config}/devbox sur l'hôte. secrets.env est optionnel, injecté via --env-file (chmod 600 recommandé, jamais dans l'archive). omp/models.yml est optionnel, monté en lecture seule dans /home/dev/.omp/agent/models.yml et partagé entre profils ; sans fichier hôte, préserver la configuration du volume. Les providers locaux compatibles API OpenAI et leur discovery sont un besoin central. Vérifier la syntaxe exacte dans la documentation de la version OMP installée. skills/ est monté en lecture seule dans /home/dev/.agents/skills ; le CLI skills est installé, mais sa persistance et sa découverte effective restent à tester. squid.conf est copié depuis le modèle uniquement s'il est absent.

Volumes à préserver : devbox-project-NOM-omp-balanced, -economy, -quality, -vanilla (montés dans ~/.omp) ; devbox-project-NOM-nvim (~/.local/share/nvim), -state (~/.local/state), -cache (~/.cache) ; le volume global devbox-fnm (~/.local/share/fnm). Les anciens volumes devbox-omp-upstream*, devbox-nvim, devbox-state, devbox-cache ne sont ni migrés ni supprimés automatiquement. Ne jamais supprimer les volumes lors d'une mise à jour sans demande explicite. Les volumes existants peuvent masquer des fichiers installés dans une nouvelle image : prévoir et tester les migrations d'extensions et de Node, sans écraser les données utilisateur.

## Réseau et sécurité
- strict (défaut) : réseau Docker interne devbox-internal, proxy devbox-proxy sur bridge et réseau interne, variables HTTP(S)_PROXY et minuscules, NODE_USE_ENV_PROXY=1. Squid autorise une whitelist statique, refuse blacklist, destinations privées et ports non autorisés.  Les APIs locales peuvent être bloquées dans ces modes ; ne pas ouvrir globalement les réseaux privés pour contourner cela.
- open : réseau Docker par défaut, sans filtrage Devbox ; offline : --network none. Tester les accès locaux en open dans un projet de test sans secrets sensibles.
- Pas de socket Docker, clés SSH ou montage du HOME complet ; non-root à l'exécution, pas de sudo ni chmod 777. Le projet est monté en écriture et les secrets injectés sont accessibles aux processus du container : ne pas présenter Devbox comme un sandbox absolu.

## Régressions connues à éviter
1. Utiliser compinit et la complétion native ; ne pas réintroduire zsh-autocomplete ni Starship.
2. Créer ~/.local/bin avant les installations utilisateur ; Bash pipefail pour les installations par pipeline ; initialiser fnm et Node LTS dans l'entrypoint.
3. Quoter les chemins du Makefile et du lanceur (dossiers contenant des espaces), résoudre les symlinks relatifs.
4. Neovim APT 0.10.4 ne supporte pas winborder ; utiliser le tarball upstream nvim-linux-arm64 ou nvim-linux-x86_64 selon TARGETARCH, installé dans /opt/nvim. NVIM_VERSION=stable configurable. Version 0.13.0 observée chez l'utilisateur ; ne pas figer cette observation comme dernière version actuelle.
5. Initialiser avant USER dev les répertoires ~/.local/share/nvim, ~/.local/state/nvim, ~/.cache/nvim et leurs parents avec install -d -m 0755 -o dev -g dev. Définir les quatre XDG_*_HOME. Un volume existant root:root doit être corrigé séparément, par exemple `docker run --rm -v devbox-project-NOM-nvim:/data debian:trixie-slim chown -R 1000:1000 /data` après confirmation du nom. Ne pas supprimer les données. Tester également les autres volumes sur une installation neuve.
6. Ne pas perdre les profils ni leur documentation en changeant les extensions. Centraliser models.yml côté hôte pour éviter les configurations divergentes ; la cause initiale du fichier vide n'a pas été établie.

## Validation et recette
Confirmé par l'utilisateur : build ARM64, aide CLI, Neovim 0.13.0, correction des permissions du volume Neovim, v0.1.6 acceptée, démarrage OMP et découverte des modèles locaux via son API. Ne pas déduire de ces observations que tous les profils, plugins ou modes réseau fonctionnent.
À valider : nouveau volume vierge, chargement complet des plugins Neovim, AMD64, génération et tool calls locaux, injection des secrets sans les afficher, partage models.yml entre profils, isolation des sessions, modes Caveman/Ponytail/RTK et économies réelles, skills, proxy/Network Guard (strict/open/offline), accès aux API locales en réseau filtré.
Tests minimaux : `bash -n bin/devbox bin/entrypoint` (vérifier chaque script séparément), `devbox --help`, `devbox --version`, options invalides, `make install`, `devbox add exemple`, `devbox -P exemple nvim --version`, `devbox -P exemple bash -c 'id; ls -ld ~/.local/share/nvim'`, `devbox -P exemple -p eco -n open omp` puis /model. Comparer vanilla et eco avec même modèle/prompt/projet et sessions neuves. Ne jamais afficher les clés. Si Docker est indisponible, déclarer les tests runtime non exécutés.

## Procédure obligatoire de maintenance
1. Lire ce fichier, README et sources ; partir de la dernière archive réelle ou du dépôt, jamais d'une reconstruction supposée si les sources sont disponibles.
2. Préserver les fonctionnalités, les données, les noms de volumes et les contraintes de sécurité ; signaler toute décision incompatible et proposer une migration.
3. Vérifier les interfaces upstream pertinentes, modifier le minimum nécessaire, tester ce qui est possible.
4. Mettre à jour ce SKILL.md (architecture, contrat, régressions, validation et décisions) ET le README dans la même modification. Distinguer tests réalisés, observations utilisateur et hypothèses. Synchroniser la version CLI et documentation si nouvelle release.
5. Fournir l'archive complète avec SKILL.md, sans secrets, et vérifier son intégrité. Expliquer les changements, les limites, la nécessité éventuelle d'un rebuild et les migrations.

Pour recréer le projet sans sources : utiliser les sections ci-dessus comme cahier des charges, générer les fichiers listés, consulter les interfaces upstream et exécuter la recette. Ne pas prétendre reproduire octet pour octet une archive ni inventer des validations.

## Correctif Squid v0.1.7

Crash observé : Squid 6.13 quitte avec code 1 car l'utilisateur proxy ne peut pas ouvrir `/dev/stdout` pour access_log. Le lien causal avec le VPN n'est pas établi. Les journaux d'accès sont désormais écrits dans `/var/log/squid/access.log`, le cache log dans `/var/log/squid/cache.log` et `-d 1` expose les diagnostics sur stderr. Le Dockerfile initialise les permissions. Le lanceur migre la directive historique exacte dans la configuration hôte, avec sauvegarde, sans modifier les ACL. Les directives personnalisées différentes restent à vérifier manuellement.

Après fermeture des sessions actives : `make install`, puis `docker rm -f devbox-proxy` (si présent) pour recréer le proxy avec la nouvelle image au prochain lancement. Aucun volume de travail à supprimer. Le lanceur vérifie le processus et l'écoute TCP locale sur 3128 avant de démarrer Devbox en strict ; aucun repli vers open. Ce test ne garantit pas la connectivité externe ni l'application des ACL.

Diagnostic : `docker logs --tail 100 devbox-proxy`, `docker exec devbox-proxy tail -n 50 /var/log/squid/access.log` (proxy actif), ou `docker cp devbox-proxy:/var/log/squid/cache.log /tmp/devbox-squid.log` (même arrêté). Les logs d'accès restent dans le conteneur proxy et peuvent contenir des informations sensibles ; surveiller leur taille. Tester strict avec et sans VPN et vérifier un domaine autorisé et un domaine refusé. Build et tests runtime non exécutés dans l'environnement de génération.

## Installation hôte documentée

Les guides utilisateur (README.md, README.fr.md, INSTALL.md, INSTALL.fr.md) détaillent le clone Git ou la copie du dossier extrait (fichiers cachés et permissions inclus) via `rsync -a ./ "$HOME/.local/share/devbox/"`, le `make install`, la création manuelle du lien `ln -sfn "$HOME/.local/share/devbox/bin/devbox" "$HOME/.local/bin/devbox"`, le PATH et les vérifications CLI. Préserver la configuration et les volumes lors des mises à jour. Aucun rebuild pour une modification documentaire seule.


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
