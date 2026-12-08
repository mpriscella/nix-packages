# Registered in ../../default.nix, which backs both `overlays.default` and
# `packages.<system>.laravel-cloud-cli`.
#
# To update: bump `version`, regenerate ./package-lock.json from the new
# release's package.json with devDependencies and scripts removed:
#   npm install --package-lock-only --ignore-scripts
# then clear both hashes and rebuild to get the new ones. Verify with
# `nix build .#laravel-cloud-cli`.
{
  lib,
  buildNpmPackage,
  fetchurl,
  jq,
  installShellFiles,
}:
# Laravel Cloud CLI (https://github.com/laravel/cloud-cli): `cloud`. Manages
# Laravel Cloud applications, environments, deployments, databases, buckets and
# secrets from the terminal.
#
# Upstream rewrote it in TypeScript (oclif) at 0.8 and stopped committing the
# old PHP PHAR, so the PHAR URLs this package used to fetch are gone. It is now
# published to npm as `@laravel/cloud-cli`. The npm tarball ships a prebuilt
# `dist/` but not its runtime dependencies, so this installs those from a
# lockfile and skips the build: building from source would need pnpm 12 and
# upstream's vite-plus toolchain for no difference in output.
#
# State (auth token, current org/app) lives in `~/.config/cloud`. The bundled
# update check is turned off below: updates come from bumping `version` here.
buildNpmPackage (finalAttrs: {
  pname = "laravel-cloud-cli";
  version = "0.8.8";

  src = fetchurl {
    url = "https://registry.npmjs.org/@laravel/cloud-cli/-/cloud-cli-${finalAttrs.version}.tgz";
    hash = "sha256-VVae5W6PwQbWzFrP1oR4xLSyS+Wj6zKhY8NTQHPlQPY=";
  };

  # Upstream's lockfile is pnpm's, and npm needs its own. This one covers the
  # production dependencies only, so package.json loses its devDependencies to
  # match (and its scripts, whose `prepack` would try to rebuild dist/).
  postPatch = ''
    cp ${./package-lock.json} package-lock.json
    ${lib.getExe jq} 'del(.devDependencies, .scripts)' package.json > package.json.new
    mv package.json.new package.json
  '';

  npmDepsHash = "sha256-bgMYTxUjdBobdz2kKNb/XwRQ54rBxCaXfJ8KRDBfFlk=";
  dontNpmBuild = true;

  nativeBuildInputs = [installShellFiles];

  # oclif's plugin-warn-if-update-available would otherwise nag to install
  # releases through npm.
  makeWrapperArgs = ["--set-default" "CLOUD_SKIP_NEW_VERSION_CHECK" "true"];

  # The completion scripts shell out to `cloud` at runtime, so they only need
  # generating once. HOME is set because the app resolves its config dir on
  # boot.
  postInstall = ''
    export HOME=$TMPDIR
    for shell in bash zsh fish; do
      $out/bin/cloud completions $shell --print > cloud.$shell
      installShellCompletion --cmd cloud --$shell cloud.$shell
    done
  '';

  meta = {
    description = "CLI to interact with Laravel Cloud";
    homepage = "https://github.com/laravel/cloud-cli";
    license = lib.licenses.mit;
    mainProgram = "cloud";
  };
})
