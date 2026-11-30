#!/usr/bin/env bash
# ABOUTME: Runs the workspace checks used by agent hooks from any working directory.
# ABOUTME: Optionally rebuilds core serializers and checks committed generated output for drift.
set -uo pipefail

root="$(CDPATH='' cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)" || exit 1
cd -- "$root" || exit 1

failed=0
run_check() {
  local label="$1" directory="$2" status
  shift 2
  printf '\n== %s ==\n' "$label"
  if (cd -- "$directory" && "$@"); then
    status=0
  else
    status=$?
    failed=1
  fi
  printf '%s: exit %s\n' "$label" "$status"
}

# Called by run_check in generated-code mode.
# shellcheck disable=SC2329
check_generated() (
  local pathspec=':(glob)packages/core/**/*.g.dart'
  local status tracked_paths path
  status="$(git status --porcelain --untracked-files=all -- "$pathspec")" || return 1
  if [[ -n "$status" ]]; then
    printf 'Generated files must be clean before regeneration:\n%s\n' "$status" >&2
    return 1
  fi

  tracked_paths="$(mktemp)" || return 1
  trap 'rm -f -- "$tracked_paths"' EXIT
  git ls-files -z -- "$pathspec" > "$tracked_paths" || return 1
  cd -- "$root/packages/core" || return 1
  dart run build_runner clean || return 1
  # Remove tracked outputs too: build_runner may leave orphaned serializers behind.
  while IFS= read -r -d '' path; do
    rm -f -- "$root/$path" || return 1
  done < "$tracked_paths"
  dart run build_runner build || return 1

  cd -- "$root" || return 1
  status="$(git status --porcelain --untracked-files=all -- "$pathspec")" || return 1
  if [[ -n "$status" ]]; then
    printf 'Generated serializer drift:\n%s\n' "$status" >&2
    return 1
  fi
)

if [[ $# -eq 0 ]]; then
  run_check 'Workspace analysis' "$root" dart analyze
  run_check 'Core tests' "$root/packages/core" dart test --reporter expanded
  run_check 'CLI tests' "$root/packages/cli" dart test --reporter expanded
  run_check 'App tests' "$root/packages/app" flutter test --no-pub --reporter expanded
elif [[ $# -eq 1 && "$1" == '--check-generated' ]]; then
  run_check 'Generated serializers' "$root" check_generated
else
  printf 'Usage: bash scripts/verify.sh [--check-generated]\n' >&2
  exit 2
fi

exit "$failed"
