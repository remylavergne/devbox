#!/usr/bin/env bash
set -euo pipefail
root=$(cd "$(dirname "$0")/.." && pwd)
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
export XDG_CONFIG_HOME="$tmp/config" PATH="$tmp:$PATH"
mkdir -p "$tmp/repos/ethias" "$tmp/repos/perso" "$tmp/repos/other"
cat > "$tmp/docker" <<'MOCK'
#!/bin/bash
printf '%s\n' "$@"
MOCK
chmod +x "$tmp/docker"

expect_fail() {
  local pattern=$1; shift
  if "$@" > "$tmp/out" 2>&1; then
    echo "expected failure: $*" >&2; exit 1
  fi
  grep -q "$pattern" "$tmp/out"
}

# Container launch requires a registered project.
expect_fail 'Projet obligatoire' "$root/bin/devbox" -n offline omp
expect_fail 'Projet invalide' "$root/bin/devbox" --project '../bad' omp

# Registry: add, list, inspect, duplicate mismatch.
"$root/bin/devbox" add ethias "$tmp/repos/ethias" > "$tmp/out"
grep -q "^ethias -> /" "$tmp/out"
"$root/bin/devbox" add perso "$tmp/repos/perso" > "$tmp/out"
test -f "$XDG_CONFIG_HOME/devbox/projects/ethias"
expect_fail 'Nom déjà associé' "$root/bin/devbox" add ethias "$tmp/repos/other"
"$root/bin/devbox" project list > "$tmp/out"
grep -q "^ethias	" "$tmp/out"
grep -q "^perso	" "$tmp/out"
"$root/bin/devbox" project inspect ethias > "$tmp/out"
grep -q "Projet : ethias" "$tmp/out"
grep -qx "devbox-project-ethias-omp-economy" "$tmp/out"
grep -qx "devbox-project-ethias-state" "$tmp/out"

# Launch: per-project volumes, global fnm volume, environment.
for project in ethias perso; do
  other=perso; [[ $project == perso ]] && other=ethias
  "$root/bin/devbox" -n offline -p eco -a yolo --project "$project" omp > "$tmp/out"
  grep -q "devbox-project-$project-omp-economy:" "$tmp/out"
  grep -q "devbox-project-$project-nvim:" "$tmp/out"
  grep -q "devbox-project-$project-state:" "$tmp/out"
  grep -q "devbox-project-$project-cache:" "$tmp/out"
  if grep -q "devbox-project-$project-omp-balanced:" "$tmp/out" || grep -q "devbox-project-$other-" "$tmp/out"; then
    echo "unexpected project volume for $project" >&2; exit 1
  fi
  grep -qx 'devbox-fnm:/home/dev/.local/share/fnm' "$tmp/out"
  grep -qx "DEVBOX_PROJECT=$project" "$tmp/out"
  grep -qx 'DEVBOX_NETWORK=offline' "$tmp/out"
  grep -qx 'DEVBOX_PROFILE=economy' "$tmp/out"
  grep -qx 'DEVBOX_APPROVAL=yolo' "$tmp/out"
  grep -qx 'CAVEMAN_DEFAULT_MODE=ultra' "$tmp/out"
  grep -qx 'PONYTAIL_DEFAULT_MODE=full' "$tmp/out"
  grep -qx 'DEVBOX_RTK=on' "$tmp/out"
done

# OMP wrapper refuses a direct invocation without a project.
expect_fail 'nécessite un projet' env DEVBOX_PROJECT= "$root/bin/omp"

echo 'Project CLI tests passed (mock Docker)'
