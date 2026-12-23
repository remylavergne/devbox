# Devbox

Run a reproducible, isolated Linux development environment in Docker, one workspace and one set of persistent volumes per registered project, with the OMP coding agent and its companion extensions.

Target platforms: macOS ARM64 (primary), Linux AMD64/ARM64.

**Documentation:** English · [Français](README.fr.md) · [Installation](INSTALL.md) · [Installation (FR)](INSTALL.fr.md)

Current version: **0.1.11**.

## Quick start

Requirements: Docker running, Git, Make, Bash. Node.js, Neovim, or any language toolchain are **not** required on the host.

```bash
git clone <repo-url> "$HOME/.local/share/devbox"
cd "$HOME/.local/share/devbox"
make install                              # builds both images + symlink ~/.local/bin/devbox
export PATH="$HOME/.local/bin:$PATH"      # add to ~/.zshrc once

devbox add myapp ~/Projects/myapp         # register a project path
devbox -P myapp                           # Zsh in /workspace, strict network by default
devbox -P myapp omp                       # OMP coding agent
```

Full instructions: [INSTALL.md](INSTALL.md).

## How it works

- `bin/devbox` is a host-side Bash launcher. It resolves project names from a local registry and starts an ephemeral container (`docker run --rm -it`) from the `devbox:local` image with the registered project directory bind-mounted at `/workspace`.
- Each project gets its own named volumes for OMP (per profile), Neovim, XDG state and cache. Code stays on the host.
- The container runs as non-root user `dev` (UID/GID 1000) with `--cap-drop ALL` and `no-new-privileges`. No Docker socket, SSH agent, or full host `$HOME` is mounted.
- Network modes: `strict` (default, all traffic through a Squid proxy on a Docker internal network), `open` (normal Docker network), `offline` (no network).
- Host configuration lives in `${XDG_CONFIG_HOME:-$HOME/.config}/devbox/`: project registry, `secrets.env`, `squid.conf`, personal skills, and optional shared OMP `models.yml`.

## CLI reference

```text
devbox [options] [command [arguments...]]
```

Options must come **before** the command. Everything after the command is forwarded untouched to the process inside the container (e.g. `devbox -P myapp omp --help`).

| Option | Values | Default | Description |
|---|---|---|---|
| `-p, --profile` | `balanced`, `economy` (`eco`), `quality`, `vanilla` | `balanced` | Tooling profile (see Profiles) |
| `-n, --network` | `strict`, `open`, `offline` | `strict` | Network mode |
| `-a, --approval` | `write`, `always-ask`, `always-ask-cached`, `yolo` | `write` | OMP approval mode passed by the wrapper |
| `-P, --project` | registered project name | none | **Required** for any container launch |
| `-h, --help` | | | Show help (no Docker needed) |
| `-v, --version` | | | Show version (no Docker needed) |

Long options also accept `--option=value`. Project names must match `[a-z0-9][a-z0-9_-]{0,47}`. Use `--` to stop option parsing.

Commands:

| Command | Description |
|---|---|
| *(none)* | Open Zsh in the project workspace |
| `omp [args...]` | Run OMP (requires `-P`) |
| `<command> [args...]` | Run any command inside the container |
| `add NAME [PATH]` | Register a project (defaults to current directory) |
| `project list` | List registered projects |
| `project inspect NAME` | Show path and reserved volumes |
| `project remove NAME` | Delete project volumes and registry entry |
| `proxy list\|reload\|logs\|allow DOMAIN` | Inspect and manage the Squid proxy |
| `build` | Rebuild `devbox:local` and `devbox-proxy:local` |
| `help`, `version` | Same as `--help`, `--version` |

Examples:

```bash
devbox add ethias /path/to/repo       # or: cd /path/to/repo && devbox add ethias
devbox -P ethias                      # Zsh, balanced profile, strict network
devbox -P ethias -p eco -n open omp   # OMP, economy profile, unfiltered network
devbox -P ethias nvim .               # Neovim on the project
devbox -P ethias sh -c 'id; node --version'
devbox -n offline -P ethias node --version
```

## Projects

