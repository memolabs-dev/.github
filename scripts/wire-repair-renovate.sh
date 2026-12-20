#!/usr/bin/env bash
# Wires a repository to Renovate and to the shared Repair Renovate workflow, by a pull request.
#
#   scripts/wire-repair-renovate.sh OWNER/REPO [--check-script FILE | --check 'COMMAND']
#                                   [--runs-on LABEL] [--node VERSION] [--python VERSION]
#
# --check-script FILE  copies FILE to .github/renovate-check.sh (the default check command runs it)
# --check COMMAND      one-line check command instead (installs the dependencies, runs the checks,
#                      exits non-zero on failure)
# --runs-on LABEL      runner for the checks, default ubuntu-latest (macos-15 for an iOS app)
# --node / --python    versions to set up before the checks
#
# Adds .github/workflows/repair-renovate.yml (from workflow-templates/, pinned to the current
# commit of memolabs-dev/.github) and, if the repository has no Renovate config, a renovate.json
# that extends renovate-base.json. Opens a pull request; it changes .github/, so the owner merges it.
#
# Not done here (owner's steps, once per repository): install Renovate on it, and set the secret
# CLAUDE_CODE_OAUTH_TOKEN (scripts/set-claude-token.sh).
set -euo pipefail
usage() { sed -n '4,5p' "$0" >&2; exit 1; }
REPO=${1:-}
[[ $REPO =~ ^[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+$ ]] || usage
shift
CHECK="bash .github/renovate-check.sh"
CHECK_SCRIPT="" RUNS_ON=ubuntu-latest NODE="" PYTHON=""
while [[ $# -gt 0 ]]; do
  case $1 in
    --check-script) CHECK_SCRIPT=${2:?}; shift 2 ;;
    --check) CHECK=${2:?}; shift 2 ;;
    --runs-on) RUNS_ON=${2:?}; shift 2 ;;
    --node) NODE=${2:?}; shift 2 ;;
    --python) PYTHON=${2:?}; shift 2 ;;
    *) usage ;;
  esac
done
[[ $CHECK != *$'\n'* ]] || { echo "--check must be one line" >&2; exit 1; }
[[ $CHECK != *'${{'* ]] || { echo "--check must not contain \${{ (GitHub would evaluate it)" >&2; exit 1; }
for v in "$RUNS_ON" "$NODE" "$PYTHON"; do
  [[ $v =~ ^[A-Za-z0-9._-]*$ ]] || { echo "bad value: $v" >&2; exit 1; }
done
if [[ -n $CHECK_SCRIPT ]]; then
  CHECK_SCRIPT=$(cd "$(dirname "$CHECK_SCRIPT")" && pwd)/$(basename "$CHECK_SCRIPT")
  bash -n "$CHECK_SCRIPT"
fi
HERE=$(cd "$(dirname "$0")/.." && pwd)
SHA=$(gh api repos/memolabs-dev/.github/commits/main --jq .sha)
WORK=$(mktemp -d)
BRANCH=ci/repair-renovate-${SHA:0:7}

gh repo clone "$REPO" "$WORK/repo" -- --quiet --depth 1
cd "$WORK/repo"
echo "$REPO: checks '$CHECK' on $RUNS_ON (node '$NODE', python '$PYTHON'), shared workflow at $SHA"
if [[ -z $CHECK_SCRIPT && $CHECK == "bash .github/renovate-check.sh" && ! -f .github/renovate-check.sh ]]; then
  echo "no .github/renovate-check.sh: pass --check-script FILE or --check COMMAND" >&2
  exit 1
fi

git switch --quiet -c "$BRANCH"
mkdir -p .github/workflows
# Values go through the environment, never through a sed pattern: no escaping to get wrong.
# The check command becomes a YAML single-quoted string (a quote is written twice).
CHECK=$CHECK RUNS_ON=$RUNS_ON NODE=$NODE PYTHON=$PYTHON SHA=$SHA awk '
  function q(s) { gsub(/\047/, "\047\047", s); return "\047" s "\047" }
  /^      check: / { print "      check: " q(ENVIRON["CHECK"]); n++; next }
  /^      runs-on: / { print "      runs-on: " ENVIRON["RUNS_ON"]; n++; next }
  /^      node-version: / { print "      node-version: " q(ENVIRON["NODE"]); n++; next }
  /^      python-version: / { print "      python-version: " q(ENVIRON["PYTHON"]); n++; next }
  /repair-renovate\.yml@main$/ { sub(/@main$/, "@" ENVIRON["SHA"] " # main"); n++ }
  { print }
  END { if (n != 5) { print "template changed: " n " of 5 lines replaced" > "/dev/stderr"; exit 1 } }
' "$HERE/workflow-templates/repair-renovate.yml" > .github/workflows/repair-renovate.yml
git add .github/workflows/repair-renovate.yml
if [[ -n $CHECK_SCRIPT ]]; then
  cp "$CHECK_SCRIPT" .github/renovate-check.sh
  git add .github/renovate-check.sh
fi

has_config=false
for f in renovate.json renovate.json5 .renovaterc .renovaterc.json .renovaterc.json5 \
         .github/renovate.json .github/renovate.json5 .gitlab/renovate.json .gitlab/renovate.json5; do
  [[ -e $f ]] && has_config=true
done
if [[ -f package.json ]] && grep -q '"renovate"[[:space:]]*:' package.json; then has_config=true; fi
config_note=""
if ! $has_config; then
  printf '{\n  "$schema": "https://docs.renovatebot.com/renovate-schema.json",\n  "extends": ["github>memolabs-dev/.github:renovate-base"]\n}\n' > renovate.json
  git add renovate.json
  config_note=" and a renovate.json that extends the shared settings"
else
  echo "note: $REPO keeps its own Renovate config; add github>memolabs-dev/.github:renovate-base to its extends by hand" >&2
fi

git commit --quiet -m "ci: check Renovate pull requests and repair them with Claude Code

On each Renovate pull request the shared workflow of memolabs-dev/.github runs
the checks; when they fail, Claude Code adapts the code and the fix is pushed to
the same branch only if the checks then pass. It never merges."
git push --quiet -u origin "$BRANCH"
gh pr create --repo "$REPO" --base "$(gh repo view "$REPO" --json defaultBranchRef --jq .defaultBranchRef.name)" \
  --head "$BRANCH" --title "ci: check Renovate pull requests and repair them with Claude Code" \
  --body "Adds the caller of the shared [Repair Renovate](https://github.com/memolabs-dev/.github/blob/main/docs/repair-renovate.md) workflow (pinned to \`$SHA\`)$config_note.

On each pull request Renovate opens or updates, it runs \`$CHECK\` on \`$RUNS_ON\`. When that fails, Claude Code proposes a change on a separate machine where nothing from the update is installed; the workflow runs the checks again with it and pushes it to the same branch only if they pass. It never merges and never touches \`.github/\`.

Before it can run: Renovate installed on this repository and the secret \`CLAUDE_CODE_OAUTH_TOKEN\` set."
