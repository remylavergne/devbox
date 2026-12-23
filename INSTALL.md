# Installing Devbox

**Documentation:** [Readme](README.md) · [Français](README.fr.md) · English · [Installation (FR)](INSTALL.fr.md)

Devbox runs its own container image, so the only host requirements are Docker, Git, Make and Bash. Version 0.1.11.

## 1. Prerequisites

- **Docker Desktop** (macOS) or **Docker Engine** (Linux), running.
- **Git** and **make**.
- A terminal with Bash (the launcher is Bash).
- Internet access during image build (Debian packages, Neovim, Bun, fnm, Node, uv, zoxide, OMP, RTK, Caveman, Ponytail, Chromium). A corporate VPN may affect the build; the Devbox proxy does not filter the build itself.

Checks:

```bash
git --version
make --version
docker version
docker info
```

macOS: `xcode-select --install` provides Git and make if missing.
Linux: your user must be allowed to talk to the Docker daemon; no Docker socket is ever mounted into Devbox.

Container UID/GID is `dev` = `1000:1000`. On Linux hosts with a different UID, files in mounted projects may not be writable. Align ownership instead of loosening permissions broadly.

## 2. Get the source

### Option A — Git clone (recommended)

```bash
mkdir -p "$HOME/.local/share" "$HOME/.local/bin"
git clone <repo-url> "$HOME/.local/share/devbox"
cd "$HOME/.local/share/devbox"
```

Private repository: use your normal Git authentication; the source directory stays at `~/.local/share/devbox`.

### Option B — From an extracted archive

From the extracted folder containing the `Dockerfile`:

```bash
mkdir -p "$HOME/.local/share/devbox" "$HOME/.local/bin"
rsync -a ./ "$HOME/.local/share/devbox/"
cd "$HOME/.local/share/devbox"
```

`rsync -a` copies hidden files and preserves permissions. Quote paths if they contain spaces. The permanent directory must stay in place: the `devbox` symlink and the launcher resolve back to it.

## 3. Build and install the launcher

```bash
make install
```

This runs `./bin/devbox build`, which builds:

- `devbox:local` (Debian Trixie dev environment, OMP + extensions),
- `devbox-proxy:local` (Squid proxy image),

then creates the symlink `~/.local/bin/devbox` → `~/.local/share/devbox/bin/devbox`.

To only (re)create or repair the symlink without rebuilding images:

```bash
mkdir -p "$HOME/.local/bin"
ln -sfn "$HOME/.local/share/devbox/bin/devbox" "$HOME/.local/bin/devbox"
ls -l "$HOME/.local/bin/devbox"
```

If a regular file already exists at `~/.local/bin/devbox`, back it up first.

## 4. Add `~/.local/bin` to your PATH

