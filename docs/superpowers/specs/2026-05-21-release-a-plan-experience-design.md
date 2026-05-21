# Release A — "A plan you can actually follow" — Design

**Date:** 2026-05-21
**Status:** Approved design — ready for implementation planning
**Supersedes nothing.** Extends the v1.1 Flutter app (`packages/app`), engine (`packages/core`), and CLI (`packages/cli`).

---

## 1. Context & motivation

The v1.0 (CLI + engine) and v1.1 (Flutter web app "Bonk") builds shipped a working MVP, live as `1.0.0-beta.1` on Cloudflare Pages. A review with Milan surfaced a structural problem, not a set of bugs:

> "It tells you to have 12/20g of CH every 15min, which is not possible. You either get the whole gel, or maybe half, but you will never get 12g."

The engine distributes a smooth gram-per-slot carb target, the allocator rounds whole products into each slot, and the UI shows the abstract per-slot target (`12/20g`). A 15-minute slot is an engine-internal construct — it is not something an athlete acts on. The plan a human can follow is a list of **discrete actions** at real clock times.

This single realisation also explains two other complaints:

- **The output feels untrustworthy** — because it is expressed in an abstraction that does not map to eating.
- **The flag/warning messages look unfinished** — validators emit raw strings and the UI splits them on a `' — '` heuristic.

Two further complaints are about input noise:

- **The Setup rail is a noisy wall** — race, discipline, duration, distribution curve, ~25 inventory steppers, and aid stations are all shown at once.
- **The default plan ships with a pile of preselected gels** that the user must deselect before building their own plan.

## 2. Release decomposition (context)

The full improvement scope was decomposed into four releases. This spec covers **Release A only**. The others are recorded here for context and are out of scope:

- **Release A — "A plan you can actually follow"** *(this spec)* — discrete consumption model, structured warnings, output redesign, Setup-rail essentials-first restructure.
- **Release B — "Your races & your kit"** — athlete profiles, save/manage multiple plans, in-app product library editing, export/share.
- **Release C — "Plan from the real race"** — GPX route import, weather forecast, altitude + climbing-effort engine, real heat model.
- **Release D — "The whole race day"** — pre-race fuelling, post-race recovery.

Release A is sequenced first because the plan representation is foundational: export, pre/post-race, and GPX all consume it, so getting it right first avoids rework.

## 3. Release A scope

In scope:

1. **Engine** — reshape `FuelingPlan` into a discrete consumption model (solid events + drink background + rolling carb curve).
2. **Structured warnings** — extend `Warning` with `code` / `title` / `detail`; validators emit structured warnings.
3. **App output redesign** — rebuild the centre pane (plan canvas) around discrete events.
4. **App Setup rail** — essentials-first restructure with an "add your kit" picker; empty default kit.
5. **CLI adaptation** — adapt the CLI renderer to the new engine output (no new CLI features).

Explicitly out of scope (see §13).

## 4. Engine — the discrete plan model

### 4.1 New output shape of `FuelingPlan`

`FuelingPlan` is reshaped. The per-slot `PlanEntry` and `ProductServing` types are **retired** and replaced:

```
FuelingPlan
  raceConfig : RaceConfig            (unchanged)
  events     : List<FuelEvent>       (discrete solid intakes, time-ordered)
  drinks     : List<DrinkPlan>       (sip-background instructions; typically one)
  carbCurve  : List<CarbSample>      (rolling 60-min g/hr over the race)
  summary    : PlanSummary           (mostly unchanged)
  warnings   : List<Warning>         (structured — §5)
```

**`FuelEvent`** — one discrete solid intake action:

```
time               : Duration   (clock offset from race start)
distanceMark       : double?     (km, when the race is distance-based)
productId          : String
productName        : String
portion            : double      (multiple of 0.5 — whole or half)
carbs              : double      (g, for this event)
caffeineMg         : double
atAidStation       : bool
cumulativeCarbs    : double      (running total, events + drink, at this time)
cumulativeCaffeineMg : double
```

**`DrinkPlan`** — one sip-background instruction:

```
productId        : String
productName      : String
sipRateMlPerHour : double         (e.g. 500 — one bottle per hour)
carbsPerHour     : double
caffeineMgPerHour: double
bottles          : List<BottleSegment>
```

**`BottleSegment`** — one bottle's coverage window:

```
index             : int          (1-based)
startTime         : Duration
endTime           : Duration
refilledAtAidStation : bool       (true when this bottle is a refill at an aid station)
```

**`CarbSample`** — one point on the rolling-intake curve:

```
time         : Duration
rollingGPerHr: double             (carbs in the trailing 60-min window, as g/hr)
```

