> [!NOTE]
> Last revision: 2026-12-21 — after v2.9.1 and the December upstream sweep (`upstream-prs-catalog-2026-12-21.md`).

# Internal roadmap

## Summary

The initial plans are done. Since the fork started (v2.0, October 2025) we shipped 26 releases. The library has 146
assertions in 20 domains and 1,168 generated variants. It has zero dependencies, generics, codegen, opt-in synctest,
leak checks, options on `New`, and semantic and ordered JSON/YAML comparison. All go-openapi repos and go-swagger use it.

What is left fits in three short lists:

1. **Sweep fixes:** the December sweep found 24 bugs that affect us; the ledger and public roadmap are stale.
2. **Two pieces of work:** the codegen safety rail for emitted generic methods, and the go1.27 floor once go1.28 ships.
3. **One feature:** the test-suite survey, which is tentative for v2.10 in March 2027.

Everything else is parked under "enhancements" and waits for real demand.

This plan is the internal companion to `docs/doc-site/project/maintainers/ROADMAP.md`. The public page announces
plans; this one records what we think of them.

## Context

The August 2026 revision planned v2.8 (go1.26 floor), v2.9 (test suites), an option channel and the codegen rail. In
practice:

- v2.8.0 (2026-09-07) shipped both the go1.26 floor and the option channel (`WithHunkSize`). The option channel was
  marked "no release target" and shipped first anyway.
- v2.9.0 (2026-12-14) shipped `enable/go-yaml`, `JSONEqOrdered*` and `YAMLEqOrdered*`, driven by swag's buggy ordered
  helpers. The work was not on the August plan. It took the v2.9 slot, so test suites moved to v2.10 in the public roadmap.
- The codegen safety rail is only half done: the source side has shipped, the emit side has not.

Archived plans, for reference:

| Plan | Outcome |
|---|---|
| `archives/collect-failnow-cancel-split.md` | ✅ `CollectT.FailNow` is tick-only, `Cancel`/`Cancelf` added — v2.5 |
| `archives/synctest-async-assertions.md` | ✅ `WithSynctest*` wrappers — v2.5 |
| `archives/fdleak-macos.md` | ✅ darwin `NoFileDescriptorLeak` with a `Kind` enum — v2.5 |
| `archives/collectT-interface-tb-interop.md` | ⛔ parked; listed under "Dropped endeavors" on the public roadmap |
| `archives/generic-forward-methods.md` | ✅ 110 go1.27 generic methods per package — v2.7.0 |
| `archives/ordered-assertions.md` (+ prototype) | ✅ `enable/go-yaml`, ordered assertions, consumers migrated — v2.9.0 |
| `archives/webhook-announcements-rollout.md` | ✅ all 15 PRs merged (checked 2026-12-21) |
| `archives/upstream-*` (4 files) | Sweeps of 2026-02, 2026-04 and 2026-08; open items carried over below |

The `fred/plans` branch also keeps six January documents that were already gone from this folder:
`v3-roadmap.md`, `error-aware-assertions.md`, `ecosystem-libraries.md`, `COMPETITIVE_ANALYSIS.md`,
`new-safety-features.md`, `hugo-search-improvements.md`. Most of their ideas shipped (`JSONUnmarshalAsT`,
`YAMLUnmarshalAsT`, `NoGoRoutineLeak`, `NoFileDescriptorLeak`, exported spew/difflib in `internal/tools`). Two did
not: `Result[T]` / `EventuallyT` (superseded by the dropped `Must` helper) and `JSONPointerT`, listed under
enhancements below.

## Trajectory

1. Maintenance
   > The default state. Nothing here needs a decision.

   1. ✅ Upstream sweep (2026-12-21): 24 bugs affect us; fixes planned for v2.9.2 in `december-sweep-fixes.md`
   2. ⚠️ Ledger and public roadmap catch-up [📚]
   3. 📝 Patch releases as bugs surface; dependency bumps; doc-site upkeep
   4. 📝 Housekeeping: stale branches and worktrees [🛠️]