Every container launch needs a project registered in `~/.config/devbox/projects/` (or `$XDG_CONFIG_HOME/devbox/projects/`). A project entry is a small file mapping its name to one canonical absolute host path.

- `devbox add NAME [PATH]` canonicalizes the path. `/`, `$HOME`, paths containing `:` or newlines are rejected.
- A name cannot be silently reassigned to a different path; re-running `add` with the same path is a no-op.
- Whatever the current host directory, the registered root is mounted at `/workspace`.
- `devbox project remove NAME` asks you to retype the name, refuses if a reserved volume is still in use by any container, then removes only the project's reserved volumes and its registry entry. It never touches the source code. Deletion can be partial if Docker fails midway.

## OMP, profiles and skills

`omp` in the container is a wrapper (`/opt/devbox/bin/omp`) that requires `DEVBOX_PROJECT` and executes the real binary with `--config=/etc/devbox/omp/permissions.yml --approval-mode=$DEVBOX_APPROVAL`. The policy file is `config/omp/permissions.yml` from the Devbox source tree, bind-mounted read-only; it currently only sets `tools.approvalMode: write`. The wrapper and file are convenience policy, **not a security boundary**: direct binary calls or CLI flags can bypass them.

Profiles set the upstream modes for the bundled extensions:

| Profile | Caveman | Ponytail | RTK |
|---|---|---|---|
| `balanced` (default) | `full` | `full` | on |
| `economy` (`eco`) | `ultra` | `full` | on |
| `quality` | `off` | `lite` | off |
| `vanilla` | `off` | `off` | off |

- Caveman and Ponytail modes are passed through `CAVEMAN_DEFAULT_MODE` and `PONYTAIL_DEFAULT_MODE`.
- RTK is disabled by removing its OMP extension file (`~/.omp/agent/extensions/rtk.ts`) from that profile's volume at container start. Binaries and plugins remain installed; `vanilla` disables automatic optimizations, it does not uninstall extensions.
- The banner printed at launch shows the requested settings, not verified activation. Upstream integration behavior depends on the installed versions.
- OMP state is separated per project and per profile: volumes are named `devbox-project-NAME-omp-PROFILE`. Secrets, proxy config, `models.yml` and personal skills are shared.

Shared OMP providers (optional):

- Create `~/.config/devbox/omp/models.yml` on the host. It is mounted read-only at `/home/dev/.omp/agent/models.yml` and shared by all projects and profiles. If absent, the OMP volume's own configuration is used.
- Start from `config/omp/models.example.yml`, adapt the schema and URL to your installed OMP version, keep `chmod 600`, and never put API keys inside the YAML. Reference the variable name instead and define it in `secrets.env`.
- Local providers on private IP ranges are blocked by the strict proxy; test them with `-n open` in a dedicated project without sensitive secrets.

Personal skills:

- Put `<name>/SKILL.md` folders under `~/.config/devbox/skills/`. The directory is mounted read-only at `/home/dev/.agents/skills`.
- The `skills` CLI is installed in the image for fetching third-party skills; inspect third-party skills before using them.

## Network and proxy

| Mode | Behavior |
|---|---|
| `strict` (default) | Container on Docker internal network `devbox-internal`; HTTP(S) goes through `devbox-proxy` (Squid). No fallback to `open`; launch aborts if the proxy is not ready. |
| `open` | Normal Docker network, no Devbox filtering. |
| `offline` | `--network none`. No external or local model APIs. |

In strict mode, the launcher:

1. Creates the internal `devbox-internal` network if needed.
2. Creates the `devbox-proxy` container on the bridge network if absent, and connects it to `devbox-internal` with alias `proxy`.
3. Starts it if stopped, then waits up to ~10s for TCP `127.0.0.1:3128` inside the proxy. Aborts on failure.
4. Sets `HTTP_PROXY`, `HTTPS_PROXY`, their lowercase variants, and `NODE_USE_ENV_PROXY=1` in the container.

Squid policy comes from `${XDG_CONFIG_HOME:-$HOME/.config}/devbox/squid.conf`. The launcher copies `proxy/squid.conf` to that path only if it is missing. Default policy:

