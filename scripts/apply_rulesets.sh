#!/usr/bin/env bash
# Creates or updates branch rulesets on a repo from JSON files (default: .github/rulesets/*.json).
#
# Usage: apply_rulesets.sh [-r owner/repo] [-a octo_sts_app_id] [ruleset.json ...]
#   -r  Target repo (default: the current directory's GitHub repo).
#   -a  Octo STS GitHub App ID (801323) allowed to bypass the "main" and "tags" rulesets, so the
#       promote workflow can push to main and the release workflow can create tags.
set -euo pipefail

# shellcheck source=lib/scripts-common/all.sh
source "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")/lib/scripts-common/all.sh"

repo=""
app_id=""
while getopts "r:a:h" opt; do
  case "$opt" in
    r) repo="$OPTARG" ;;
    a) app_id="$OPTARG" ;;
    *) usage_from_header; exit 1 ;;
  esac
done
shift $((OPTIND - 1))
repo="${repo:-$(gh_current_repo)}"
files=("$@")
[[ ${#files[@]} -gt 0 ]] || files=(.github/rulesets/*.json)

for file in "${files[@]}"; do
  name="$(jq -r .name "$file")"
  body="$(cat "$file")"
  if [[ ("$name" == "main" || "$name" == "tags") && -n "$app_id" ]]; then
    body="$(jq --argjson id "$app_id" \
      '.bypass_actors = [{actor_id: $id, actor_type: "Integration", bypass_mode: "always"}]' <<<"$body")"
  fi
  id="$(gh api "repos/$repo/rulesets" --jq ".[] | select(.name == \"$name\") | .id")"
  if [[ -n "$id" ]]; then
    gh api -X PUT "repos/$repo/rulesets/$id" --input - <<<"$body" >/dev/null
    echo "Updated ruleset '$name' on $repo"
  else
    gh api -X POST "repos/$repo/rulesets" --input - <<<"$body" >/dev/null
    echo "Created ruleset '$name' on $repo"
  fi
done
