#!/usr/bin/env bash
# Reads repository facts from GitHub. Each function uses the GitHub CLI (gh), which must be installed and signed
# in, except gh_latest_release_tag, which needs only curl so installers can use it on a fresh machine.

[[ -n "${_SCRIPTS_COMMON_GH:-}" ]] && return 0
readonly _SCRIPTS_COMMON_GH=1

# Prints the owner/name of the GitHub repository for the current directory.
function gh_current_repo {
  gh repo view --json nameWithOwner --jq .nameWithOwner
}

# Prints a repository's default branch. Usage: gh_default_branch [owner/name] (default: the current repo)
function gh_default_branch {
  local repo="${1:-}"
  [[ -n "$repo" ]] || repo="$(gh_current_repo)"
  gh api "repos/${repo}" --jq .default_branch
}

# Prints the tag of a repository's latest release, or fails when it has none. Needs curl, not gh.
# Usage: gh_latest_release_tag <owner/name>
function gh_latest_release_tag {
  local -r repo="$1"
  # The release page's redirect names the tag, which avoids the rate-limited API and parsing its JSON.
  local url
  url="$(curl -fsSLI -o /dev/null -w '%{url_effective}' "https://github.com/${repo}/releases/latest")" || return 1
  # A repository with no release redirects to its release list, which has no tag in its address.
  [[ "$url" == */releases/tag/* ]] || return 1
  echo "${url##*/releases/tag/}"
}