2. 📝 Codegen safety rail, emit side [🛠️]
   > Small and self-contained. Can ship in any release.

3. 📝 go1.27 floor, once go1.28 is out (expected February 2027)
   > Mechanical. Drops the `//go:build go1.27` guard on the forward files. Fred decided on this in December (decision 10 of the
   > ordered-assertions plan).

4. 🔍 v2.10 — revive test suites (tentative, March 2027)
   > The only real feature left. The approach is settled: survey our own harnesses first. The shape is not.

5. ♥️ Enhancements, parked until someone asks
   > Performance of the document comparers, a few upstream design candidates, JSONPointer.

## Actions

### 🔥 1. Fixes from the December sweep (v2.9.2)

Planned step by step in `december-sweep-fixes.md` (evidence in `upstream-prs-catalog-2026-12-21.md`): seven fix PRs,
a ledger PR, then the release. The ledger PR also covers item 2 below.

First: our own `Eventually` failure trace, which points at `runtime/asm_amd64.s` on every timeout since v2.2.0. Then
five false passes, six panics, nine message defects. Three decisions wait for Fred: #1654 (`Never`), #1969 (`JSONEq`
numbers), yaml/v4.

### ⚠️ 2. Ledger and public roadmap catch-up [📚]

`docs/doc-site/usage/TRACKING.md`:

- None of the 13 August items has a row: #1563, #1930, #1929, #1928, #1910, #1903, #1919, #1893, #1832, #1652, #1654,
  #1934, #1892. Add them with their verdicts after the sweep.
- #1945 (`Must`) still reads "🔍 Monitoring". Fred dropped it on 2026-09-07; move it to "Informational (Not Implemented)".
- The review line still reads "last review: August 2026, next review: November 2026".
- Recount all four summary tables after any row change.

`docs/doc-site/project/maintainers/ROADMAP.md`:

- "Upstream Tracking" still reads "next review: April 2026" and "38 upstream PRs and issues". Both are two sweeps old.
- The v2.9 entry lists go-yaml only; add `JSONEqOrdered` / `YAMLEqOrdered`.
- Add the go1.27 floor once a release is picked for it.

### 📝 3. Codegen safety rail, emit side [🛠️]

- v2.6 shipped the source side: `verifyGuardedFilesLoaded` in `codegen/internal/scanner/buildtags.go` returns
  `ErrGuardedFileDropped` and names the `GOTOOLCHAIN` to rerun with.
- The emit side is still open. `codegen/internal/generator/render.go:25` formats every file with `imports.Process`, which
  uses the `go/parser` of the running toolchain. Below go1.27 that parser rejects a generic method, and line 28 wraps the
  bare "method must have no type parameters" with nothing about the toolchain.
- Fix: probe once before rendering whether the toolchain parses a generic method, or detect the error and wrap it with the same
  `GOTOOLCHAIN=go1.27.0` hint. A test can use the probe-skip that `TestExecute` already has (`7f32ae7`).
- The go1.27 floor (item 4) removes the trigger but not the class: the next language change will hit the same path.

### 📝 4. go1.27 floor

- When go1.28 is out: `go 1.27.0` in every `go.mod`, drop the guard, so `assert_forward_go127.go` merges into
  `assert_forward.go` (same for `require`).
- Update `ForwardGoBuild` and `GenericMethodsGoBuild` in `codegen/internal/model/buildtags.go` so a generic assertion no
  longer gets a guard. Keep the partition machinery: a future go1.28 guard needs it.
- Docs: the `goversion` badges on method rows and the go1.26 caveat in `metrics.md` go away.
- Same pattern as v2.8, which folded the go1.26 `ErrorAsType` files back.

### 🔍 5. Test suites (v2.10, tentative)

