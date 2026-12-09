# Publishing a VS Code Extension

The `vscode-extension` set releases a VS Code extension with
[semantic-release](https://semantic-release.gitbook.io/) and publishes it to the
[Visual Studio Marketplace](https://marketplace.visualstudio.com/vscode) and [Open VSX](https://open-vsx.org/)
with trusted publishing, so the repository stores no registry token.

Versions follow VS Code's
[pre-release convention](https://code.visualstudio.com/api/working-with-extensions/publishing-extension#pre-release-extensions):
releases use even minor versions and pre-releases odd ones. `scripts/vscode-release/release-version.mts` picks
the bump from [Conventional Commits](https://www.conventionalcommits.org/):

| Last version | Run         | Commits             | Next version    |
| ------------ | ----------- | ------------------- | --------------- |
| 1.0.2        | pre-release | `fix` or `feat`     | 1.1.0           |
| 1.1.0        | pre-release | `fix` or `feat`     | 1.1.1           |
| 1.1.1        | release     | any, including none | 1.2.0 (promote) |
| 1.2.0        | release     | `fix`               | 1.2.1           |
| any          | release     | breaking            | next major      |

A release run refuses `feat` commits after a release, since it would have to skip an odd minor; publish them
as a pre-release first. Releases create a `vX.Y.Z` tag and a GitHub release with the VSIX, and never commit.

`publish-extension.yml` has two jobs, so semantic-release and its plugins never run where a registry would
accept the job's OIDC token:

- `release` has no environment. semantic-release tags the commit with an Octo STS token and packages the VSIX
  onto the GitHub release.
- `publish` runs in the `release` environment. It downloads the release's VSIX and publishes it to Open VSX
  and the Marketplace with
  [HaaLeo/publish-vscode-extension](https://github.com/HaaLeo/publish-vscode-extension) and trusted
  publishing. It checks out and installs nothing.

Breaking commits always bump the major version by default. To keep a young project from reaching 2.0.0 by
accident, turn on the cap in `release.config.cjs` with
`[path.join(__dirname, "scripts/vscode-release/release-version.mts"), { requireAllowMajor: true }]`. Breaking
commits then count as features, so they can go out as a pre-release first, until a run sets the `ALLOW_MAJOR`
environment variable to `true` or `1`. The workflow that runs semantic-release has to pass `ALLOW_MAJOR`
through, for example from a `workflow_dispatch` input.

## Bootstrap

```bash
./bootstrap.sh ~/repos/my-extension common conventional-commits release-flow node vscode-extension
```

This adds `.github/workflows/publish-extension.yml`, `release.config.cjs`,
`scripts/vscode-release/release-version.mts`, and the `setup` and `require-ci-success` actions. Then complete
[GitHub Setup for Releases](github-release-setup.md). `release-flow` is optional, but without it, remove
`staging` from the `release` environment's branches.

`promote.yml` starts `publish.yml` (the `npm-publish` set). For an extension-only repository, change its last
step to start nothing, or to `gh workflow run publish-extension.yml --ref main -f dry_run=false`.

## Extension

In `package.json`:

- `publisher`: your Marketplace publisher ID, which is also the Open VSX namespace. Open VSX matches it
  case-sensitively.
- `version`: a placeholder such as `0.0.0`.
- `engines.vscode`: `^1.63.0` or later, the first version with pre-release extensions.
- `repository`, `license`, and an `icon` (a 128×128 PNG or larger; SVG is not allowed).
- `scripts.vscode:prepublish`: the build. The release job installs with `--ignore-scripts`, and vsce runs
  `vscode:prepublish` when it packages the VSIX for the GitHub release.

In a monorepo, move `release.config.cjs` into the extension's directory, fix the plugin path in it, and set
`EXTENSION_DIR` in `publish-extension.yml`. Every commit counts toward the version, not only those in that
directory.

Check that it packages: `npx @vscode/vsce package`.

## Visual Studio Marketplace

### Publisher

1. Sign in at <https://marketplace.visualstudio.com/manage> with a Microsoft account.
2. Select **Create publisher** and fill in:
   - **ID**: the `publisher` in `package.json`. It appears in the extension's URL and can't be changed.
   - **Name**: the display name shown on the Marketplace.
3. Select **Create**.

### Trusted Publishing

1. On <https://marketplace.visualstudio.com/manage>, open the publisher and select **Trusted Publishing**.
2. Expand **Create** and fill in:

   | Field            | Value                                  |
   | ---------------- | -------------------------------------- |
   | Policy name      | Any label, such as `my-extension`      |
   | Repository owner | The GitHub owner                       |
   | Repository       | The repository name, without the owner |
   | Workflow         | `publish-extension.yml`                |
   | Environment      | `release`                              |

3. Select **Create**. For a private repository, run the workflow within 48 hours; the first successful
   exchange activates the policy.

The publish job uses the action's `trustedPublishing` input (vsce's OIDC exchange), which needs
`id-token: write` and no personal access token. Each OIDC token can be exchanged once, and the Marketplace
credential lasts 15 minutes.

## Open VSX

Open VSX trusted publishing needs a namespace you own and an extension with at least one version, so a
placeholder version is published once with an access token.

`scripts/setup_vscode_extension_publish.sh` does the command-line steps and prints the website steps with your
values filled in, for both the Marketplace and Open VSX. Run it from a clone of the repository; add `-n` for a
dry run, and set `OVSX_PAT` to skip the token prompt:

```bash
~/repos/gh-dev-powerpack/scripts/setup_vscode_extension_publish.sh path/to/extension
```

It creates the namespace if it doesn't exist and publishes a placeholder version `0.0.0` (a `package.json` and
README, with "(placeholder)" in its display name) if the extension has no version. Open VSX has no private
extensions, so the placeholder is public; the first release (`1.0.0`) replaces it as the latest version. The
sections below are the same steps by hand.

### Account and Namespace

1. Create an Eclipse account at <https://accounts.eclipse.org/user/register>, and set its **GitHub Username**
   to the GitHub account you use on Open VSX.
2. On <https://open-vsx.org>, select the account icon and log in with GitHub.
3. Open <https://open-vsx.org/user-settings/profile>, select **Log in with Eclipse**, then **Show Publisher
   Agreement**, and **Agree**.
4. Open <https://open-vsx.org/user-settings/tokens>, select **Generate New Token**, and copy it; it is shown
   once.
5. Create the namespace, named exactly like `publisher`:

   ```bash
   npx ovsx create-namespace <publisher> -p <token>
   ```

6. Claim ownership of the namespace, which trusted publishing requires: open a public issue at
   <https://github.com/EclipseFdn/open-vsx.org/issues/new/choose> asking for ownership (see
   [Namespace Access](https://github.com/eclipse/openvsx/wiki/Namespace-Access)), and wait for it to be
   granted.

### Placeholder Version

Package a placeholder with the extension's `publisher` and `name`, version `0.0.0`, and a README, then publish
it:

```bash
npx @vscode/vsce package --skip-license --out placeholder.vsix
npx ovsx publish placeholder.vsix -p <token>
```

### Trusted Publisher

1. Open <https://open-vsx.org/user-settings/trusted-publishers> and select the namespace.
2. Choose **GitHub Actions** and fill in:

   | Field                     | Value                   |
   | ------------------------- | ----------------------- |
   | Organization or User name | The GitHub owner        |
   | Repository name           | The repository name     |
   | Workflow filename         | `publish-extension.yml` |
   | Environment name          | `release`               |

3. For a private repository, the dialog shows a registration code instead; it is shown once and expires after
   7 days. Add it as an `OVSX_REGISTRATION_CODE` secret and set it in the **Publish to Open VSX** step's `env`
   for the first publish.
4. Delete the access token at <https://open-vsx.org/user-settings/tokens>.

Registrations can't be edited; delete and recreate one to change it. The publish job uses the action's
`trustedPublishing` input, which publishes with ovsx's trusted publishing.

## Verify

1. Start a dry run on `main`, which prints the next version and release notes:

   ```bash
   gh workflow run publish-extension.yml --ref main
   ```

2. Publish a release, or a pre-release:

   ```bash
   gh workflow run publish-extension.yml --ref main -f dry_run=false
   gh workflow run publish-extension.yml --ref main -f dry_run=false -f pre_release=true
   ```

The workflow requires a successful CI run on the commit. After a partial failure, use **Re-run failed jobs**:
the commit already carries the tag, and the publish job's `skipDuplicate` skips the registry that already has
the version.

## README Badges

Once the first real version is on a registry, add its badges to a centered badge row under the README title.
Replace `<publisher>` and `<name>` with the values from the extension's `package.json`:

```html
<p align="center">
  <a href="https://marketplace.visualstudio.com/items?itemName=<publisher>.<name>"
    ><img src="https://vsmarketplacebadges.dev/version/<publisher>.<name>.svg?label=Version" alt="Version"
  /></a>
  <a href="https://marketplace.visualstudio.com/items?itemName=<publisher>.<name>"
    ><img
      src="https://vsmarketplacebadges.dev/downloads/<publisher>.<name>.svg?label=Marketplace%20downloads"
      alt="Marketplace downloads"
  /></a>
  <a href="https://open-vsx.org/extension/<publisher>/<name>"
    ><img
      src="https://img.shields.io/open-vsx/dt/<publisher>/<name>?label=Open%20VSX%20downloads"
      alt="Open VSX downloads"
  /></a>
</p>
```

Drop the Open VSX line if the extension isn't published there. The `create-readme` skill covers the full
header (logo, title, badge row) and applies the same rule.

## Troubleshooting

- **Marketplace refuses the token:** a Trusted Publishing policy field doesn't match. The environment must be
  `release`, because the publish job runs in it.
- **Open VSX refuses trusted publishing:** check that you own the namespace, that the extension has a
  published version, and that `publisher` matches the namespace's case.
- **`Tag the last published version before publishing a pre-release`:** the first run must be a release, so
  pre-releases have a version to follow.
- **`Cannot create ref due to creations being restricted`:** the Octo STS app isn't installed on the
  repository.
