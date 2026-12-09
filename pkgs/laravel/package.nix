# The Laravel installer (`laravel new`). Unlike the rest of this repo it IS in
# nixpkgs (pkgs/by-name/la/laravel); this copy shadows it so consumers get
# releases before nixpkgs catches up. Delete this directory and its line in
# default.nix once nixpkgs' version is at or past this one.
#
# Upstream commits no composer.lock, so one is vendored here, as nixpkgs does.
# To update: clone the new tag, run `composer install --no-scripts` in it, copy
# its composer.lock here, bump `version`, then rebuild and take `hash` and
# `vendorHash` from the mismatch errors. (`nix-update` can't regenerate the
# lock.)
{
  lib,
  fetchFromGitHub,
  makeWrapper,
  php,
  nodejs,
}:
php.buildComposerProject2 (finalAttrs: {
  pname = "laravel";
  version = "5.33.0";

  src = fetchFromGitHub {
    owner = "laravel";
    repo = "installer";
    tag = "v${finalAttrs.version}";
    hash = "sha256-bQ2L9MUID2mWp7xfsAx3jMMkqO+OJx4DqNVYuEUp5W0=";
  };

  nativeBuildInputs = [makeWrapper];

  composerLock = ./composer.lock;
  vendorHash = "sha256-LhBs9SfrFarfX9JYNV8hmAkla3hO92F3K83JY5WJIFE=";

  # `laravel new` shells out to composer and npm.
  postInstall = ''
    wrapProgram $out/bin/laravel \
      --suffix PATH : ${lib.makeBinPath [php.packages.composer nodejs]}
  '';

  meta = {
    description = "Laravel application installer";
    homepage = "https://laravel.com/docs#creating-a-laravel-project";
    changelog = "https://github.com/laravel/installer/releases/tag/v${finalAttrs.version}";
    license = lib.licenses.mit;
    mainProgram = "laravel";
  };
})
