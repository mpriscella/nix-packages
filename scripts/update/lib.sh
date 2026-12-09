# shellcheck shell=bash
# Shared helpers for scripts/update/*.sh. Sourced, not executed.
#
# Each update script finds upstream's latest version, rewrites the package to
# it, and refreshes every hash by blanking it and reading the real one back out
# of the build's hash-mismatch error. Run them inside the dev shell
# (`nix develop -c scripts/update/<package>.sh`), which provides GNU sed, curl,
# jq, npm and composer.
#
# When $GITHUB_OUTPUT is set (in Actions), they report `updated`,
# `old_version` and `new_version` there for the workflow to build its PR from.

set -euo pipefail

repo_root=$(git rev-parse --show-toplevel 2>/dev/null || jj root)
cd "$repo_root"

log() { echo "==> $*" >&2; }

# output <key> <value>: report a result to the workflow, or just log it.
output() {
  if [[ -n ${GITHUB_OUTPUT:-} ]]; then
    echo "$1=$2" >>"$GITHUB_OUTPUT"
  fi
  log "$1=$2"
}

# current_version <package>: the version this flake currently builds.
current_version() {
  nix eval --raw ".#$1.version"
}

# github_latest_release <owner/repo>: latest release tag, minus a leading v.
# Uses $GITHUB_TOKEN when set, to stay clear of the anonymous rate limit.
github_latest_release() {
  local auth=()
  [[ -n ${GITHUB_TOKEN:-} ]] && auth=(-H "Authorization: Bearer $GITHUB_TOKEN")
  curl -fsSL ${auth[@]+"${auth[@]}"} "https://api.github.com/repos/$1/releases/latest" |
    jq -r '.tag_name | ltrimstr("v")'
}

# is_newer <candidate> <current>: true when candidate sorts strictly after
# current, so a yanked or re-tagged release can't downgrade the package.
is_newer() {
  [[ $1 != "$2" && $(printf '%s\n%s\n' "$1" "$2" | sort -V | tail -1) == "$1" ]]
}

# set_version <file> <version>: rewrite the package's `version = "...";`.
set_version() {
  sed -i -E "s|^(\s*version = )\"[^\"]*\";|\1\"$2\";|" "$1"
}

# fix_hash <file> <attribute> <package>: blank `<attribute> = "...";` in
# <file>, build <package>, and write back the hash Nix reports it should be.
# Call it once per hash, in dependency order (src before vendor/deps hashes),
# since a build stops at the first fixed-output derivation that fails.
fix_hash() {
  local file=$1 attr=$2 pkg=$3 got
  log "Refreshing $attr in $file"
  sed -i -E "s|^(\s*$attr = )\"[^\"]*\";|\1\"\";|" "$file"
  got=$(nix build ".#$pkg" --no-link 2>&1 |
    sed -nE 's/^\s*got:\s*(sha256-\S+).*/\1/p' | head -1) || true
  if [[ -z $got ]]; then
    log "No hash mismatch reported for $attr; build output follows"
    nix build ".#$pkg" --no-link -L || true
    exit 1
  fi
  sed -i -E "s|^(\s*$attr = )\"\";|\1\"$got\";|" "$file"
}

# verify <package>: build the updated package end to end.
verify() {
  log "Building .#$1"
  nix build ".#$1" --no-link -L
}
