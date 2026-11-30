# Dart quality review

Read [AGENTS.md](../AGENTS.md) before reviewing. Use the requested scope or review the whole checkout when no scope is given. Review source and tests read-only and report concrete paths and line numbers.

| Check | What to inspect | Verdict |
| --- | --- | --- |
| ABOUTME headers | Check that authored Dart files under `packages/` start with exactly two `// ABOUTME: ` lines. The rule applies to project Dart code. Tooling and generated files are exempt. | FAIL for missing or misplaced headers |
| Force unwraps | Inspect production Dart under each package’s `lib/` for postfix `!`. Distinguish true force unwraps from negation and `!=`. Tests may use postfix `!`. Exclude generated code. | FAIL for a production force unwrap |
| TDD coverage | In core and CLI, map authored `lib/src/<path>.dart` to `test/<path>_test.dart` and confirm the test exercises the relevant behavior. Check affected Flutter behavior against app unit, widget, or integration tests. | FAIL for missing required coverage |
| Naming | Review file and symbol names for domain meaning. Flag `Legacy`, `Enhanced`, `Improved`, `Wrapper`, `Manager`, and `Unified`, plus temporal `New` prefixes or suffixes and redundant `Abstract` suffixes. Check the lowercase equivalents in filenames. | FAIL for a naming violation |
| Dead code markers | Look for `// TODO` comments without a nonempty reason in `// TODO(reason):` form and for commented-out executable code. Inspect matches in context. | WARN for genuine findings |

Use `rg` to find candidates, then read each match in context. Report a table with the category, PASS/FAIL/WARN status, and count. List the supporting files and lines. The overall verdict is FAIL if any check fails, WARN if only warnings remain, and PASS otherwise.