Append once to `~/.zshrc` (or your shell's profile):

```zsh
export PATH="$HOME/.local/bin:$PATH"
```

Then open a new terminal or reload:

```bash
source ~/.zshrc
command -v devbox
devbox --version     # Devbox 0.1.11
devbox --help
```

## 5. Configure secrets

Host config directory: `${XDG_CONFIG_HOME:-$HOME/.config}/devbox`. Usually `~/.config/devbox`.

```bash
CFG="${XDG_CONFIG_HOME:-$HOME/.config}/devbox"
mkdir -p "$CFG/omp" "$CFG/skills"
(umask 077; touch "$CFG/secrets.env")
chmod 600 "$CFG/secrets.env"
$EDITOR "$CFG/secrets.env"
```

`secrets.env` format: one `NAME=value` per line, no `export`. Example keys are in `secrets.env.example`:

```dotenv
OPENAI_API_KEY=
ANTHROPIC_API_KEY=
OPENROUTER_API_KEY=
GEMINI_API_KEY=
```

Only variables in this file are injected into containers (`docker run --env-file`). Never commit this file; never put keys in `models.yml`. All container processes can read injected secrets.

`secrets.env` is optional. If you already have one from a previous install, keep it.

## 6. Optional: shared OMP providers and personal skills

Custom OpenAI-compatible providers:

```bash
cp "$HOME/.local/share/devbox/config/omp/models.example.yml" "$CFG/omp/models.yml"
chmod 600 "$CFG/omp/models.yml"
$EDITOR "$CFG/omp/models.yml"
```

Adapt `baseUrl`, `apiKey` variable name and schema to your OMP version. The file is mounted read-only at `/home/dev/.omp/agent/models.yml` and shared across projects/profiles. When the file is absent, the configuration stored in the OMP volume is used. Local providers on private networks are blocked in `strict`; test with `-n open` in a throwaway project.

Personal skills:

```bash
mkdir -p "$CFG/skills"
# place <name>/SKILL.md folders here
```

Mounted read-only at `/home/dev/.agents/skills`.

Squid config (`$CFG/squid.conf`) is created automatically from `proxy/squid.conf` on the first launcher command that needs it. Nothing to do at install time.

## 7. Register a project and smoke test

Every container launch requires a registered project:

```bash
devbox add myapp /path/to/myapp      # or: cd /path/to/myapp && devbox add myapp
devbox project list
devbox project inspect myapp
```

Basic container check without network:

```bash
devbox -P myapp -n offline sh -c 'pwd; whoami; echo "$SHELL"; node --version; npm --version; fnm --version; bun --version; uv --version; zoxide --version; nvim --version | head -1; omp --version; rtk --version; chromium --version'
```

Expected: `/workspace`, user `dev`, tools reporting versions.

OMP check (needs your secrets if using remote providers):

```bash
devbox -P myapp omp
# in OMP: /model, then try a small prompt
```

## 8. Network validation (strict is the default)

The first strict launch creates `devbox-internal`, creates/starts `devbox-proxy`, and refuses to continue if the proxy is not ready.

```bash
devbox -P myapp -n strict curl -sI --max-time 10 https://registry.npmjs.org | head -1   # 200
devbox -P myapp -n strict curl -sI --max-time 10 https://github.com | head -1           # 403
docker network inspect devbox-internal --format 'Name={{.Name}} Internal={{.Internal}}'  # Internal=true
```

While a strict container is running:

```bash
docker ps --format 'table {{.Names}}\t{{.Image}}\t{{.Networks}}'
# Devbox container: only devbox-internal
# devbox-proxy: bridge + devbox-internal
```

Also check offline:

```bash
devbox -P myapp -n offline curl -I --max-time 5 https://example.com   # must fail
```

To allow another destination:

```bash
devbox proxy allow llm.example.com
devbox proxy list
devbox proxy logs
```

`proxy allow` takes an exact DNS hostname only, validates the config in a disposable container, and reloads the running proxy. See README for manual `squid.conf` edits.

## 9. Updating

Close all Devbox sessions first.

```bash
cd "$HOME/.local/share/devbox"
git status --short
git pull --ff-only        # or rsync new sources into this directory
make install
```

- A rebuild is needed whenever Dockerfile or in-image files change.
- If the proxy image/entrypoint changed, recreate the proxy: `docker rm -f devbox-proxy` (it is recreated on the next strict launch). This is not needed for routine rebuilds unless the proxy image changed.
- Preserve `~/.config/devbox/` (registry, secrets, squid.conf, skills, models.yml) and all volumes.
- An existing `~/.config/devbox/squid.conf` is never overwritten automatically. Compare with `proxy/squid.conf` before merging upstream changes:

```bash
CFG="${XDG_CONFIG_HOME:-$HOME/.config}/devbox"
diff -u "$CFG/squid.conf" "$HOME/.local/share/devbox/proxy/squid.conf"
```

If you want to apply the upstream reference after review:

```bash
cp -p "$CFG/squid.conf" "$CFG/squid.conf.backup.$(date +%Y%m%d%H%M%S)"
cp "$HOME/.local/share/devbox/proxy/squid.conf" "$CFG/squid.conf"
docker rm -f devbox-proxy
```

## 10. Backup and uninstall

Back up what matters outside Git: `~/.config/devbox/secrets.env`, `models.yml`, private skills, and any OMP/Neovim volumes you need. Volumes can contain sessions, credentials and Node versions.

Uninstall (explicit, destructive for data listed):

```bash
# launcher and sources
rm -f "$HOME/.local/bin/devbox"
rm -rf "$HOME/.local/share/devbox"

# images and proxy
docker rm -f devbox-proxy
docker rmi devbox:local devbox-proxy:local
docker network rm devbox-internal

# configuration (secrets, squid.conf, project registry, skills)
rm -rf "${XDG_CONFIG_HOME:-$HOME/.config}/devbox"

# project volumes — list first, then remove only what you intend to lose
docker volume ls --filter name=devbox-
# docker volume rm devbox-project-NAME-...
# docker volume rm devbox-fnm
```

Removing volumes deletes persistent OMP sessions, auth, Neovim plugins, caches and installed Node versions. Project source files are not affected.
