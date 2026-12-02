#!/usr/bin/env bash
# ABOUTME: Runs the workspace checks used by agent hooks from any working directory.
# ABOUTME: Provides optional serializer, web release, and journal verification modes.
set -uo pipefail

root="$(CDPATH='' cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)" || exit 1
cd -- "$root" || exit 1

failed=0
journal=0
web=0
generated=0
scratch=''
active_check=''
failure_details=''

run_check() {
  local key="$1" label="$2" directory="$3" status
  shift 3
  active_check="$key"
  printf '\n== %s ==\n' "$label"
  (cd -- "$directory" && "$@") 2>&1 | tee "$scratch/$key.log"
  status=${PIPESTATUS[0]}
  printf -v "${key}_exit" '%s' "$status"
  active_check=''
  if [[ $status != 0 ]]; then
    failed=1
    # Repeat bounded diagnostics at the end so callers that keep only an output
    # tail still see an early failure after verbose passing suites.
    failure_details+=$'\n'"$label: exit $status"$'\n'"$(tail -c 1500 "$scratch/$key.log")"$'\n'
  fi
  printf '%s: exit %s\n' "$label" "$status"
  return "$status"
}

test_counts() {
  # The expanded reporter uses the same counters for progress and its final
  # line. Only use the final line, which is absent when a suite stops early.
  awk '
    { gsub(/\033\[[0-9;]*m/, ""); sub(/\r$/, "") }
    /^[0-9]+:[0-9][0-9] \+[0-9]+( ~[0-9]+)?( -[0-9]+)?: (All tests passed!|Some tests failed\.|All tests skipped\.)$/ {
      skipped = failed = 0
      for (i = 3; i <= 4; i++) {
        if ($i ~ /^~/) skipped = substr($i, 2) + 0
        if ($i ~ /^-/) failed = substr($i, 2) + 0
      }
      counts = sprintf("%d passed, %d failed, %d skipped", substr($2, 2), failed, skipped)
    }
    /^No tests ran\.$/ { counts = "0 passed, 0 failed, 0 skipped" }
    END { if (counts != "") print counts }
  ' "$1"
}

journal_check() {
  local key="$1" label="$2" run_exit="$3" result_var="${1}_exit" status counts
  status=${!result_var:-}
  printf ' %s ' "$label"
  if [[ $status == 0 ]]; then
    printf '**passed**'
  elif [[ -n $status ]]; then
    printf '**failed** (exit %s)' "$status"
  elif [[ $key == "$active_check" ]]; then
    printf '**interrupted** (exit %s)' "$run_exit"
  else
    printf '**skipped**'
  fi
  if [[ ( $key == core || $key == cli || $key == flutter ) && -f "$scratch/$key.log" ]]; then
    counts=$(test_counts "$scratch/$key.log")
    if [[ -n $counts ]]; then
      printf ' (%s)' "$counts"
    else
      printf ' (no final test count)'
    fi
  fi
  printf '.'
}

finish() {
  local run_exit="$1"
  if [[ -n $failure_details ]]; then
    printf '\n== Failed checks ==\n%s' "$failure_details"
  fi
  if [[ $journal == 1 ]]; then
    # The Markdown needs literal backticks around the commit.
    # shellcheck disable=SC2016
    printf '\n== Journal draft ==\n\nTested commit `%s`%s.' "$tested_commit" "$worktree_note"
    journal_check analysis 'Workspace analysis' "$run_exit"
    journal_check core 'Core tests' "$run_exit"
    journal_check cli 'CLI tests' "$run_exit"
    journal_check flutter 'Flutter tests' "$run_exit"
    if [[ $generated == 1 ]]; then
      journal_check serializers 'Generated serializers' "$run_exit"
    fi
    journal_check build 'Web build' "$run_exit"
    journal_check browser 'Chrome smoke check' "$run_exit"
    printf '\n'
  fi
  exit "$run_exit"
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

usage() {
  printf 'Usage: bash scripts/verify.sh [--journal] [--web | --check-generated]\n' >&2
  exit 2
}

for option in "$@"; do
  case "$option" in
    --journal) [[ $journal == 0 ]] || usage; journal=1 ;;
    --web) [[ $web == 0 ]] || usage; web=1 ;;
    --check-generated) [[ $generated == 0 ]] || usage; generated=1 ;;
    *) usage ;;
  esac
done
[[ $web == 0 || $generated == 0 ]] || usage

if [[ $journal == 1 ]]; then
  tested_commit=$(git rev-parse HEAD) || exit 1
  worktree_changes=$(git status --porcelain) || exit 1
  worktree_note=''
  if [[ -n $worktree_changes ]]; then
    worktree_note=' (working tree included local changes)'
  fi
fi
scratch=$(mktemp -d) || exit 1
trap 'rm -rf -- "$scratch"' EXIT
if [[ $journal == 1 || $web == 1 ]]; then
  trap 'finish 130' INT
  trap 'finish 143' TERM
fi

if [[ $generated == 1 ]]; then
  run_check serializers 'Generated serializers' "$root" check_generated
else
  run_check analysis 'Workspace analysis' "$root" dart analyze
  run_check core 'Core tests' "$root/packages/core" dart test --reporter expanded
  run_check cli 'CLI tests' "$root/packages/cli" dart test --reporter expanded
  run_check flutter 'App tests' "$root/packages/app" flutter test --no-pub --reporter expanded
  if [[ $web == 1 ]] && run_check build 'Web build' "$root/packages/app" \
    flutter build web --release --no-pub --no-web-resources-cdn --output "$scratch/web"; then
    run_check browser 'Chrome smoke check' "$root" \
      python3 scripts/preview-web.py --smoke "$scratch/web"
  fi
fi

finish "$failed"
