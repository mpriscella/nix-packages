# Registered in ../default.nix, which backs both `overlays.default` and
# `packages.<system>.laravel-cli`. To update: bump `version`, then take each
# platform's hash from the release's `sha256.sum`, converted to SRI
# (`nix hash convert --hash-algo sha256 <hex>`), or blank them one at a time
# and read the real hash from the build's mismatch error. Verify with
# `nix build .#laravel-cli`. (`nix-update` only rewrites the current system's
# hash, so the other three would go stale.)
{
  lib,
  stdenv,
  fetchurl,
  makeWrapper,
  autoPatchelfHook,
  curl,
  gnutar,
  nodejs,
  php,
}:
# The standalone Laravel CLI (https://laravel.com/rust/docs/installation), a
# Rust binary distinct from the Composer-based `laravel/installer` packaged in
# pkgs/laravel/. Its `laravel new` scaffolds PHP, Rust (`--rust`) or Go
# (`--go`) applications; the Composer installer has no such flags. Both
# install a `laravel` binary, so a consumer should install one or the other.
#
# Upstream builds it with cargo-dist and publishes prebuilt archives to the
# public laravel/cli-releases repo (source is private), so this fetches the
# archive for the current platform rather than building from source.
#
# Runtime notes:
#   - It shells out to `curl` and `tar` (release checks, starter downloads),
#     `npm` (frontend dependencies), and `php`/`composer` for PHP apps. Those
#     are suffixed onto PATH, so a user's own versions still win.
#   - Rust and Go toolchains are deliberately NOT bundled. When `cargo` is
#     missing, `laravel new --rust` installs Rust itself via rustup; provide
#     a toolchain (Rust >= 1.99) through Nix instead.
#   - Once a day `laravel new` checks GitHub for a newer release and, in an
#     interactive terminal, offers to update itself by running upstream's
#     install.sh, which writes ~/.laravel/bin and edits shell profiles.
#     Decline it; update this package instead.
let
  sources = {
    aarch64-darwin = {
      target = "aarch64-apple-darwin";
      hash = "sha256-+Mon9Jr5TyKlD/bjaIhQ7O1gKZno1kYIq7eS/fyA7r0=";
    };
    x86_64-darwin = {
      target = "x86_64-apple-darwin";
      hash = "sha256-pKFNt2MIxXaaiDDzoixaiehr9RtZQo4SbJtmHz8YZuo=";
    };
    aarch64-linux = {
      target = "aarch64-unknown-linux-gnu";
      hash = "sha256-lOhjmZRDRgZod0rSQwNSC6uFnrh6nz0UpeQzy8Fx6PE=";
    };
    x86_64-linux = {
      target = "x86_64-unknown-linux-gnu";
      hash = "sha256-g3Il9JDtWuXmmKdT6qdhsp5QDE5xjJe/qxug/abdKB4=";
    };
  };

  source =
    sources.${stdenv.hostPlatform.system}
    or (throw "laravel-cli: unsupported system ${stdenv.hostPlatform.system}");
in
  stdenv.mkDerivation (finalAttrs: {
    pname = "laravel-cli";
    version = "0.5.2";

    src = fetchurl {
      url = "https://github.com/laravel/cli-releases/releases/download/v${finalAttrs.version}/laravel-cli-${source.target}.tar.xz";
      inherit (source) hash;
    };

    sourceRoot = "laravel-cli-${source.target}";

    nativeBuildInputs = [makeWrapper] ++ lib.optionals stdenv.hostPlatform.isLinux [autoPatchelfHook];

    # The glibc builds link libgcc_s for unwinding.
    buildInputs = lib.optionals stdenv.hostPlatform.isLinux [(lib.getLib stdenv.cc.cc)];

    dontConfigure = true;
    dontBuild = true;

    installPhase = ''
      runHook preInstall

      install -Dm755 laravel $out/bin/laravel
      install -Dm644 LICENSE.md -t $out/share/doc/laravel-cli
      wrapProgram $out/bin/laravel \
        --suffix PATH : ${lib.makeBinPath [curl gnutar nodejs php php.packages.composer]}

      runHook postInstall
    '';

    meta = {
      description = "Standalone Laravel CLI for creating PHP, Rust and Go Laravel apps";
      homepage = "https://laravel.com/rust/docs/installation";
      changelog = "https://github.com/laravel/cli-releases/releases/tag/v${finalAttrs.version}";
      license = lib.licenses.mit;
      sourceProvenance = [lib.sourceTypes.binaryNativeCode];
      platforms = builtins.attrNames sources;
      mainProgram = "laravel";
    };
  })
