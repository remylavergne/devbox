#!/usr/bin/env bash
set -euo pipefail
root=$(cd "$(dirname "$0")/.." && pwd)
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
export XDG_CONFIG_HOME="$tmp/config" PATH="$tmp:$PATH"
cat > "$tmp/docker" <<'MOCK'
#!/bin/bash
printf '%s\n' "$@"
MOCK
chmod +x "$tmp/docker"
if "$root/bin/devbox" -p eco omp > "$tmp/out" 2>&1; then exit 1; fi
grep -q 'nécessite --project' "$tmp/out"
if "$root/bin/devbox" --project '../bad' omp > "$tmp/out" 2>&1; then exit 1; fi
for project in ethias perso; do
 "$root/bin/devbox" -n offline -p eco --project "$project" omp > "$tmp/out"
 for suffix in omp-economy fnm nvim state cache; do grep -q "devbox-project-$project-$suffix:" "$tmp/out"; done
 grep -qx "DEVBOX_PROJECT=$project" "$tmp/out"
done
"$root/bin/devbox" -n offline > "$tmp/out"
! grep -q 'devbox-project-' "$tmp/out"
if DEVBOX_PROJECT= "$root/bin/omp" > "$tmp/out" 2>&1; then exit 1; fi
grep -q 'nécessite un projet' "$tmp/out"
echo 'Project CLI tests passed (mock Docker)'