Unchanged since August; nothing has started. We dropped upstream `suite` on purpose, because reflection discovery and
pseudo-inheritance kept producing bug reports (#1781, #1836, #1109 still open upstream).

1. Survey the ad-hoc harnesses across the go-openapi repos: table drivers, fixture loaders, golden files, per-suite temp
   dirs and servers, setup/teardown shapes.
2. Sort them: recurring, repo-specific, or a workaround for something the assertion library should offer.
3. Design only from what recurs. The test of a design: three existing harnesses collapse into it.

Constraints we already hold: generics, zero dependencies, explicit registration, no reflection discovery. Lifecycle hooks
and per-test isolation are the parts people value.

If the survey finds nothing worth generalising, we write that down and v2.10 carries something else. swag's
`fixtures_test` is a good first exhibit: v2.9 already shrank it to fixture loading only.

### 📝 6. Housekeeping [🛠️]

- `must-helper` branch and `.worktrees/feat/must-helper`: dropped on 2026-09-07. Delete both.
- `perf/difflib` (2026-01-13, one unmerged commit of difflib benchmarks): keep the numbers somewhere if useful, then delete.
- `dev/claude-setup` (2026-02-24, "archived claude setup"): check it holds nothing `fred/plans` lacks, then delete.
- `fred/plans`: mirror this cleanup (`archives/`), and move the six January documents into `archives/` too.

### ♥️ 7. Enhancements, parked

From the ordered-assertions work [⚡]:

- `JSONEq` on `doctree` nodes instead of decoding into Go values. Fred agrees, but `JSONEq` is used everywhere. Settle
  the behaviour changes first: numbers past float64 precision would differ, and so would repeated keys.
- Compare event by event and build nodes only at the first difference. The lab measured 22 MB against 192 MB for one 5.6 MB
  YAML document (`walkEvents`, uncommitted, `lab/yaml-walk` worktree in the go-yaml repo).
- Shrink `doctree.Node`: `Items` and `Entries` are never both set. It is public through the yaml stubs.
- go-yaml: rendering nested block mappings with anchors, tags and comments is cubic in depth.
- An assertion on YAML comments or layout. Only if a real use case appears [🧪].

From the August sweep (design candidates; decide during the next sweep):

- #1563 — `*AssertionFunc` as type aliases. Check how it reads next to the `require` override in `assertion_types.gotmpl`.
- #1930 — space before `file:line` so IDEs turn it into a link. Cheap, visible every day [🎨].
- #1929 — a `Comparer` interface for `Equal`. With options on `New` it now has a natural home.
- #1928 — unordered nested slices in JSON. Overlaps the `doctree` comparer, which could ignore sequence order behind a flag.
- #1910 — OSS-Fuzz. We fuzz spew and `doctree` locally; ask whether we want continuous coverage [🏁].

Doc-only, cheap [📚]: #1903 (`Zero` is unrelated to `omitempty`/`omitzero`), #1919/#1893 (`EventuallyWith` goroutine
and `FailNow`; v2.5's `Cancel` split changed the answer), #1832 (`New(t)` docs, now with options and generic methods).

Investigations [🔍]:

- #1652/#1654 — `Eventually` never runs the condition; `Never` passes when the timeout beats the condition. Our
  `pollCondition` was rewritten around `context.Context`, so probably gone. Not yet reproduced.
- #1892 — retract `stretchrcom/testify`. Check we carry no such legacy path.
- #1934 — YAML numerics: settled for `enable/go-yaml` (an int and a float differ, decision 8 of the ordered-assertions
  plan). `enable/yaml` keeps its mixed behaviour (`0x10` = `16`, `1` ≠ `1.0`). Only a ledger row is missing.

From January: `JSONPointerT` — type-safe deep assertions via RFC 6901 pointers. No user has asked for it.

## Achievements

### Releases

