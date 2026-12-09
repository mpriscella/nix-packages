#!/usr/bin/env bash
# Bumps laravel-cli to laravel/cli-releases' latest GitHub release. See lib.sh.
#
# The package pins one archive per platform, and a build only ever fetches the
# current system's, so fix_hash would leave the other three stale. Instead every
# hash comes from the release's sha256.sum, converted to SRI, before one build
# verifies the current system's.
source "$(dirname "$0")/lib.sh"

pkg=laravel-cli
file=pkgs/laravel-cli.nix
repo=laravel/cli-releases

old=$(current_version $pkg)
new=$(github_latest_release $repo)
output old_version "$old"
output new_version "$new"

if ! is_newer "$new" "$old"; then
  log "$pkg is up to date at $old"
  output updated false
  exit 0
fi

sums=$(curl -fsSL "https://github.com/$repo/releases/download/v$new/sha256.sum")

set_version $file "$new"
for target in aarch64-apple-darwin x86_64-apple-darwin aarch64-unknown-linux-gnu x86_64-unknown-linux-gnu; do
  hex=$(awk -v f="*laravel-cli-$target.tar.xz" '$2 == f { print $1 }' <<<"$sums")
  if [[ -z $hex ]]; then
    log "No checksum for $target in sha256.sum"
    exit 1
  fi
  sri=$(nix hash convert --hash-algo sha256 --to sri "$hex")
  log "Setting $target hash to $sri"
  # Each hash sits on the line after its `target = "...";`.
  sed -i -E "/target = \"$target\";/{n;s|hash = \"[^\"]*\";|hash = \"$sri\";|}" $file
done

verify $pkg
output updated true
