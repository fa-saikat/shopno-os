# Contributing to ShopnoOS

## Branches

- All work lands on `dev` through pull requests. Branch off `dev`, open the PR against `dev`.
- `main` only takes merges from `dev` and release tags. Never commit to it directly.

Name branches `<type>/<short-description>`, for example `feature/add-hyprland-flavor` or `fix/build-script-errors`. [`docs/git-guide.md`](docs/git-guide.md) has the full rules.

## Commits

Use a layer-aware prefix: `base:`, `edition(<name>):`, `flavor(<name>):`, `build:`, `ci:`, `tests:`, `docs:`, `fix:` and others. Keep the subject lowercase and under 72 characters, and wrap bodies at 80 columns. Reference the issue a commit fixes in its body (`Fixes #123`). [`docs/git-guide.md`](docs/git-guide.md) lists every prefix with examples.

## Before you open a PR

Run the lints CI runs on every PR:

```bash
bash tests/lint/check-duplicate-packages.sh
bash tests/lint/check-no-hardcoded-names.sh
bash tests/lint/check-brand-vars-used.sh
bash tests/lint/check-no-firmware-blobs.sh
bash tests/lint/check-no-bundled-game-media.sh
bash tests/lint/check-no-home-paths.sh
bash scripts/dev/lint-packages.sh
```

If your change touches what goes into an image, build the affected profile and boot it:

```bash
sudo ./scripts/build/build.sh <profile> --skip-sign
```

[`docs/build-guide.md`](docs/build-guide.md) explains the build. CI also builds the ISOs whose files your PR touches.

## Where things go

- New edition, flavor or hardware layer: [`docs/adding-edition.md`](docs/adding-edition.md), [`docs/adding-flavor.md`](docs/adding-flavor.md), [`docs/adding-hardware.md`](docs/adding-hardware.md)
- Which layer owns a package: [`docs/package-ownership.md`](docs/package-ownership.md)
- Names and branding: [`docs/naming-law.md`](docs/naming-law.md), [`docs/branding-guide.md`](docs/branding-guide.md). Use the brand variables, never hard-coded names.
- Design decisions: [`docs/decisions/`](docs/decisions/)

## Changelog

Add a line under `[Unreleased]` in [`CHANGELOG.md`](CHANGELOG.md) for anything a user or builder would notice.