All new types are `@JsonSerializable`, `Equatable`, immutable, with `copyWith` where a copy is genuinely needed. ABOUTME headers on every new file.

### 4.2 Pipeline changes

`generatePlan(raceConfig, athleteProfile, library)` keeps its 7-step shape. The slot grid survives **internally** for rolling-window math and never reaches the output:

1. Environmental adjustments — **unchanged** (the made-up heat formula and linear altitude model stay; real models are Release C — do not "fix" them here).
2. `buildTimeline` → slots — unchanged, internal only.
3. `distributeCarbs` → per-slot targets — unchanged, internal only.
4. `allocateProducts` → gel fires + drink sip background. **Changed:** gains half-portion logic (§4.3).
5. **New `assemblePlan` step** → converts allocation output into `events` + `drinks` + `carbCurve`.
6. `validatePlan` → structured `Warning` list (§5).
7. `summary` → `PlanSummary`.

The allocator's existing logic — gel-debt accumulator, 65% drink cap, aid-station refill — is **reused, not rewritten**. The new work is half-portion evaluation and the assembler.

### 4.3 Half-portion allocation

The allocator may schedule a **half** portion of a solid product when a half measurably tightens the fit (rolling intake vs target) better than rounding to a whole portion or skipping. Rules:

- Allowed portions: positive multiples of `0.5`.
- A half is chosen only when it reduces `|rolling − target|` versus the whole-or-nothing alternatives, within the existing gel-debt / oversize-cushion constants.
- Whole portions remain the default; halves are the exception, not the norm.
- Drinks are never "half" — they are continuous (the `DrinkPlan` background).

The allocator constants (`_gelDebtFireThreshold`, `_gelOversizeFactor`, `_gelOversizeCushion`, etc.) keep their one-paragraph docstrings; any new constant for half-portion evaluation follows the same convention.

### 4.4 Drink background

Liquid products (those with `Product.sipMinutes`) are not discrete events. The assembler produces a `DrinkPlan` per liquid product in the kit (typically one):

- `sipRateMlPerHour` derived from the product serving size and `sipMinutes` (a 500 ml mix with `sipMinutes: 60` → 500 ml/hour).
- `bottles` segmented across the race duration; a segment is marked `refilledAtAidStation` when an aid station in `RaceConfig.aidStations` falls in its window and lists that product in its `refill` list.
- `carbsPerHour` / `caffeineMgPerHour` from the product's per-serving values and sip rate.

If the kit has multiple liquid products, each gets its own `DrinkPlan` entry. No attempt is made in Release A to blend them.

### 4.5 Rolling carb curve

`carbCurve` is sampled every **5 minutes** of race time. Each `CarbSample.rollingGPerHr` is the total carbs (discrete events + drink contribution) consumed in the trailing 60-minute window, expressed as g/hr; before the 1-hour mark it is the carbs consumed so far scaled to g/hr.

The rolling-window computation is a **single shared function**, also used by the validator's gut-tolerance check, so the displayed curve and the warnings can never contradict each other.

`PlanSummary.averageGPerHr` (already exists) stays as the headline metric: total carbs ÷ race-duration-hours.

### 4.6 Empty-kit behaviour

When `RaceConfig` has no usable products, `generatePlan` returns a valid `FuelingPlan` with empty `events`, empty `drinks`, an empty `carbCurve`, and a zeroed `summary`. It does **not** throw and does **not** substitute a default kit. The app short-circuits to an empty state before this matters (§7), but the engine must remain total.

## 5. Structured warnings

`Warning` is extended; the engine stops concatenating strings.

```
Warning
  severity : Severity              (critical | advisory — unchanged enum)
  code     : WarningCode           (NEW — enum identifying the check)
  title    : String                (NEW — short headline, e.g. "Gut tolerance exceeded")
  detail   : String                (NEW — the explanation, with concrete numbers)
  context  : Map<String, Object?>? (NEW — optional structured values for rendering)
```

The existing `message: String` and `entryIndex: int?` fields are removed. `entryIndex` pointed at a `PlanEntry`, which no longer exists; warnings are window-based, so they carry their time/number context in `detail` and `context` instead.

`WarningCode` enumerates the existing checks: `gutToleranceExceeded`, `singleSourceOverload`, `caffeineCeiling`, `lowGlucoseFructoseRatio`, `fuelingGap`, `carbDrop`, `aidStationUndefined` (extend as the validator requires).

`plan_validator.dart` constructs each `Warning` directly with a `title` and a `detail`. The app's `FlagCard` renders `title` and `detail` straight from the struct — the `indexOf(' — ')` split heuristic and its `TODO(v1.2)` breadcrumb are deleted. The CLI's `summary_block.dart` renders the same struct.

