# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with
code in this repository.

## What this repo is

A small set of Nix packages that aren't in nixpkgs, published as a standalone
flake so other repos can consume them without inheriting a pile of inputs.
`nixpkgs` is the only input, and it must stay that way — the entire reason this
is not just a directory inside
[mpriscella/dotfiles](https://github.com/mpriscella/dotfiles) is that consuming
dotfiles drags in `home-manager`, `nix-darwin`, `sops-nix`, and two full nixpkgs
trees. Adding a second input here would undo that.

## Commands

```shell
nix flake check          # Format check (alejandra) + builds every package
nix fmt                  # Format all .nix files
nix build .#<package>    # Build one package
nix develop              # Dev shell; provides nix-update and the update scripts' tools
nix develop -c scripts/update/<package>.sh   # Bump one package to upstream's latest
```

Formatting is enforced: `alejandra --check` is a flake check, so unformatted
`.nix` files fail CI. Run `nix fmt` before finishing.

## Architecture

### `default.nix` is the registry

`default.nix` is a plain function from a Nixpkgs instance to the package set. It
is the single source of truth: `flake.nix` derives both `overlays.default` and
`packages.<system>` from it, so those two can never list different packages. A
file in `pkgs/` is invisible until it is added there.

The overlay applies `default.nix` to `final`, not `prev`, so a package's own
dependencies resolve against the overlaid set.

### Package shape

`laravel-lsp` (and any new prebuilt-artifact package) follows this pattern, and
a new one of this kind should match it rather than inventing a shape:

- `stdenvNoCC.mkDerivation (finalAttrs: { ... })` — the `finalAttrs` form so the
  `src` URL can interpolate `finalAttrs.version`, which is what lets
  `nix-update` rewrite the version in one place.
- `src = fetchurl` pointing at a tagged path in the upstream repo.
- `dontUnpack = true`, with an `installPhase` that installs the artifact and
  wraps it via `makeWrapper`.
- `meta.mainProgram` set, since the binary name rarely matches `pname`.

`laravel-cloud-cli` is the exception: upstream rewrote it in TypeScript at 0.8,
so it is a `buildNpmPackage` over the npm tarball (prebuilt `dist/`,
`dontNpmBuild`). Upstream's lockfile is pnpm's, so the package carries its own
production-only `package-lock.json` and strips `devDependencies` and `scripts`
from `package.json` to match. Its header comment has the update steps;
`nix-update` can't regenerate the lockfile.

### PHAR packaging gotchas

`laravel-lsp` wraps a laravel-zero PHAR, as `laravel-cloud-cli` did before
0.8. Sharp edges worth knowing before packaging another:

- **Writes beside the PHAR.** `laravel-lsp` hardwires its log directory to
  `dirname(Phar::running())` and aborts on boot from a read-only store. It is
  worked around by extracting the PHAR at build time and running the plain
  entrypoint, which makes `Phar::running()` false. The old PHP
  `laravel-cloud-cli` needed none of this (it kept state in `~/.config/cloud`)
  and ran as a PHAR. Check which case a new package is in.
- **Completion command names.** Symfony derives the completion command name from
  `basename(argv[0])`, so a PHAR installed as `foo.phar` silently produces
  completions bound to `foo.phar`. Install it without the suffix.
- **Banner on stdout.** Laravel Prompts commands print a banner ahead of their
  output whenever stdout is not a TTY, which it never is during a build. The old
  `laravel-cloud-cli` stripped it from its completion scripts with
  `sed -n '/^#/,$p'`.

### Shadowing a nixpkgs package

`laravel` is in nixpkgs, but nixpkgs lags upstream releases, so
`pkgs/laravel/` is a copy of nixpkgs' package that consumers get in its place.
It is registered like any other package: `callPackage` on a file never reads
`final.laravel`, so the overlay does not recurse. Do not write it as
`pkgs.laravel.overrideAttrs` in `default.nix`, because `pkgs` there is `final`
and that would recurse forever. Delete it once nixpkgs' version catches up. Its
header comment has the update steps; `nix-update` can't regenerate its vendored
`composer.lock`.

## Updates

`.github/workflows/update-packages.yml` runs daily and opens one PR per package
(branch `update/<package>`) when upstream has a newer release. Each package has
its own `scripts/update/<package>.sh`, built on `scripts/update/lib.sh`: find
the latest version, rewrite `version`, regenerate any vendored lockfile, then
refresh each hash by blanking it and reading the real one from the build's
mismatch error. `fix_hash` calls must run in dependency order (`src` first).
For `laravel` it also checks nixpkgs-unstable and, once nixpkgs has caught up,
skips the bump and raises a warning to delete the shadow copy instead.

`laravel`'s `vendorHash` depends on nixpkgs' composer, so bumping `flake.lock`
can change it with no version bump. Rerun the hash fix (or the build) after
updating `flake.lock`.

## Adding a package

1. Create `pkgs/<name>.nix`.
2. Register it in `default.nix`.
3. Add a row to the README's Packages table.
4. Add `scripts/update/<name>.sh` and a matrix entry in
   `.github/workflows/update-packages.yml`.
5. Run `nix fmt` and `nix flake check`.

## Consumers

`mpriscella/dotfiles` consumes `overlays.default` in both its nix-darwin and
standalone Home Manager paths, so its packages appear as `pkgs.laravel-lsp` and
`pkgs.laravel-cloud-cli` in `home-manager/modules/php.nix`. A breaking change
here surfaces in that repo's `nix flake check`.
