#!/usr/bin/env bash
# Installs pre-commit (if missing) and the repo's hooks from .pre-commit-config.yaml.
set -euo pipefail

# shellcheck source=lib/scripts-common/all.sh
source "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")/lib/scripts-common/all.sh"

if ! cmd_exists pre-commit; then
  echo "pre-commit not found; installing..."
  if cmd_exists pipx; then
    pipx install pre-commit
  else
    python3 -m pip install --user pre-commit
  fi
fi

pre-commit install
echo "pre-commit installed. Run 'pre-commit run --all-files' to check every file."
