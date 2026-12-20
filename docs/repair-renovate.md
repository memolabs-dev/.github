# Repair Renovate

On each pull request Renovate opens or updates, a shared workflow runs the repository's checks.
When they fail, Claude Code proposes a change to the repository's code; the workflow runs the
checks again with it and pushes it to the same branch only if they pass. The owner still reviews
and merges. Decided on 2026-12-20; one shared workflow, so nothing is rewritten per repository.

## Pieces

| Piece | Where |
|---|---|
| The four jobs (reusable) | `.github/workflows/repair-renovate.yml` |
| The caller each repository gets | `workflow-templates/repair-renovate.yml` |
| Shared Renovate settings | `renovate-base.json`, used as `github>memolabs-dev/.github:renovate-base` |
| Wiring a repository (pull request) | `scripts/wire-repair-renovate.sh OWNER/REPO [options]` |
| Setting the Claude token | `scripts/set-claude-token.sh OWNER/REPO ...` (from the keychain, never printed) |

## Per repository, once

1. Install Renovate (Mend Renovate app) on the repository.
2. `scripts/set-claude-token.sh OWNER/REPO`: the secret `CLAUDE_CODE_OAUTH_TOKEN`, from the owner's
   subscription (`claude setup-token`), kept in the macOS keychain as `claude-code-oauth`.
3. Write the repository's check script: it installs the dependencies and runs the checks, and exits
   non-zero on failure. Start services it needs itself (`docker run -d --rm -p 5432:5432 ...` on
   Ubuntu; each run gets a fresh machine).
4. `scripts/wire-repair-renovate.sh OWNER/REPO --check-script FILE [--runs-on macos-15] [--node 24]
   [--python 3.12]`, then merge the pull request it opens. It copies the script to
   `.github/renovate-check.sh`, where no fix may change it. `--check 'COMMAND'` replaces the
   script for a one-line check.

If the repository keeps its own Renovate config, add `github>memolabs-dev/.github:renovate-base` to
its `extends` by hand: the wiring script only writes a config where there is none.

The caller pins the shared workflow by commit; Renovate proposes new pins
(`helpers:pinGitHubActionDigests`), and the wiring script can also be run again.

## How it runs

| Job | Token | Secret | Runs the update's code | Does |
|---|---|---|---|---|
| `check` | read | none | yes | runs the check script on the commit Renovate pushed; stops here if it passes |
| `repair` | read | Claude token | no | Claude Code reads the output and the release notes and edits the code; the job builds a patch and records its sha256 |
| `verify` | read | none | yes | applies that exact patch and runs the check script again |
| `publish` | write | none | no | checks the sha256 and the paths again, commits as `github-actions[bot]`, pushes to the pull request's branch, comments |

- In `repair`, nothing from the update is installed, and the action denies the common package
  managers, interpreters and test runners (Renovate counts as an author without write access).
  The list is not complete (`swift`, `corepack`, `xargs`, an interpreter by full path...): auto
  mode's safety review decides those. Claude also may not `git push`, `git remote`, `git config`
  or run `gh`. It gets one attempt: it is not meant to run the checks itself.
- A patch is dropped if it touches CI, Renovate, agent or editor config, `.npmrc`,
  `.gitattributes`, `.gitmodules` or env files (any case, any folder, renames included), has a
  file name git must quote, or adds a symbolic link or a submodule. `repair` checks this first,
  but whatever Claude runs could tamper with the rest of that job, so `publish` checks the patch
  again: that check is the boundary.
- The push is a plain push of one commit on top of the checked commit: refused if the branch moved.
- When nothing is pushed, the comment says why and the check turns red; also when the repair job
  itself fails (error, out of turns). A cancelled run (a newer push by Renovate) says nothing.

A push by `GITHUB_TOKEN` starts no workflow: the fix does not loop, and the repository's own CI
does not run on the fix commit either (these repositories run their CI by hand). Renovate then sees
a commit it did not write and stops rebasing the branch until the owner asks (checkbox in the pull
request).

## Risks kept

- The update's code runs in `check` and `verify`, with no secret and a read-only token. It can forge
  their result, so `verify`'s green is a convenience, not a guarantee: the guarantees are the patch's
  sha256, the path guard, the push target and the owner's review. Renovate waits 3 days after a
  release (`minimumReleaseAge`), so a hijacked release is usually withdrawn first.
- The release notes and the check output reach Claude. The prompt treats them as data; a trapped
  text could still steer the edit, which is why the owner reviews every fix before merging. Look
  closely at changes to `package.json` scripts or build files.
- The default branch has no protection on these repositories: nothing here writes to it, but a
  ruleset (pull request required) would make that hold for everything else too.
- If the token leaks: revoke it in Claude (account settings), run `claude setup-token` again and
  `scripts/set-claude-token.sh` on every wired repository.
- On a private repository, GitHub-hosted runners spend minutes. Pass a self-hosted label with
  `--runs-on` where one exists (it is used by `check` and `verify` only).

## Stopping it

Delete `.github/workflows/repair-renovate.yml` in the repository, or remove its secret. For all
repositories at once, revoke the token.
