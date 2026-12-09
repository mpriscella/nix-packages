#!/usr/bin/env bash
# Bumps laravel to laravel/installer's latest GitHub release, and regenerates
# its vendored composer.lock the way the package's header describes. See
# lib.sh.
#
# This package only exists while nixpkgs lags upstream. When nixpkgs-unstable
# has caught up, this skips the bump and reports `nixpkgs_caught_up=true`: the
# fix then is deleting the shadow copy, which is left to a person.
source "$(dirname "$0")/lib.sh"

pkg=laravel
dir=pkgs/laravel
file=$dir/package.nix

old=$(current_version $pkg)
new=$(github_latest_release laravel/installer)
nixpkgs=$(nix eval --raw github:NixOS/nixpkgs/nixpkgs-unstable#laravel.version)
output old_version "$old"
output new_version "$new"
output nixpkgs_version "$nixpkgs"

if ! is_newer "$new" "$nixpkgs"; then
  log "nixpkgs-unstable has laravel $nixpkgs, at or past upstream's $new"
  output nixpkgs_caught_up true
  output updated false
  exit 0
fi
output nixpkgs_caught_up false

if ! is_newer "$new" "$old"; then
  log "$pkg is up to date at $old"
  output updated false
  exit 0
fi

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

log "Regenerating $dir/composer.lock"
curl -fsSL "https://github.com/laravel/installer/archive/refs/tags/v$new.tar.gz" |
  tar -xz -C "$work" --strip-components=1
composer update --working-dir="$work" \
  --no-install --no-scripts --no-plugins --no-interaction
cp "$work/composer.lock" $dir/composer.lock

set_version $file "$new"
fix_hash $file hash $pkg
fix_hash $file vendorHash $pkg
verify $pkg
output updated true
