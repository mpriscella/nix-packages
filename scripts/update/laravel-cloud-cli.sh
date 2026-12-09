#!/usr/bin/env bash
# Bumps laravel-cloud-cli to @laravel/cloud-cli's latest npm release, and
# regenerates its production-only package-lock.json the way the package's
# header describes. See lib.sh.
source "$(dirname "$0")/lib.sh"

pkg=laravel-cloud-cli
dir=pkgs/laravel-cloud-cli
file=$dir/package.nix

old=$(current_version $pkg)
new=$(curl -fsSL https://registry.npmjs.org/@laravel/cloud-cli/latest | jq -r .version)
output old_version "$old"
output new_version "$new"

if ! is_newer "$new" "$old"; then
  log "$pkg is up to date at $old"
  output updated false
  exit 0
fi

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

log "Regenerating $dir/package-lock.json"
curl -fsSL "https://registry.npmjs.org/@laravel/cloud-cli/-/cloud-cli-$new.tgz" |
  tar -xz -C "$work"
jq 'del(.devDependencies, .scripts)' "$work/package/package.json" >"$work/package.json"
(cd "$work" && npm install --package-lock-only --ignore-scripts --no-audit --no-fund)
cp "$work/package-lock.json" $dir/package-lock.json

set_version $file "$new"
fix_hash $file hash $pkg
fix_hash $file npmDepsHash $pkg
verify $pkg
output updated true