| Release | Date | Content | |
|---|---|---|---|
| v2.0 | 2025-10 | Zero dependencies (spew, difflib internalized), optional YAML via `enable/yaml`, relint | ⭐⭐⭐ |
| v2.1 | 2026-01-02 | All assertions generated from `internal/assertions`; doc site; deprecated API removed | ⭐⭐⭐ |
| v2.2 | 2026-01-24 | Generics (`T` assertions), `Kind`, `SortedT`; colorized output via `enable/colors`; benchmarks | ⭐⭐ |
| v2.3 | 2026-02-09 | Extensible `Assertions`, `JSONMarshalAsT` family, `NoGoRoutineLeak` | ⭐⭐ |
| v2.4 | 2026-02-25 | API frozen; `NoFileDescriptorLeak` (Linux); `Eventually` with context, `Consistently`; migration tool | ⭐⭐ |
| v2.5 | 2026-04-26 | synctest; `CollectT.Cancel`; fd leaks on macOS; `InEpsilonSymmetric`; `Blocked`; redactors; spew/difflib exported | ⭐⭐ |
| v2.6 | 2026-06-25 | `//go:build` guards in codegen; `ErrorAsType` (go1.26) | ⭐⭐ |
| v2.7 | 2026-08-23 | Generic forward methods (go1.27); `ErrorNotContains`; six failure-message fixes | ⭐⭐⭐ |
| v2.8 | 2026-09-07 | Options on `New`, `WithHunkSize`; go1.26 floor | ⭐⭐ |
| v2.9 | 2026-12-14 | `enable/go-yaml`; semantic `YAMLEq`; `JSONEqOrdered*`, `YAMLEqOrdered*`; `Empty` fix | ⭐⭐⭐ |
| v2.9.1 | 2026-12-21 | `TESTIFY_COLORIZED` busts the test cache; Hugo 0.172 / Relearn 9.6 | |

### Assessment

- **Zero dependencies held for 14 months.** No exception in the root module. The `enable/` pattern absorbed both YAML
  libraries and colors ⭐⭐⭐
- **Codegen paid off.** A new assertion costs one function and an `Examples:` block; codegen derives 8 variants, their
  tests and the doc page. `assert` and `require` export the same functions in every release (301 each today). Build guards
  (v2.6), generic methods (v2.7) and options (v2.8) went in without new templates ⭐⭐⭐
- **Adoption.** All go-openapi repos (January), go-swagger (March). swag, loads, runtime and spec use the ordered assertions
  where the code promises an order ⭐⭐⭐
- **Upstream sweeps found real bugs.** The August sweep fixed four shared bugs and two of our own, all in failure messages.
  The habit lapsed in November ⭐⭐
- **Cadence.** Monthly at first, then quarterly from June on purpose. v2.7 and v2.8 shipped ahead of their slots.
  v2.9 was unplanned and pushed test suites back one release ⭐⭐
- **Weak spots.** The ledger and the public roadmap fall behind between sweeps; the emit-side codegen rail has waited since
  v2.6 👎

## Appendix: ruled out

Written down so it is not re-litigated every sweep:

- **`mock` is not coming back.** Stated in the README.
- **No option-taking assertion signatures.** Options live on `New` (v2.8); package-level functions read flags and variables.
- **No new external dependency in the root module.** Optional features go through `enable/`.
- **`Must` helper** (#1945) — prototyped four forms, dropped 2026-09-07. No correct `assert.Must` exists, and a
  require-only symbol would break the `assert`/`require` symmetry.
- **`NoFieldIsZero`** (#1591/#1601) — prototyped, rejected: ambiguous semantics; each fix adds a knob.
- **`CollectT` redesign / `testing.TB` interop** (#1862) — `testing.TB.private()` blocks a clean proxy; users can write a
  3-line adapter per helper.
- **`NoFileDescriptorLeak` on Windows**, and exporting the goroutine leak checker as a `go.uber.org/goleak` replacement.
