#!/usr/bin/env bash
# Sets the secret CLAUDE_CODE_OAUTH_TOKEN on repositories, from the macOS keychain, without
# printing it. The owner stores the token once (output of `claude setup-token`):
#
#   security add-generic-password -a "$USER" -s claude-code-oauth -w
#
# then runs:  scripts/set-claude-token.sh OWNER/REPO [OWNER/REPO ...]
set -euo pipefail
[[ $# -gt 0 ]] || { echo "usage: set-claude-token.sh OWNER/REPO [...]" >&2; exit 1; }
for repo in "$@"; do
  security find-generic-password -a "$USER" -s claude-code-oauth -w \
    | gh secret set CLAUDE_CODE_OAUTH_TOKEN --repo "$repo"
  echo "$repo: CLAUDE_CODE_OAUTH_TOKEN set"
done
