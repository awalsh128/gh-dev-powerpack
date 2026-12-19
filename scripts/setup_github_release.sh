#!/usr/bin/env bash
# Sets up a repository for the release-flow, npm-publish and vscode-extension sets with Octo STS:
# creates the 'release' environment (main and staging only), turns on immutable releases and, for a public
# repository, private vulnerability reporting, checks that
# the Octo STS trust policies are on the default branch, and applies the rulesets with the Octo STS
# app allowed to bypass main. Prints the step only the website can do (installing the app). Safe to rerun.
#
# Usage: setup_github_release.sh [-n] [-r owner/repo] [-e environment]
#   -n  Dry run: print what would be done.
#   -r  Target repo (default: the current directory's GitHub repo).
#   -e  Environment name (default: release).
# Run it from the repository's root, with `gh` logged in as an admin of the repository.
set -euo pipefail

# shellcheck source=lib/scripts-common/all.sh
source "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")/lib/scripts-common/all.sh"

DRY_RUN=false
repo=""
environment="release"
# shellcheck disable=SC2034 # DRY_RUN is read by dryrun_enabled and dryrun_run.
while getopts "nr:e:h" opt; do
  case "$opt" in
    n) DRY_RUN=true ;;
    r) repo="$OPTARG" ;;
    e) environment="$OPTARG" ;;
    *) usage_from_header; exit 1 ;;
  esac
done
here="$(path_script_dir)"
repo="${repo:-$(gh_current_repo)}"

echo "Repository: $repo"
default_branch="$(gh_default_branch "$repo")"
app_id="$(gh api /apps/octo-sts --jq .id)"

console_step "Environment '$environment' (main and staging only)"
dryrun_run gh api -X PUT "repos/$repo/environments/$environment" \
  -F deployment_branch_policy[protected_branches]=false \
  -F deployment_branch_policy[custom_branch_policies]=true --silent
existing="$(gh api "repos/$repo/environments/$environment/deployment-branch-policies" \
  --jq '.branch_policies[].name' 2>/dev/null || true)"
for branch in main staging; do
  if grep -qx "$branch" <<<"$existing"; then
    echo "$branch is already allowed."
  else
    dryrun_run gh api -X POST "repos/$repo/environments/$environment/deployment-branch-policies" \
      -f name="$branch" -f type=branch --silent
  fi
done

console_step "Immutable releases (published tags and assets can no longer change)"
if [[ "$(gh api "repos/$repo/immutable-releases" --jq .enabled 2>/dev/null || echo false)" == "true" ]]; then
  echo "Already enabled."
else
  dryrun_run gh api -X PUT "repos/$repo/immutable-releases" --silent
fi

console_step "Private vulnerability reporting (public repositories; SECURITY.md links to it)"
if [[ "$(gh api "repos/$repo" --jq .private)" == "true" ]]; then
  echo "Private repository; skipped."
elif [[ "$(gh api "repos/$repo/private-vulnerability-reporting" --jq .enabled 2>/dev/null || echo false)" == "true" ]]; then
  echo "Already enabled."
else
  dryrun_run gh api -X PUT "repos/$repo/private-vulnerability-reporting" --silent
fi

console_step "Octo STS trust policies on $default_branch"
policies=0
for dir in .github/chainguard; do
  for file in "$dir"/*.sts.yaml; do
    [[ -e "$file" ]] || continue
    policies=$((policies + 1))
    if gh api "repos/$repo/contents/$file?ref=$default_branch" --silent 2>/dev/null; then
      echo "ok       $file"
    else
      echo "missing  $file (commit it to $default_branch; Octo STS reads it from there)"
    fi
  done
done
if [[ "$policies" -eq 0 ]]; then
  echo "No .github/chainguard/*.sts.yaml here. Bootstrap the release sets first."
fi

console_step "Rulesets (Octo STS app $app_id may bypass main and tags)"
if [[ -d .github/rulesets ]]; then
  dryrun_run "$here/apply_rulesets.sh" -r "$repo" -a "$app_id"
else
  echo "No .github/rulesets here; skipped."
fi

console_manual "Install the Octo STS app on $repo (Only select repositories):
         https://github.com/apps/octo-sts"
