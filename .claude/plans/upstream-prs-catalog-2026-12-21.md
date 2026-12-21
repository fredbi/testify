> [!NOTE]
> Last revision: 2026-12-21 — triage complete, every bug claim reproduced. Fixes planned in `december-sweep-fixes.md`.

# Upstream PR catalog — stretchr/testify (delta since 2026-08-23)

## Summary

Quarterly sweep, one month late. 96 items active upstream since 2026-08-23 were not yet in `TRACKING.md` or an
earlier catalog. About 50 are mock, suite, upstream CI and dependabot work. The other 46 touch assert, spew or docs,
and every claim was run against our code in a scratch module before it got a verdict.

This sweep found far more than August's: **24 bugs that affect us**. One is our own and shows up on every `Eventually`
timeout. Five produce false passes, and six crash the test binary or the assertion. In August, failure messages were
the only casualties.

| Verdict | Count |
|---|---|
| 🔥 Our own find | 1 |
| ⚠️ Wrong verdict (false pass / false fail) | 8 |
| ⚠️ Panics | 6 |
| 📝 Wrong or unstable failure messages | 9 |
| 📚 Docs | 3 |
| 🎯 Candidates | 6 |
| ✅ Already fixed / not affected | 13 |
| ⛔ Not applicable | ~50 |

## Context

- Method as in August: open PRs (190, of which 73 updated since 2026-08-23), closed PRs and issues updated since; the 221
  numbers already in `TRACKING.md` and the archived catalogs subtracted. Three agents ran the probes by domain; every
  panic and false pass was re-run by hand. Probes: `scratchpad/probe-{equality,numbers,async,legacy}/`.