## 6. App — output redesign (centre pane)

The centre pane (`plan_canvas.dart`, `timeline_row.dart`) is rebuilt around the new model:

- **Headline stat** — average g/hr as the hero `StatCard`. Supporting cards: total carbs, glucose:fructose, caffeine, fluid, event count.
- **Carb curve** — a new lightweight widget: a sparkline of `carbCurve` rolling g/hr against the target band. Custom-painted, **no new charting dependency**. This replaces the per-slot dual-bar as the at-a-glance "is this plan sound."
- **Action timeline** — a vertical list of `FuelEvent`s: `0:18 · 1 × Maurten Gel 100 · 25 g`. Half portions render as `½ ×`. Aid-station events are marked inline. Replaces the slot-based `TimelineRow`.
- **Drink strip** — a persistent banner rendering the `DrinkPlan`: `Sip Drink Mix 320 — one 500 ml bottle/hour. Refill at aid 2 (1:45).` Separate from the discrete list because drinking is continuous.
- **Diagnostics rail** — consumes structured `Warning`s via the rebuilt `FlagCard`. `RatioBar` and `CaffeineMeter` logic is unchanged; they read `summary` totals as before.

The colour-usage doctrine (severity in `ink`/`ink2`; colour carries severity only through bars/dots/icons) and the existing accessibility patterns (`Semantics(container) + ExcludeSemantics`, composed labels, key-pinned geometry) are preserved across all rebuilt widgets.

## 7. App — Setup rail essentials-first

`setup_rail.dart` and its panels are restructured into three tiers:

- **Essentials** — always visible: race duration, body mass, carb target (g/hr). These alone are enough to generate a plan.
- **Your kit** — replaces the ~25-stepper wall. An "Add product" picker (browse/search the built-in library); only added products are shown, each with a quantity stepper and a remove affordance. Inventory order is preserved on increment (existing Phase C behaviour).
- **Refine** — an expandable detail area: discipline, distribution curve, aid stations, unit system. Off the primary surface until the user opens it.

**Empty default kit.** `PlannerState.seed()` is changed so a fresh plan (and "start over") has an **empty inventory**. The seed still supplies neutral essential defaults (a default duration, body mass, and carb target) so the essentials are pre-filled; only the kit starts empty. `isSeedFallback` behaviour is unchanged.

**Empty-plan state.** When the kit is empty, the centre pane shows an empty state — "Add products to your kit to generate a plan" — pointing at the Your-kit section. This replaces the engine "fallback kit" idea entirely: there is no hidden default kit. The app does not call the engine for a plan view until the kit has at least one usable product (the engine still handles the empty case totally per §4.6).

The plan auto-generates and updates live as essentials and kit change. Release A does **not** add manual timeline editing — the engine proposes the whole plan.

## 8. CLI adaptation

The engine output type changes, so the CLI must adapt to compile and stay correct. No new CLI features.

- `plan_table.dart` — the plan table becomes an **event list**: clock time, product, portion, carbs, cumulative carbs. Aid-station events marked.
- The `DrinkPlan` prints as its own block above or below the event table.
- `summary_block.dart` — renders structured `Warning`s (`title` + `detail`).
- `plan_command.dart` — the `plan generate` command wiring updates to the new types.

**No storage migration.** The CLI persists `RaceConfig` (the input) under plan names via `savePlan`/`loadPlan` — it does **not** persist generated `FuelingPlan` objects. Reshaping `FuelingPlan`/`PlanEntry` therefore needs no CLI storage migration. `RaceConfig` is unchanged by Release A, so its v2 schema is untouched.

## 9. Files affected

**`packages/core`:**
- New: `lib/src/models/fuel_event.dart`, `drink_plan.dart` (with `BottleSegment`), `carb_sample.dart`.
- New: `lib/src/engine/plan_assembler.dart` (the §4.5 assembler) — or fold into the allocator if that proves cleaner during planning.
- Reshaped: `lib/src/models/fueling_plan.dart` (retire `PlanEntry`, `ProductServing`).
- Reshaped: `lib/src/models/warning.dart` (`code`/`title`/`detail`/`context`; drop `message`/`entryIndex`).
- Changed: `lib/src/engine/product_allocator.dart` (half-portion logic), `plan_engine.dart` (wire assembler), `plan_validator.dart` (structured warnings).
- New shared: a rolling-window helper used by both the assembler and the validator.
- Regenerate all affected `.g.dart` files; update `lib/core.dart` barrel exports.

**`packages/cli`:**
- Changed: `plan_table.dart`, `summary_block.dart`, `plan_command.dart`, and their tests.

