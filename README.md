# Github Action Collection

This repository contains reusable github actions for notification, build and testing.

## Microsoft Teams Notifications

Available events:

* New issue
* New issue comment
* Closed issue
* New star
* New pull request
* New PR review comment
* New release

Input|Type|Required|Description
-|-|-|-
`teams-webhook-url`|secret|true|Microsoft Teams webhook URL
`image-url`|input|false|Optional image URL to display in the card header (e.g. extension icon)
`ignore-comment-prefixes`|input|false|Newline-separated, case-insensitive prefixes. Comments starting with one of them are not sent (default: `@codex`, `@coderabbitai`, `@copilot`, `@dependabot`, `@renovate`). Pass `''` to send all comments

To trigger all notifications from your repository, simply add the following `.github/workflows/notifications.yml` to your project and configure the `TEAMS_WEBHOOK_URL` secret in your project settings:

```yaml
name: Send notifications

on: [release, issues, issue_comment, watch, pull_request_target, pull_request_review_comment]

jobs:
  notification:
    uses: maikschneider/reusable-workflows/.github/workflows/notifications.yml@main
    secrets:
      teams-webhook-url: ${{ secrets.TEAMS_WEBHOOK_URL }}
    with:
      image-url: 'https://example.com/icon.png'
```

## Static Code Analysis

This workflow runs static code analysis checks on PHP projects including file permissions, trailing spaces, PHP linting, PHPStan, PHP-CS-Fixer, shell script checks, and PHPMD.

Input|Type|Required|Description
-|-|-|-
`php-version`|input|false|PHP version to use (default: `8.1`)
`operating-system`|input|false|Runner OS (default: `ubuntu-20.04`)
`php-extensions`|input|false|Additional PHP extensions to install

```yaml
name: Static Code Analysis

on: [push, pull_request]

jobs:
  sca:
    uses: maikschneider/reusable-workflows/.github/workflows/sca.yml@main
    with:
      php-version: '8.1'
```

## Integration branch

Rebuilds a throwaway branch from the base branch plus every open PR against it that carries a label, merged `--no-ff` in PR-number order and force-pushed (`--force-with-lease`). It runs on every push to the base branch, label change, or push/reopen/close/retarget of a labelled PR, and by hand via `workflow_dispatch`. If nothing changed, nothing is pushed.

- Conflicting PRs are skipped and listed with their files in the job summary. No PR comments.
- PR events use `pull_request_target`, so conflicting PRs trigger a rebuild too. PR code is only merged, never checked out or executed. PRs from forks are never merged, and fork PR events skip the job.
- Pushes made with `GITHUB_TOKEN` trigger no workflows, so the test workflow is dispatched explicitly. It needs a `workflow_dispatch` trigger.

Input|Type|Required|Description
-|-|-|-
`base-branch`|input|false|Branch the integration branch is built from (default: `main`)
`branch`|input|false|Integration branch, force-pushed on every rebuild (default: `integration`)
`label`|input|false|PRs carrying this label are merged (default: `integration`)
`test-workflow`|input|false|Workflow file dispatched on the integration branch after a rebuild, e.g. `tests.yml`. Empty to skip

The caller defines the triggers and grants the permissions:

```yaml
name: Integration branch

on:
  push:
    branches:
      - main
  # No branches filter: a PR retargeted away from main must still trigger the rebuild that removes it.
  pull_request_target:
    types: [ labeled, unlabeled, synchronize, reopened, closed, edited ]
  workflow_dispatch:

permissions:
  contents: write
  actions: write
  pull-requests: read

jobs:
  integration:
    uses: maikschneider/reusable-workflows/.github/workflows/integration-branch.yml@main
    with:
      test-workflow: tests.yml
```

To rebuild locally (needs `gh` and `jq`, leaves a detached HEAD, pushes only with `--push`), run [`scripts/integration-branch.sh`](scripts/integration-branch.sh) inside a clone of the project:

```bash
curl -fsSL https://raw.githubusercontent.com/maikschneider/reusable-workflows/main/scripts/integration-branch.sh | bash
```

## TYPO3 extension release

This action publishes the extension to the TER with [typo3/tailor](https://github.com/TYPO3/tailor) 2.x (PHP 8.5) when a tag is pushed. It does not create a GitHub release.

Only tags like `1.2.3` are published. Bump the version in `ext_emconf.php` and in `composer.json` (`version` and `extra.typo3/cms.version`, if set) before tagging: the job fails if any of them does not match the tag.

The TER upload comment links to `CHANGELOG.md` at the tag, or to the GitHub release page of the tag if the repository has no `CHANGELOG.md`.

Input|Type|Required|Description
-|-|-|-
`typo3-extension-key`|input|true|Extension key
`typo3-api-token`|secret|true|Token of typo3.org account that has access to the extension

```yaml
name: Release
on:
    push:
        tags:
            - '*'

jobs:
    ter-publish:
        uses: maikschneider/reusable-workflows/.github/workflows/release.yml@main
        secrets:
            typo3-api-token: ${{ secrets.TYPO3_API_TOKEN }}
        with:
            typo3-extension-key: 'my_extension'

```