- Why so many this time: upstream received a wave of small, precise bug-fix PRs between September and December, each
  with a reproducer. Upstream merged none of them (only #1950 and #1965, CI and docs, were merged in the period).
- Upstream signal: #1937 brings generic methods (go1.27) upstream, the path we took in v2.7. #1954 hit the go1.26 gofmt
  problem that our emit-side codegen rail is about. Upstream now vendors spew in `internal/spew`, as we do.
- yaml/v4 v4.0.0 is out (PR #2005, issue #2006).

## Trajectory

1. ✅ Triage and reproduce (2026-12-21)
2. 📝 Fix, in seven PRs grouped by domain (see Actions), each with tests that fail before the fix
3. 🔍 Three decisions for Fred: #1654 (`Never`), #1969 (`JSONEq` numbers), yaml/v4
4. 📝 Ledger: `TRACKING.md` rows for this sweep and the August leftovers; recount the four summary tables
5. 📝 Release: a v2.9.2 patch carries the fixes; decisions and candidates wait for v2.10

## Actions

Ordered by priority. Each heading is one PR.

### 🔥 1. async: report `Eventually`/`Never`/`Consistently` failures from the caller

Our own find. Every `Eventually` timeout since v2.2.0 (`69fcab14`) prints:

    async.go:613: context deadline exceeded
    async.go:615:
        Error Trace:  /usr/lib/go-1.27/src/runtime/asm_amd64.s:1264
        Error:        condition never satisfied

- `conditionPoller.failFunc` (`async.go:608`) runs on the polling goroutine (`pollAtTickFunc`), so `Fail` walks that
  stack and the test file never appears. It also emits the raw `ctx.Err()` as a separate `t.Errorf`.
- Fix: `failFunc` records the reason; `determineOutcome` reports once, after `wg.Wait()`, on the caller's goroutine:
  "condition never satisfied: context deadline exceeded". Test that `Error Trace` names the test file for all four.
- #1652 (`Eventually` with a slow condition): we do run it once (`async.go:591`), but a condition that returns true
  after the deadline is reported as "never satisfied". Say "still running at the deadline" instead.
- Same PR, **tick ≤ 0 panics** (from #1970/PRs #1971, #1986): `time.NewTicker` at `async.go:587` panics and aborts the
  binary. Fail with "tick must be positive" in `runPoller` (`async.go:408`).
- Same PR, a typed-nil condition fails only after the full timeout, and `Eventually` drops the cause. Reject it up front
  in `makeCondition` / `makeCollectibleCondition`. (An untyped `nil` does not compile: "cannot infer C".)
- Same PR, 📚 **PR #1999 (Fred's pick):** the `EventuallyWith` usage example (`async.go:260-263`) races on
  `externalValue`; codegen copies it into `assert/`, `require/` and `docs/doc-site/api/async.md`. Use
  `var externalValue atomic.Bool` / `Store(true)` / `Load()`. Upstream uses `int32` + `atomic.LoadInt32` to support
  go1.17; we are on go1.26. The hand-written examples are fine: `EXAMPLES.md:597` locks a mutex, `:882` is prose.

### ⚠️ 2. equality: `EqualExportedValues` and failure messages

- **#1972, false pass.** `EqualExportedValues(map{"a": nil}, map{})` passes, also nested in a struct.
  `copyExportedMap` skips `SetMapIndex` when the copied value is nil (`equal.go:498`). Set `reflect.Zero` of the
  element type. Upstream's patch fits.
- **#1968 / #1946, cycles.** No crash here (we keep a visited set), but a back-edge returns the original pointer
  (`equal.go:435`), so two cycles that differ only in an unexported field compare unequal. Slice and map cycles hit the
  depth cap and return an error. Upstream's memo keyed on (type, pointer, len) fits; check `recursion_cycles_test.go`.
- **#2024, #1995, #1287, pointer diagnostics.** `typeAndKind` (`diff.go`) strips the pointer, so `*string` takes the
  string branch and prints `<*string Value>`, or an empty `Diff:` for `*string` vs `*string`. `Equal(&5, &10)` prints
  two addresses and no values. Take the string branch only when both types are `string`; dump pointer-to-scalar.
- **#1994, uint in hex.** The cross-type branch of `formatUnequalValues` (`equal.go:353`) uses `%#v`:
  `uint(0x6a5)`. Apply the existing uint switch there. Leave `[]uint{0x6a4}`: Go's `%#v` prints it, and the spew diff
  already shows decimal.

### ⚠️ 3. collections and comparisons: panics and dropped messages

- **#1977, 8 sites.** `Fail(t, …, msgAndArgs)` without `...` at `collection.go:590, 602, 667, 672, 698, 722, 748, 772`
  (`NotElementsMatch`, `NotElementsMatchT`, `SliceEqualT`, `SliceNotEqualT`, `MapEqualT`, `MapNotEqualT`) prints
  `Messages: [case %d 42]`. Upstream fixes 2. Add a test that scans for the pattern so it cannot come back.
- **#1998, false pass.** `ElementsMatch([2]int{}, []int{})` passes; `isEmpty` counts a zero-filled array as empty.
  Replace the shortcut with "nil or `Len() == 0`". Not upstream's patch: our `isList` rejects nil, so
  `ElementsMatch(nil, nil)` would start failing.
- **#1963, panic.** `Greater(time, struct{})`, `Less([]byte, []int)` panic in `reflect.Value.Convert`. Check
  `obj2Value.CanConvert` too in `compareStruct` / `compareSlice` (`compare.go:484, 497`).
- **#1976, #1982, panic.** `MapIndex` with a key of the wrong type panics in `InDeltaMapValues` (`number.go:397`) and
  `isSubsetMap` / `isNotSubsetMap` (`collection.go:778, 794`). One helper: the key must be assignable to the map's key
  type (unwrap interface keys); otherwise it counts as missing.
- **#2030.** `%q` on non-strings prints `'*'` (`collection.go:328, 383, 906, 911`, `number.go:404`). Use `%#v`.

### ⚠️ 4. numbers and time

- **#2002.** v2.7 fixed the element path of `InEpsilonSlice` only. `IsType` and `Len` at `number.go:451` still get no
  `msgAndArgs...`. And `withContext` formats the message for every element of a passing call (a `Stringer` ran 3
  times); `InDeltaMapValues` does the same. Make the context lazy.
- **#1978, false pass (edge).** `WithinDuration` passes when `time.Sub` saturates: times more than 292 years apart with a
  delta near `MaxInt64`. Upstream's `Before(expected.Add(-delta)) || After(expected.Add(delta))` fits `time.go:27`.

### ⚠️ 5. http: wrong ranges, false passes, lost queries

- **#1959 (+ #1997), false fail.** `HTTPSuccess` rejects 207, 208, 226, 299 and `HTTPRedirect` rejects 308
  (`http.go:33, 59`). Use 200-299 and 300-399; add boundary rows to `http_test.go`.
- **#2011, false pass.** `HTTPBodyContains` with an invalid method and `""` passes; `HTTPBodyNotContains` with a bad URL
  passes. `HTTPBody` returns `""` when the request cannot be built. Add a private `(string, error)` helper and fail on err.
- **#2031 (+ #1988).** `httpCode` overwrites `RawQuery`: `/search?lang=en` reaches the handler with no query.
  `HTTPBody` appends `"?"+values` to a URL that may already hold `?` or `#`: `lang=en?name=World`. Build every request in
  one place that merges the query; print `req.URL.String()` in messages (`http.go:157, 185, 198`).

### ⚠️ 6. panic: `PanicsWithValue` on uncomparable values

- **#2010, panic.** `PanicsWithValue(t, []int{1}, f)` panics: "comparing uncomparable type []int" (`panic.go:61`). Keep
  `==` for identity, fall back to `ObjectsAreEqual` when `==` panics. Upstream's recover-then-deep-compare ports as is.

### ⚠️ 7. spew: TinyGo, safe mode, stable map keys, trailing commas

- **#2026 / PR #2027 (Fred's pick), panic at init.** `internal/spew/bypass.go:86-88` panics under TinyGo (no
  `reflect.Value.flag`). PR #2027 adds `tinygo` to the constraints of `bypass.go` (`!tinygo`), `bypasssafe.go`
  (`|| tinygo`) and `internalunsafe_test.go`: the same three files exist here with the same constraint lines, so it
  ports line for line. `go test -tags=tinygo ./internal/spew/` passes today, which only proves the tag is inert; the
  real proof is a TinyGo run, which nobody here has. The `-tags=safe` CI leg below is the next best thing.
- **Ours:** `go test -tags=safe ./internal/spew/` fails on `TestDump #207` and `TestSpew ConfigState #55`
  (`embeddedRedeclaredTime`, `a77bd23f`): safe mode cannot call `String()` on an unexported embedded `time.Time`. Give
  those cases a safe-mode expectation and add a `-tags=safe` CI leg.
- **#2004, unstable output.** Upstream panics; we skip every element in the `CanInterface` guard
  (`internal/spew/common.go:479-491`), so array keys of a map in an unexported field are unsorted: 17 distinct messages
  over 20 runs. Diffs then show reordering as change. Compare elements with recursive `valueSortLess`.
- **#2016 (Fred's pick), false edits in diffs.** Adding a last map key moves the comma, so the diff shows the previous
  last entry as removed and added. **Slices have the same defect**, and upstream's PR leaves them alone:
  `Equal([]string{"one","two"}, []string{"one","two","three"})` shows `- "two"` / `+ "two",`. Appending to a slice is
  the commoner case.
  - Upstream: a `TrailingMapComma bool` on `ConfigState`, used in the map loop (`dump.go:170` here), set on a copy of
    the config inside `diff` only.
  - Ours: one `TrailingComma bool` covering maps (`dump.go:170`) and slices/arrays (`dump.go:264`). Struct fields
    (`dump.go:454`) need nothing: two values of one type have the same last field.
  - Set it in `diff` only (`diff.go:39-40`). `dumper` also prints the full lists in `ElementsMatch` failures
    (`collection.go:1000-1009`), where a dangling comma would look odd and buys nothing. Give `dumper` a variant, or
    let `diff` build its own config.
  - `tools/spew` aliases `ConfigState` (`tools/spew/spew.go:22`), so the field is public API. Default `false`, so
    nothing changes for existing users; document it there.
  - Golden diffs in our tests that end a map or slice will move. Expected and wanted.

### 🔍 Decisions for Fred

- **#1654, `Never` passes having never completed a check.** Reproduced: a statically true condition sleeping 300 ms passes
  `Never(…, 50ms, 10ms)`. Our poller treats the deadline as success (`async.go:631`) whether or not a check returned.
  Failing it ("condition never completed") is right, but turns passing tests red. Same question for `Consistently`.
- **#1969, `JSONEq` rounds numbers.** `JSONEq` passes for `9007199254740992` vs `…993` and for `1e-400` vs `0`
  (`json.go:37,46`, decode into `any`). `JSONEqOrdered` gets both right via `doctree`. This is the parked "`JSONEq` on
  nodes" item from the roadmap, now with a reproduced bug behind it. Repeated keys are the other behaviour change to
  settle.
- **yaml/v4** (PR #2005, issue #2006). v4.0.0 is out; `enable/yaml` requires yaml/v3 v3.0.6. Options: move
  `enable/yaml` to v4 (a dependency change for its users), or leave v3 and point people at `enable/go-yaml`.

### 🎯 Candidates

| Item | Idea | Note |
|---|---|---|
| PR #1353 | `PanicsWithErrorIs`: `errors.Is` on the panic value | One function in `panic.go`, fits the error domain. Today `PanicsWithError` compares the message only |
| PR #1960 | Field diff when `ElementsMatch` has one unmatched struct pair | Small change to `formatListDiff` (`collection.go:994`) |
| issue #1215 | Use `String()` for `Stringer` values in messages | `spew.go:16` sets `DisableMethods: true`. Changes all output; needs a design round |
| PR #2028 | 📚 Document passing `CollectT` to custom helpers | Cheap; relates to the parked #1862 |
| PR #2033 | 📚 `Equal` vs `Exactly` vs `EqualValues` on types | Our `Equal` doc says nothing about types |
| PR #1989 | `Equal` on two `atomic.Pointer` with equal targets | Reproduced. One stdlib type special-cased: skip |

Weak or declined: #1414 / PR #2009 (`CollectT.Logf`, for `mock.TestingT`: we have no mock), #1067 (`CloseNoError`,
declined upstream; `t.Cleanup` covers it).

### ✅ Already fixed or not affected

| Item | Evidence |
|---|---|
| PR #1961, #2000 | `InDeltaSlice` length mismatch fails both ways, arguments in order (v2.7) |
| PR #1967 | `InDelta`/`InDeltaT` reject a NaN delta |
| PR #1962 | `Positive(nil)`: `"<nil>" is not positive`, no panic |
| PR #1987 | ordering assertions on nil: "not an ordered collection" |
| PR #2032 | nil interfaces in `EqualExportedValues`: all 5 upstream cases correct |
| PR #1975 | `EqualValues(int64(-1), uint64(MaxUint64))` false (v2.7) |
| PR #2013 | no duplicated words in our spew comments |
| #1970, PRs #1971, #1986, #1980 | untyped nil condition does not compile; typed nil is recovered (tick ≤ 0 is a separate bug, above) |
| PR #1974 | `Regexp` with a typed nil: "regexp must not be nil" |
| #810 | `HTTPSuccess` sends `http.NoBody` |
| PR #2021, #1973 | `Empty` through a pointer to an interface (v2.9) |
| PR #2008 | codegen example formatting: our `f` variants carry no usage examples |
| #1892 | no `stretchrcom` path; `go.mod` retracts v2.0.0 |

PR #1954 (gofmt on go1.26 rejects generic methods) needs no change here; it confirms the emit-side codegen rail item in
`internal-roadmap.md`.

### ⛔ Not applicable

Mock: #1211, #427, #587, #1943, #1947, #1957, #2018, #1944, #1958, #1966, #1983, #1984, #1985, #2012, #2015, #2019,
#2022, #2023, #2025, #2029, #1948, #1979, #1991. Suite: #934, #1992. Upstream CI and deps: #1950, #1951, #1952, #1953,
#1965, #1949, #1990, #1993, #2003, #2007, #2014, #2020. Meta: #1981 (AGENTS.md), #1996 (Sourcey docs), #946 (colors,
closed; we ship `enable/colors`).

### 📝 Ledger

`TRACKING.md` gains rows for this sweep and for the 13 August items that never got one (#1563, #1930, #1929, #1928,
#1910, #1903, #1919, #1893, #1832, #1652, #1654, #1934, #1892). Move #1945 (`Must`) to "Informational (Not
Implemented)". Update the review line (last: December 2026, next: March 2027) and the "Upstream Tracking" block in
`ROADMAP.md`. Recount all four summary tables.

## Achievements

### Sweep ⭐⭐⭐

- 96 items triaged; 46 claims run against our code. All panics and false passes re-run by hand.
- The reproduce-first rule changed verdicts both ways again: 13 upstream bugs do not affect us (5 fixed by v2.7/v2.9),
  and several reach further here than upstream says (#1977: 8 sites, not 2).
- One bug of our own, `Eventually`'s failure trace, worse than anything upstream reported this quarter.
