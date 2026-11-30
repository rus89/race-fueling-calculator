---
name: tdd-dart
description: Guides TDD workflow for Dart development — invoke before writing any implementation code for a feature or bugfix
user-invocable: false
---

# TDD Workflow for Dart

Follow these three phases in order. Do not skip ahead to Phase 2 until Phase 1 is confirmed complete.

---

## Phase 1: Red — Write a failing test

**1. Locate the correct test file.**

Test files mirror the source tree:

| Source file | Test file |
|---|---|
| `packages/core/lib/src/engine/foo.dart` | `packages/core/test/engine/foo_test.dart` |
| `packages/cli/lib/src/commands/bar.dart` | `packages/cli/test/commands/bar_test.dart` |
| `packages/app/lib/presentation/widgets/baz.dart` | `packages/app/test/presentation/widgets/baz_test.dart` |

If the source file does not exist yet, create the test file first anyway — the test drives the design.

**2. Write the test.**

- Describe the observable behavior and expected result.
- One `test()` block per distinct behavior.
- Use `expect()` with concrete values; avoid asserting on mocks.

**3. Run the test suite for the affected package and confirm it FAILS.**

```bash
# For core package changes:
cd packages/core && dart test

# For CLI package changes:
cd packages/cli && dart test

# For Flutter app changes:
cd packages/app && flutter test
```

Fix compile errors first. Verify that the test fails for the behavior you are implementing.

**4. Sanity-check the failure.**

If the test passes on the first run, investigate whether the behavior already exists or the test misses the intended regression.

---

## Phase 2: Green — Make the test pass with minimal code

**1. Write only enough implementation to satisfy the failing test.**

Do not add logic, parameters, or branches that the test does not require. YAGNI applies here strictly.

**2. Run the test and confirm it passes.**

Re-run the failing test with the same runner and confirm the assertion passes.

**3. Run the full suite to confirm no regressions.**

```bash
(cd packages/core && dart test)
(cd packages/cli && dart test)
(cd packages/app && flutter test)
```

Fix any regressions before moving to Phase 3.

---

## Phase 3: Refactor — Clean up while staying green

**1. Check for duplication.**

Look for similar logic elsewhere in the package. If duplication exists, extract it — but only after the tests are green.

**2. Verify naming against `AGENTS.md`.**

- No temporal or historical context in names (`New`, `Legacy`, `Enhanced`, `Improved`, `Unified`).
- No implementation details in names (`ZodValidator`, `JSONParser`).
- Names describe what the code *does*, not how it does it.

**3. Verify ABOUTME headers on each authored Dart file under `packages/`.**

Open each authored Dart file with two lines that describe its purpose.

```dart
// ABOUTME: <one sentence describing what this file does>
// ABOUTME: <a second sentence describing the file’s role>
```

Leave generated files under the generator’s control.

**4. Run tests again — they must stay green.**

```bash
(cd packages/core && dart test)
(cd packages/cli && dart test)
(cd packages/app && flutter test)
```

**5. Run static analysis — must pass with no issues.**

```bash
dart analyze
```

Resolve every warning and error. Do not suppress diagnostics without Milan's approval.

---

## Conventions enforced by this workflow

- **ABOUTME headers**: Use two `// ABOUTME: ...` lines for authored Dart under `packages/`.
- **No force-unwraps**: do not use `!` on nullable values in production code — use null checks or pattern matching
- **Test file naming**: always end in `_test.dart`
- **One behavior per test**: one `test()` block per observable behavior, not one per line of implementation
- **No mock-only tests**: tests must exercise real logic; if a test only verifies mock interactions it is not a real test — flag it to Milan immediately