- Allowlist: `api.openai.com`, `api.anthropic.com`, `openrouter.ai`, `generativelanguage.googleapis.com`, `registry.npmjs.org`, `nodejs.org`.
- Denylist: `.pastebin.com`, `.webhook.site`.
- Denies private/loopback/link-local ranges, non-80/443 ports, `CONNECT` outside 443, and everything not allowlisted. Caching is disabled.
- A leading `.` in `acl allowed dstdomain` includes subdomains.

Proxy administration (host side):

```bash
devbox proxy list                  # print the active host squid.conf
devbox proxy allow llm.example.com # add exact DNS name, validate, reload if running
devbox proxy reload                # parse and reconfigure the running proxy
devbox proxy logs                  # follow /var/log/squid/access.log in the proxy
```

`proxy allow` accepts an exact DNS hostname only (no URL, port, wildcard, or IP), saves a backup, validates the config in a disposable container using `devbox-proxy:local`, then updates the host file and reloads the proxy if it is running. Existing deny rules still take precedence. If you edit `squid.conf` manually:

- Edit the file in place: an atomic replacement (rename) can leave the old inode bind-mounted, so the container keeps the old config. If in doubt, recreate the proxy: `docker rm -f devbox-proxy` (it is recreated at the next strict launch).
- Run `devbox proxy reload`. Changes affect all strict sessions. Don't edit from multiple terminals at once.
- Squid logs can contain sensitive URLs/data.

Quick checks:

```bash
devbox -P myapp -n strict curl -sI --max-time 10 https://registry.npmjs.org | head -1   # allowed → 200
devbox -P myapp -n strict curl -sI --max-time 10 https://github.com | head -1           # denied → 403
docker network inspect devbox-internal --format 'Internal={{.Internal}}'                # true
```

## Host configuration and secrets

```text
~/.config/devbox/            # or $XDG_CONFIG_HOME/devbox
├── projects/NAME            # one file per project: canonical absolute path
├── secrets.env              # optional, injected with docker run --env-file
├── omp/models.yml           # optional, mounted read-only for shared providers
├── skills/NAME/SKILL.md     # optional, mounted read-only
└── squid.conf               # created from proxy/squid.conf on first use
```

API keys (`secrets.env`):

```bash
CFG="${XDG_CONFIG_HOME:-$HOME/.config}/devbox"
mkdir -p "$CFG"
(umask 077; touch "$CFG/secrets.env")
$EDITOR "$CFG/secrets.env"
```

Use `NAME=value` lines without `export`; see `secrets.env.example`. Only variables in this file are forwarded — exported host variables are not. The file is passed as environment variables, so all container processes can read them. Host variables are not otherwise inherited. To run without secrets, temporarily rename the file (there is no `--no-secrets` flag yet).

```bash
mv "$CFG/secrets.env" "$CFG/secrets.env.disabled"
# ... test ...
mv "$CFG/secrets.env.disabled" "$CFG/secrets.env"
```

## Included tools

| Category | Tools |
|---|---|
| Shell | Zsh, native completion, autosuggestions, syntax highlighting, zoxide |
| JavaScript | fnm, Node.js LTS, npm, Bun |
| Python | Python 3, uv |
| Editor | Neovim (upstream release, `NVIM_VERSION=stable` at build) |
| Search | ripgrep (`rg`), fd, fzf |
| Files | bat, eza, tree |
| Data | jq, yq |
| Network | curl, wget, Git |
| Build | GCC, G++, Make, pkg-config, shellcheck, shfmt, tmux |
| Browser | Chromium + fonts-liberation (`CHROME_BIN=/usr/bin/chromium`) |
| AI | OMP, RTK, Caveman, Ponytail, `skills` CLI |

Neovim uses `$HOME/.config/nvim` from the host if it exists (mounted read-only); otherwise the minimal image fallback from `config/nvim/init.lua`. Basic config is not an IDE distribution; Linux plugins/LSPs must be installed inside the container (persisted in project volumes).

Build arguments: `OMP_VERSION` (default `latest`), `NVIM_VERSION` (default `stable`), `TARGETARCH` (`arm64` or `amd64`, set by Docker buildx).

