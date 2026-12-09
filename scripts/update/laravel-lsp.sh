#!/usr/bin/env bash
# Bumps laravel-lsp to laravel/lsp's latest GitHub release. See lib.sh.
source "$(dirname "$0")/lib.sh"

pkg=laravel-lsp
file=pkgs/laravel-lsp.nix

old=$(current_version $pkg)
new=$(github_latest_release laravel/lsp)
output old_version "$old"
output new_version "$new"

if ! is_newer "$new" "$old"; then
  log "$pkg is up to date at $old"
  output updated false
  exit 0
fi

set_version $file "$new"
fix_hash $file hash $pkg
verify $pkg
output updated true