**`packages/app`:**
- Changed: `plan_canvas.dart`, `timeline_row.dart` (→ event-based), `stat_card.dart` usage, `flag_card.dart` (structured), `diagnostics_rail.dart`.
- New: a carb-curve sparkline widget, a drink-strip widget, an "add product" kit picker widget, an empty-plan state widget.
- Changed: `setup_rail.dart` + section panels (three-tier restructure), `PlannerState.seed()` (empty kit).
- Provider wiring updated where the plan shape flows through (`planProvider` and consumers).

## 10. Data, schema & migration

- `FuelingPlan` is not persisted by either the app (`PlanStorageLocal` persists `PlannerState`, regenerates the plan) or the CLI (persists `RaceConfig`). Reshaping it needs **no storage migration**.
- `RaceConfig` is unchanged — schema v2 untouched.
- `PlannerState.seed()` changes value (empty inventory) but not shape — no `PlannerState` schema change; `isSeedFallback` and its `@JsonKey(defaultValue: false)` are untouched.
- A previously-saved `PlannerState` blob with a populated inventory still loads and works — it is a valid kit, just not empty. No migration needed; existing beta users keep their kit.

## 11. Error handling

- **Empty kit** — not an error. Engine returns an empty `FuelingPlan` (§4.6); app shows the empty-plan state (§7).
- **Missing product ID** in the kit — the allocator already emits a warning and skips; this becomes a structured `Warning` with an appropriate `code`.
- **Corrupt stored state** — unchanged; the existing `PlanStorageException` / recovery-banner path (PB-DATA-1) is not touched by Release A.
- **Non-finite inputs** — the existing `NaN`/`Infinity` guards in `AthleteProfile.fromJson` and the UI interpolations are preserved; new numeric fields (`portion`, `rollingGPerHr`) get finite asserts in debug and safe coercion in release, matching the established pattern.

## 12. Testing strategy

TDD throughout, per project rules (`tdd-dart` skill before any implementation code). Target ≥80% coverage on engine logic.

- **Core engine** (heaviest coverage):
  - Event assembly — a fixed `RaceConfig` + kit produces an expected `List<FuelEvent>` (golden-style: assert exact times, products, portions).
  - Half-portion logic — cases where a half is and is not chosen.
  - Rolling carb curve — `carbCurve` values for a known plan; the shared rolling-window function tested directly.
  - Drink background — `DrinkPlan` bottle segmentation, refill marking, per-hour carbs.
  - Structured warnings — each `WarningCode` path produces the expected `title`/`detail`.
  - Empty-kit totality — `generatePlan` with no products returns a zeroed plan, does not throw.
- **CLI** — table/summary tests updated for the event-list rendering and structured warnings.
- **App** — widget tests for the rebuilt plan canvas, carb-curve widget, drink strip, event timeline, structured `FlagCard`, the essentials-first rail, the kit picker, and the empty-plan state. Accessibility patterns re-asserted (Semantics composition, key-pinned geometry).
- The full existing suite (877 tests) stays green or is deliberately updated where the contract changed; every contract change is intentional and recorded in the implementation plan.
- `dart analyze` clean across the workspace; `dart format` applied.

## 13. Out of scope (deferred)

Deferred to Releases B–D or later, and explicitly **not** in Release A:

- Athlete profiles, save/manage multiple plans, in-app product library editing, export/share (Release B).
- GPX route import, weather forecast, altitude + climbing-effort engine, real heat/WBGT model (Release C).
- Pre-race fuelling, post-race recovery (Release D).
- A dedicated visual polish pass — Release A is structural only; aesthetics are judged afterward and addressed separately if still needed.
- Manual timeline editing (drag/add/remove events) — the plan stays auto-generated.
- Fixing the made-up heat formula and linear altitude model — Release C owns the environmental engine.

## 14. Risks & open decisions

- **Wide blast radius.** Reshaping `FuelingPlan`/`PlanEntry` touches all three packages. Mitigation: TDD, and the implementation plan phases core → CLI → app so each layer is green before the next starts.
- **Allocator regression risk.** Half-portion logic changes a well-tested allocator. Mitigation: tests-first; the existing allocator tests are updated deliberately, not deleted to make green.
- **Curve/warning consistency.** The displayed carb curve and the gut-tolerance warning must agree. Mitigation: a single shared rolling-window function (§4.5) — this is a hard requirement, not a convenience.
- **No design decisions left open.** All design forks (plan model, portions, setup-rail structure, visual scope, default kit) were resolved during brainstorming. Two implementation-level choices are deliberately left to the planning pass: whether the assembler is its own file or folded into the allocator, and the exact neutral default values for the seed essentials.