## Persistence and volumes

Per-project volumes (created on first use):

| Volume | Container path |
|---|---|
| `devbox-project-NAME-omp-balanced` / `-economy` / `-quality` / `-vanilla` | `/home/dev/.omp` |
| `devbox-project-NAME-nvim` | `/home/dev/.local/share/nvim` |
| `devbox-project-NAME-state` | `/home/dev/.local/state` (incl. Zsh history) |
| `devbox-project-NAME-cache` | `/home/dev/.cache` |

Global state: `devbox-fnm` volume (`/home/dev/.local/share/fnm`, shared Node installs), images, the `devbox-proxy` container, `devbox-internal` network, and everything under `~/.config/devbox/`.

Only mounted paths persist. Project files and `node_modules` live on the host. Legacy per-user volumes are not migrated or removed automatically; use `devbox project remove` to delete project volumes.

## Updating

```bash
cd "$HOME/.local/share/devbox"
git status --short && git pull --ff-only
make install
```

- Back up `secrets.env`, `models.yml`, private skills, and any volumes you care about.
- Do not delete volumes for a normal update.
- If the proxy image or entrypoint changed, recreate the proxy after closing strict sessions: `docker rm -f devbox-proxy` (recreated on next strict launch).
- Configuration in `~/.config/devbox/` is preserved. The existing `squid.conf` is never overwritten automatically: compare with `proxy/squid.conf` and merge deliberately.

## Maintenance and troubleshooting

```bash
devbox --version
devbox --help
docker volume ls --filter name=devbox-
docker ps --format 'table {{.Names}}\t{{.Image}}\t{{.Networks}}'
docker logs --tail 100 devbox-proxy
docker exec devbox-proxy tail -n 50 /var/log/squid/access.log
```

| Symptom | Check |
|---|---|
| `devbox: command not found` | `~/.local/bin` in `PATH`; symlink points to `~/.local/share/devbox/bin/devbox`. |
| Missing project error | Run `devbox add NAME PATH`; paths must exist and be canonicalizable. |
| Docker errors | Docker Desktop/Engine running; daemon permission under Linux. |
| Internet denied in strict | Mode, `squid.conf` allowlist, `devbox proxy logs`; not every client honors `HTTP(S)_PROXY`. |
| Proxy unavailable | `docker logs devbox-proxy`; close sessions, `docker rm -f devbox-proxy`, retry strict launch. |
| Chromium sandbox failure | Diagnose the Docker restriction; do not blanket-add `--no-sandbox`. |
| Permission errors in workspace | Linux host UID/GID should match container UID 1000; don't `chmod 777`. |
| Commands fail in CI | The launcher always passes `-it`; a TTY is currently required. |
| OMP fails to start | Check volumes/extensions with `omp --version`; entrypoint clears legacy `network-guard.ts` and disabled profile's `rtk.ts`. |

## Security and limitations

- Container controls: non-root `dev` user, `--cap-drop ALL`, `no-new-privileges`, no Docker socket/SSH key/full host `$HOME`.
- The project directory is mounted read-write, including `.git`. Host Neovim config and skills are read-only.
- Secrets are environment variables readable by container processes and plugins. OMP permission/approval modes are advisory, not an isolation boundary.
- Squid is a static HTTP/HTTPS allowlist proxy, not a DLP or a per-container firewall: strict containers share `devbox-internal`; DNS, allowed domains, redirects, and Docker Desktop networking are not hardened. Local/private destinations are denied in strict.
- Avoid concurrent sessions of the same project/profile and concurrent fnm installs. Cold-start concurrency of the proxy has not been validated.
- The build downloads from upstream installers and floating versions (`OMP_VERSION=latest`, `NVIM_VERSION=stable`, etc.); it is configuration-reproducible, not a bit-for-bit reproducible build.
- This is a prototype: do not use it with untrusted agents or high-value secrets.

Not implemented: `devbox doctor`, `devbox update`, `devbox clean`, `devbox --no-secrets`, `devbox --port`, dynamic network approval.

See [SKILL.md](SKILL.md) for the detailed architecture/maintenance contract used by agents.
