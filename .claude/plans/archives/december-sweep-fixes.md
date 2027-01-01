> [!NOTE]
> Last revision: 2027-01-01 — PR 1 to PR 9 are merged (go-openapi/testify#199 to #207). v2.9.2 has all its fixes.
> Finished: the 2027 roadmap is merged (#208) and v2.9.2 is tagged (`3a55cc5`). The decisions left open are in `v2.10.md`.

# December sweep fixes (v2.9.2)

## Summary

The December upstream sweep (`upstream-prs-catalog-2026-12-21.md`) found 24 bugs that affect us. This plan turns them
into seven PRs, one per domain, one commit per issue, in the order below. A ledger PR and the v2.9.2 release close it.

Three items change behaviour on purpose and wait for Fred's decision: #1654 (`Never`), #1969 (`JSONEq` numbers),
yaml/v4. They are not in v2.9.2. The candidates (new assertions, doc additions) go to v2.10.

Every claim below was reproduced; the probes live in the session scratchpad and will be gone. Each step therefore says
how to reproduce the bug again, as a failing test, before the fix.

## Context

- Catalog with evidence: `.claude/plans/upstream-prs-catalog-2026-12-21.md`. This plan adds the how; read the catalog
  for the why.
- Fred picked three PRs for a closer look: #2027 (TinyGo), #1999 (example race), #2016 (diff commas). All three are in.
- Upstream merged none of these fixes. Port the idea, not the diff, unless the step says the patch fits as is.
- Line numbers are from master at `f4c1557` (v2.9.1). Re-check them before editing; earlier PRs in this plan shift them.

## Working rules for every PR

1. Branch off `master`, named as given. One PR per section, one commit per issue inside it.
2. **Test first.** Write the test, run it, watch it fail for the reason in the catalog, then fix. For message bugs the
   test asserts on the message text through a recording fake `T` (see `mock_test.go` for the existing helpers).
3. Doc comments in `internal/assertions/` changed? Run `go generate ./...`, commit the generated files in the same commit.
4. Before pushing: `go test work ./...`, `golangci-lint run --new-from-rev master`, and for PR 2 also
   `go test -tags safe ./internal/spew/`.
5. Commit messages: load the `commit-messages` skill. Proposed titles are given per step; the body names the upstream
   number as `Refers to stretchr/testify#NNNN`.
6. Each fix PR adds its own upstream numbers to `TRACKING.md` and recounts (Fred, 2026-12-31). The ledger PR
   (section 8) keeps the rest: already-fixed items, August items, review dates, `ROADMAP.md`.

## Trajectory

1. ✅ PR 1 — async: failure trace, tick ≤ 0, typed-nil condition, example race
2. ✅ PR 2 — spew: TinyGo, safe-mode tests and CI leg, stable map keys, trailing commas
3. ✅ PR 3 — collections and comparisons: dropped messages, false pass, panics, `%q`
4. ✅ PR 4 — equality: `EqualExportedValues` false pass and cycles, pointer and uint messages
5. ✅ PR 5 — http: status ranges, false pass on bad requests, lost queries
6. ✅ PR 6 — panic: `PanicsWithValue` on uncomparable values
7. ✅ PR 7 — numbers and time: `InEpsilonSlice` messages and eager formatting, `WithinDuration` saturation
8. ✅ PR 8 — ledger: `TRACKING.md`, `ROADMAP.md`
9. ✅ PR 9 — rescan: `FileNotExists`, `DirNotExists`, `EqualValues`
10. ✅ Roadmap 2027 (go-openapi/testify#208), then release v2.9.2
11. ✅ Decisions for v2.10: #1654, #1969, yaml/v4; candidates (see `v2.10.md`)

## Actions

### ✅ PR 1 — async (branch `fix/async-failure-report`)

The highest priority item: it touches every `Eventually` failure since v2.2.0.

**1.1 🔥 Report poller failures on the caller's goroutine** — ours, also covers #1652's message

- Today: `conditionPoller.failFunc` (`async.go:609`) is called from `pollAtTickFunc` (`:620`) and `executeCondition`
  (`:680`), both goroutines. It calls `t.Errorf(reason)` then `Fail(t, p.failMessage, …)` there. `Fail` walks the
  goroutine's stack: `Error Trace` shows `runtime/asm_amd64.s`, and the reason prints as a separate line
  `async.go:613: context deadline exceeded`.
- Test first (`async_test.go`): run `Eventually` (false condition, 50 ms / 10 ms) on a recording `T`; assert exactly
  one message, and that its `Error Trace` contains `async_test.go`. Same for `Never` (true condition), `Consistently`
  (false condition), `EventuallyWith` (failing collector). Also the slow-true case from #1652: a condition sleeping
  300 ms then returning true, with `waitFor` 50 ms.
- Fix:
  - `failFunc` only records: store the first reason (`p.reported.CompareAndSwap` stays as the once-guard; add a
    `failReason string` set under it).
  - `determineOutcome` (`:742`), which runs on the caller's goroutine after `wg.Wait()`, calls one new
    `p.report(t, msgAndArgs...)`: `Fail(t, failMessage+": "+reason, msgAndArgs...)`, reason omitted when empty.
    `determineOutcome` needs `msgAndArgs`; pass them in from `pollCondition` (`:563`).
  - Keep `p.onFailure(t)` (the `EventuallyWith` collected errors) where it is; decide whether it prints before or after
    the main message and pin that order in the test.
  - #1652 wording: when the condition was still running at the deadline, the reason should say so, e.g.
    "condition never satisfied: still running at the deadline (context deadline exceeded)". `executeCondition` knows
    whether a call was in flight; record that with the reason.
- **Check the synctest path.** `runPoller` (`:408`) with `wantsBubble` runs the poller inside a `synctest` bubble on
  another goroutine, reporting "on the parent t" (`:289`). After the fix, run the four tests above through the
  `WithSynctest*` wrappers (`async_synctest_test.go`) and check the trace there too. If the bubble still hides the
  caller, capture the caller's `CallerInfo()` in `runPoller` before entering the bubble and hand it to `report`.
- Title: `fix(async): report Eventually and Never failures from the calling test`

**1.2 Reject a non-positive tick** — from #1970 / PRs #1971, #1986

- Today: `time.NewTicker(tick)` (`async.go:587`) panics with "non-positive interval for NewTicker"; the binary aborts.
- Test first: tick `0` and `-1` for `Eventually`, `Never`, `Consistently`, `EventuallyWith`; expect a failure, no panic.
- Fix: in `runPoller` (`:408`), before anything else: `if tick <= 0 { return Fail(t, "tick must be positive", …) }`.
  Consider `waitFor <= 0` in the same check; settle what it means first (fail immediately is the simple answer).
- Title: `fix(async): fail on a non-positive tick instead of panicking`

**1.3 Reject a typed-nil condition up front**

- Today: an untyped `nil` does not compile ("cannot infer C"), good. A typed nil (`(func() bool)(nil)`) is recovered,
  but only after the full `waitFor`, and `Eventually` drops the "nil pointer dereference" cause.
- Test first: typed nil for each condition type in `makeCondition` / `makeCollectibleCondition` (`async.go:432`); expect
  an immediate failure naming the nil condition, in well under `waitFor`.
- Fix: check for nil in both constructors and fail at once.
- Title: `fix(async): fail at once on a nil condition`

**1.4 📚 Race-free `EventuallyWith` example** — PR #1999 (Fred's pick)

- `async.go:260-263`: `externalValue := false` written by a goroutine, read by the condition. Copied by codegen into
  `assert/`, `require/`, `docs/doc-site/api/async.md`.
- Fix: `var externalValue atomic.Bool`, `externalValue.Store(true)`, `assertions.True(c, externalValue.Load(), …)`.
  Then `go generate ./...`. Grep the other usage blocks in `async.go` for shared state once more.
- Title: `doc(async): make the EventuallyWith example race-free`

### ✅ PR 2 — spew (branch `fix/spew-tinygo-and-diffs`)

**2.1 Give the safe-mode tests their own expectation** (ours; prerequisite for 2.2)

- Today: `go test -tags safe ./internal/spew/` fails on `TestDump #207` and `TestSpew ConfigState #55`, the
  `embeddedRedeclaredTime` cases added in `a77bd23f`. Safe mode cannot call `String()` on an unexported embedded
  `time.Time`, so it dumps the fields. Nothing else in the module fails under `-tags safe` (checked 2026-12-21).
- Fix: branch the expected string on `spew.UnsafeDisabled` for these two cases (the existing tests already use that
  constant for similar cases; follow their pattern).
- Title: `test(spew): expect the field dump for unexported time values in safe mode`

**2.2 Select safe mode on TinyGo** — #2026 / PR #2027 (Fred's pick)

- `internal/spew/bypass.go:86-88` panics at init when `reflect.Value` has no `flag` field, as on TinyGo.
- Fix, line for line from PR #2027: `bypass.go` and `internalunsafe_test.go` constraint gains `&& !tinygo`;
  `bypasssafe.go` gains `|| tinygo`.
- Proof: `go test -tags tinygo ./internal/spew/` must pass (it selects the safe file, so 2.1 must be in). A real TinyGo
  run is better; if `tinygo` is installable on the dev box, run `tinygo test ./internal/spew/ ./assert/` once.
- CI: add a second job in `.github/workflows/go-test.yml` calling the same shared `go-test-monorepo.yml` with
  `extra-flags: '-tags safe'`, narrowed with the `test-matrix` input to one OS and the stable Go. This keeps the
  TinyGo path tested without TinyGo.
- Title: `fix(spew): use the safe implementation under TinyGo`; CI job in its own commit,
  `ci: run the test suite with -tags safe`

**2.3 Sort array map keys from unexported fields** — #2004

- Today: the `CanInterface` guard (`internal/spew/common.go:479-491`) skips every element, so `valueSortLess` falls
  back to `a.String() < b.String()`, equal for all keys: random order. A map with array keys in an unexported field
  gave 17 distinct messages over 20 runs.
- Test first: dump that map 20 times, expect one distinct output.
- Fix: compare the array elements with a recursive `valueSortLess` (both directions for equality) instead of
  `Interface()` and `==`. Upstream's patch has the shape; check it against our refactored `common.go`.
- Title: `fix(spew): sort array map keys from unexported fields deterministically`

**2.4 Stable diffs when a map or slice grows** — #2016 (Fred's pick), extended to slices

- Today: the last entry has no comma, so appending one moves it: the diff shows the previous last entry as removed and
  added. Maps (`dump.go:170`) and slices/arrays (`dump.go:264`) both do it. Upstream fixes maps only.
- Test first (`diff_test.go`): `Equal(map{"one":1,"three":3}, map{…,"two":2})` and
  `Equal([]string{"one","two"}, []string{"one","two","three"})`; assert the old last entry appears as a context line.
- Fix:
  - `ConfigState.TrailingComma bool` (`internal/spew/config.go`), doc comment: "adds a comma after the last entry of a
    map, slice or array, so the dump of an unchanged entry does not depend on its position".
  - `dump.go:170` and `:264`: `if d.cs.TrailingComma || i < numEntries-1`. Struct fields (`:454`) unchanged: two values
    of one type end on the same field.
  - Turn it on in `diff` only (`internal/assertions/diff.go:39-40`). `dumper` (`spew.go`) also prints the lists of
    `ElementsMatch` failures (`collection.go:1000-1009`), where the comma buys nothing: add a `diffDumper` with the
    flag, or a parameter.
  - `tools/spew/spew.go:22` aliases `ConfigState`: the field is public. Default `false`, so existing users see no
    change. Mention it in the `tools/spew` doc.
- Expect golden diffs in `diff_test.go` and `options_test.go` to move. Review each moved line: only commas and
  context lines should change.
- Title: `fix(diff): keep unchanged map and slice entries out of the diff`

### ✅ PR 3 — collections and comparisons (branch `fix/collection-messages-and-panics`)

**3.1 Expand `msgAndArgs` in 8 `Fail` calls** — #1977

- `collection.go:590, 602, 667, 672, 698, 722, 748, 772`: `Fail(t, …, msgAndArgs)` without `...`. Affects
  `NotElementsMatch`, `NotElementsMatchT`, `SliceEqualT`, `SliceNotEqualT`, `MapEqualT`, `MapNotEqualT`. Prints
  `Messages: [case %d 42]`, or `Messages: []` with no message.
- Test first: one table over the six assertions with `"case %d", 42`; expect `Messages: case 42` and no `Messages:`
  line without a message.
- Guard: a test that parses `internal/assertions/*.go` with `go/ast` and fails on any call whose last argument is the
  identifier `msgAndArgs` without `Ellipsis`. `go vet` does not catch a `[]any` passed as one `any`.
- Title: `fix(assert): pass the caller's message through in NotElementsMatch and the T variants`

**3.2 `ElementsMatch` no longer treats a zero-filled array as empty** — #1998

- `collection.go:552, 589`: the `isEmpty(listA) && isEmpty(listB)` shortcut; `isEmpty` counts `[2]int{}` as empty.
  `ElementsMatch([2]int{}, []int{})` and `([2]int{}, [3]int{})` pass; `NotElementsMatch([2]int{}, []int{})` fails.
- Fix: shortcut on "nil, or `reflect.ValueOf(x).Len() == 0`". Not upstream's patch (drop the shortcut): our `isList`
  rejects nil, so `ElementsMatch(nil, nil)` would start failing. Keep a row for `(nil, nil)` in the test.
- `ElementsMatchT` takes slices only: not affected.
- Title: `fix(assert): stop ElementsMatch from treating zero-filled arrays as empty`

**3.3 No panic on incompatible types in `Greater`/`Less`** — #1963

- `compare.go:484` (`compareStruct`), `:497` (`compareSlice`) check `obj1Value.CanConvert` only:
  `Greater(time.Time{}, other{})`, `Less([]byte{}, []int{})` panic in `reflect.Value.Convert`.
- Fix: check `obj2Value.CanConvert` too. Upstream's patch fits. Test both argument orders.
- Title: `fix(assert): fail instead of panicking on mismatched types in Greater and Less`

**3.4 No panic on mismatched map key types** — #1976, #1982

- `MapIndex` with a key of another type panics in `InDeltaMapValues` (`number.go:397`), `isSubsetMap` and
  `isNotSubsetMap` (`collection.go:778, 794`). Note our direction: the subset's key indexes the list map.
- Fix: one helper, `mapLookup(m reflect.Value, k reflect.Value) (reflect.Value, bool)`: unwrap an interface key
  (`k.Elem()`), check `AssignableTo(m.Type().Key())`, else report missing. Use it at all three sites.
- Test: string/int, int/int64, any/string keys; `Subset` fails, `NotSubset` passes, `InDeltaMapValues` fails with
  "missing key".
- Titles: `fix(assert): fail instead of panicking on mismatched keys in InDeltaMapValues`,
  `fix(assert): fail instead of panicking on mismatched keys in Subset and NotSubset`

**3.5 Print non-string values with `%#v`** — #2030

- `collection.go:328, 383, 906, 911`, `number.go:404` format with `%q`: an `int` key prints `'*'`.
- Fix: `%#v` (through `truncatingFormat` where the value can be long). Test with an `int` key and a `string` key.
- Title: `fix(assert): print non-string values with %#v in collection messages`

### ✅ PR 4 — equality (branch `fix/equal-exported-values`)

**4.1 Keep nil map values in `EqualExportedValues`** — #1972 (false pass)

- `copyExportedMap` (`equal.go:498`) skips `SetMapIndex` when the copy is nil: `{"a": nil}` equals `{}`, also nested in
  a struct.
- Fix: `result.SetMapIndex(k, reflect.Zero(elemType))` when the copy is nil. Upstream's patch fits.
- Title: `fix(assert): keep nil map values in EqualExportedValues`

**4.2 Cycles in `EqualExportedValues`** — #1968 / #1946

- Today: no crash, but a back-edge returns the original pointer (`equal.go:435`), keeping unexported fields: two
  cycles differing only in an unexported field compare unequal. Slice and map cycles hit the depth cap and return an
  error.
- Fix: memo keyed on (type, pointer, len) returning the copy under construction, for pointers, slices and maps. This
  restructures `copyExportedFieldsRec`; read `recursion_cycles_test.go` first for the semantics it pins.
- The largest change in this plan. If it grows, split it into its own PR.
- Title: `fix(assert): compare cyclic values by exported fields in EqualExportedValues`

**4.3 Show values for pointers to scalars** — #2024, #1995, #1287

- `typeAndKind` (`diff.go`) strips the pointer: `*string` takes the string branch and prints `<*string Value>`, or an
  empty `Diff:` for `*string` vs `*string`. `Equal(&5, &10)` prints two addresses only.
- Fix: take the string branch only when both `reflect.TypeOf` are `string`; let pointer-to-scalar go through
  `dumper`, which prints the target values.
- Title: `fix(assert): show the values behind pointers to scalars in Equal failures`

**4.4 Print `uint` in decimal across types** — #1994

- The cross-type branch of `formatUnequalValues` (`equal.go:353`) uses `%#v`: `uint(0x6a5)`. Apply the existing uint
  switch there. Leave `[]uint{0x6a4}` (Go's `%#v`; the spew diff already prints decimal).
- Title: `fix(assert): print unsigned integers in decimal in mixed-type failures`

### ✅ PR 5 — http (branch `fix/http-assertions`)

**5.1 Accept every 2xx and 3xx** — #1959, test rows from #1997

- `http.go:33, 59`: `HTTPSuccess` rejects 207, 208, 226, 299; `HTTPRedirect` rejects 308. Use 200-299 and 300-399.
- Test: boundary rows 199, 200, 299, 300, 308, 399, 400 in `http_test.go`.
- Title: `fix(assert): accept every 2xx in HTTPSuccess and every 3xx in HTTPRedirect`

**5.2 Fail when the request cannot be built** — #2011 (false pass)

- `HTTPBody` returns `""` on a request error (`http.go:121-131`); `HTTPBodyContains(…, "BAD METHOD", …, "")` and
  `HTTPBodyNotContains` with `http://[::1` pass.
- Fix: private `httpBody(…) (string, error)`; both body assertions `Fail` on err. Public `HTTPBody` keeps its `""`.
- Title: `fix(assert): fail HTTP body assertions when the request cannot be built`

**5.3 Keep the URL's own query** — #2031, #1988

- `httpCode` (`http.go:215`) overwrites `RawQuery`; `HTTPBody` (`:125`) appends `"?"+values` to a URL that may hold `?`
  or `#`: `lang=en?name=World`.
- Fix: one request builder for status and body paths: parse the URL, merge `values` into the existing query, keep the
  fragment. Messages print `req.URL.String()` (`http.go:157, 185, 198`).
- Test: `/search?lang=en` with nil values; `/hello?lang=en` plus `name=World`; same with `#sec`.
- Title: `fix(assert): keep existing query parameters in HTTP assertions`

### ✅ PR 6 — panic (branch `fix/panics-with-value`)

**6.1 `PanicsWithValue` on uncomparable values** — #2010

- `panic.go:61`: `panicValue != expected` panics for slices and maps.
- Fix: keep `==` when it works (identity for pointers and errors); on a runtime panic from the comparison, fall back to
  `ObjectsAreEqual`. Upstream's recover-then-deep-compare ports as is. `reflect.Type.Comparable` is not enough: an
  interface field holding a slice passes it and still panics.
- Test: `[]int`, `map[string]int`, a struct with an `any` field holding a slice; equal and unequal for each.
- Title: `fix(assert): compare uncomparable panic values in PanicsWithValue`

### ✅ PR 7 — numbers and time (branch `fix/number-messages`)

**7.1 `InEpsilonSlice` keeps the caller's message on type and length failures** — #2002

- `number.go:451`: `IsType` and `Len` get no `msgAndArgs...`. (v2.7 fixed the element path only.)
- Title: `fix(assert): pass the caller's message through InEpsilonSlice type and length checks`

**7.2 Format the per-element context only on failure** — #2002

- `withContext` (`format.go:52`) formats the message for every element of a passing `InEpsilonSlice` (a `Stringer` ran
  3 times) and every key of `InDeltaMapValues`.
- Fix: a lazy context value whose `String()` formats on demand. Test with a counting `Stringer` on a passing call:
  zero calls.
- Title: `perf(assert): format InEpsilonSlice and InDeltaMapValues context only on failure`

**7.3 `WithinDuration` with saturated differences** — #1978

- `time.go:27`: `expected.Sub(actual)` saturates; 2400-01-01 vs 2000-01-01 with `delta = MaxInt64` passes.
- Fix: `delta < 0 || actual.Before(expected.Add(-delta)) || actual.After(expected.Add(delta))`; a separate
  "delta must not be negative" message. Upstream's patch fits.
- Title: `fix(assert): handle saturated time differences in WithinDuration`

### ✅ PR 8 — ledger (branch `doc/tracking-december-2026`)

- `docs/doc-site/usage/TRACKING.md`: "checked, not affected" rows for the
  13 already-fixed items; rows for the 13 August items never ledgered (#1563, #1930, #1929, #1928, #1910, #1903,
  #1919, #1893, #1832, #1652, #1654, #1934, #1892); #1945 (`Must`) to "Informational (Not Implemented)".
  Review line: last December 2026, next March 2027. Recount all four summary tables (memory: `tracking-md-counts`).
- `docs/doc-site/project/maintainers/ROADMAP.md`: "Upstream Tracking" block (still "next review: April 2026", "38
  items"); v2.9 entry adds `JSONEqOrdered` / `YAMLEqOrdered`; v2.9.2 if the timeline lists patches.
- Title: `doc: record the December 2026 upstream review in TRACKING.md`

### ✅ Release v2.9.2

- Announce in the release notes: the `Eventually` trace fix first; then false passes, then panics.
- Mention the one visible change in diffs (2.4): trailing commas on maps and slices.
- `enable/*` modules need a tag only if they changed (none planned).

### ✅ Decided by Fred for v2.10 (2027-01-01, see `ROADMAP.md`)

1. **#1654 — should `Never` fail when no check completed?** Reproduced: a true condition sleeping 300 ms passes
   `Never(…, 50ms, 10ms)` (`async.go:631`). Recommendation: fail with "condition never completed before the deadline",
   same for `Consistently`; ship in v2.10 since it turns passing tests red.
2. **#1969 — `JSONEq` on `doctree`?** `JSONEq` passes `9007199254740992` vs `…993` and `1e-400` vs `0`;
   `JSONEqOrdered` gets both right. Recommendation: v2.10, with an unordered mode in `doctree.Diff`. Settle repeated
   keys first (today `encoding/json` keeps the last).
3. **yaml/v4 for `enable/yaml`?** v4.0.0 is out; we require v3 v3.0.6. Options: move `enable/yaml` to v4 after running
   the YAML test table through it, or keep v3 and point users at `enable/go-yaml`. No recommendation yet: run the table
   first.

### 🔍 Rescan of 2026-12-31 (upstream #2034 to #2057)

24 new items since 2026-12-21, nothing merged upstream. 17 touch `assert`; the rest is mock, suite and CI.
Every behaviour case was run on `master` at `d2e0123`. The two bugs go to PR 9 (v2.9.2), the rest waits for v2.10.

Bugs that affect us:

- **#2036** `FileNotExists` / `DirNotExists` pass on any `os.Lstat` error (`file.go`). Reproduced: the file exists in a
  directory with mode 000, and `FileNotExists` passes. Upstream fails on every error but `os.IsNotExist`. That is too
  strict for `ENOTDIR` (`/etc/passwd/x`): the file cannot exist there, so keep passing.
- **#2040** `EqualValues(97, "a")` passes, `EqualValues("a", 97)` fails, `NotEqualValues(97, "a")` fails
  (`ObjectsAreEqualValues`, `object.go`). Go converts an integer to a string as a rune. `[]byte` and `[]rune` against
  `string` must keep passing.

Performance candidates: #2042 (`Greater`, `Positive`… format the message on success), #2044 and #2056
(`ElementsMatch`), #2049 (`Equal` on scalars), #2050 (`CallerInfo`, failures only).

Design: #2034 (`NotNil` fails on non-nillable types; broke 7 of 20 downstream projects), #2053 (diff before the values).

Not affected: #2037/#2038, #2045/#2046/#2047, #2051, #2054, #2055, and the older #1925 (not in the catalog).

### ♥️ Candidates for v2.10

- `PanicsWithErrorIs` (PR #1353): `errors.Is` on the panic value; one function in `panic.go`.
- Field diff for one unmatched struct pair in `ElementsMatch` (PR #1960): `formatListDiff` (`collection.go:994`).
- 📚 `CollectT` with custom helpers (PR #2028); `Equal` vs `Exactly` vs `EqualValues` on types (PR #2033).
- `Stringer` in messages (issue #1215): design round; `spew.go` sets `DisableMethods: true` on purpose.

## Achievements

### PR 1 — async (2026-12-31, seven commits, go-openapi/testify#199)

Differences with the plan:

- The poller returns its outcome and `runPoller` reports on the outer `t`, after the bubble. No `CallerInfo()` capture.
  This also fixes a bug the sweep missed: under `WithSynctest`, a failing `assert.*` stopped the test, because
  `synctest.Test` calls `t.FailNow()` when the inner `t` has failed.
- #1652 wording: "still running at the deadline" was dropped. With a timeout multiple of the tick, a fast check on the
  last tick got that message too. The message now appears only when the last check succeeds after the deadline.
- `Never` / `Consistently` with a cancelled parent: "polling interrupted before the timeout: context canceled". This
  message does not keep the old prefix; add it to the release notes.
- `CallerInfo` skips files in a directory named `assertions`, so the trace tests are in `internal/assertions/tracetests`.
- Added after Fred's review: all async assertions run the condition at least once, as the godoc promised. An expired
  timeout could skip the first check. This closes #1652.
- `waitFor <= 0` now fails at once with "timeout must be positive" (Fred, 2026-12-31). `Never` and `Consistently` used
  to pass there: add it to the release notes. #1654 is only about slow conditions with a valid timeout.

### PR 2 — spew (2026-12-31, seven commits, go-openapi/testify#200)

Differences with the plan:

- New bug, not in the sweep: a map keyed by a struct, an interface or a pointer, in an unexported field, made
  `assert.Equal` panic and abort the binary (`Interface()` in `newValuesSorter`). Fixed in its own commit.
- 2.3 also covers arrays of structs or interfaces (random order even when exported) and unexported `time.Time` keys.
- CI: a small dedicated job. A second call to the shared workflow would upload artifacts under the same names. The job
  is not a required check until Fred adds it to the branch protection.
- 2.4: three expected diffs moved, in `diff_test.go` and `enable/colors`. No test in `swag` or `runtime` matches on it.
- TinyGo itself is not installed here: only the build tag is tested.

`go generate ./...` and `go test work` need a `go.work` at `go 1.26.0`; it is gitignored and was missing.

### PR 3 — collections and comparisons (2026-12-31, seven commits, go-openapi/testify#201, worktree `.worktrees/collections`)

- 3.1 to 3.5 are done. 3.2 follows the length check that Fred approved.
- Extra commit: `IsIncreasing` and its variants printed `cannot compare type "reflect.Value" and "reflect.Value"`.
- 3.4: the keys of a `map[any]V` are compared by their dynamic type, so `Subset(map[string]int{"a": 1}, map[any]int{"a": 1})`
  passes. It panicked before.
- `TRACKING.md`: 47 implemented, 60 total.

### PR 4 — equality (2026-12-31, five commits, go-openapi/testify#202, worktree `.worktrees/equality`)

- 4.1 to 4.4 are done. `TRACKING.md`: 51 implemented, 64 total.
- 4.2 covers pointers only (approved by Fred). Slices and maps that contain themselves keep the "stopped recursing"
  error, because `%#v` overflows the stack on them.
- Follow-up, not scheduled: `Equal` crashes the test binary on two different slices that each contain themselves
  (`fmt` stack overflow in `formatUnequalValues`).
- Follow-up, not scheduled: `EqualExportedValues` returns an error on a linked list of 400 nodes (depth limit).
- Follow-up, not scheduled: `EqualExportedValues` treats a typed nil in an `any` struct field as a plain `nil`.

### PR 5 — http (2026-12-31, four commits, go-openapi/testify#203, worktree `.worktrees/http`)

- 5.1, 5.2 and 5.3 are done. `TRACKING.md`: 54 implemented, 67 total.
- 5.3 appends the values to the raw query of the URL, so its parameters keep their order and encoding.

### PR 6 — panic (2026-12-31, two commits, go-openapi/testify#204, worktree `.worktrees/panics`)

- 6.1 is done, with `reflect.Value.Comparable` instead of upstream's recover. `TRACKING.md`: 55 implemented, 68 total.

### PR 7 — numbers and time (2026-12-31, five commits, go-openapi/testify#205, worktree `.worktrees/numbers`)

- 7.1, 7.2 and 7.3 are done. `TRACKING.md`: 57 implemented, 70 total.
- Extra commit: `InEpsilonSlice` and `InDeltaMapValues` printed the internal options when called through `assert.New`.

### PR 8 — ledger (2026-12-31, one commit, go-openapi/testify#206, worktree `.worktrees/ledger`)

- `TRACKING.md`: new table "Checked, Not Affected" (15 rows); 57 implemented, 15 monitoring, 101 total. The unaffected
  cases were run again on the code of PR 7.
- #1903 no longer exists upstream; #1759 replaces it. `ROADMAP.md` no longer repeats the counts.

### PR 9 — rescan (2027-01-01, three commits, go-openapi/testify#207, worktree `.worktrees/false-passes`)

- `FileNotExists` / `DirNotExists` fail on `os.Lstat` errors, except not-exist and `ENOTDIR`.
- `ObjectsAreEqualValues` returns false when only one value is a number.
- `TRACKING.md`: 14 new rows, 115 in total.

## Appendix: risks

- ❌ **1.1 changes every async failure message.** Users who match on "condition never satisfied" keep matching (the
  text stays a prefix), but the separate "context deadline exceeded" line disappears. Say so in the release notes.
- ❌ **2.4 moves golden diffs** in our tests and in downstream repos that compare our diff output (unlikely, but swag
  and runtime have message-matching tests: grep them before release).
- ❌ **4.2 is a restructure** of `copyExportedFieldsRec`. If it does not land cleanly, ship v2.9.2 without it.
- ❌ **2.2 cannot be proven without TinyGo.** The `-tags safe` CI leg covers the selected code; the constraint itself
  is checked only by reading it.
