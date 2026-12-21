> [!NOTE]
> Last revision: 2026-12-15 — released in testify v2.9.0 (#192). swag, loads, runtime and spec migrated to `enable/go-yaml`.

# Semantic and ordered YAML assertions, based on go-yaml

## Summary

1. Let users of testify/v2 choose `go-openapi/go-yaml` instead of `go.yaml.in/yaml/v3`.
2. Compare YAML documents by value on the go-yaml tree, without decoding to Go values. Key order is ignored.
3. Compare JSON and YAML documents with their key order, to replace the helpers in `swag/jsonutils/fixtures_test/harness.go`.

One comparer serves 2 and 3. A switch turns the order check on.

Nothing is merged until the whole is built and tested locally against the other go-openapi repos.

## Context

**Objective 1 is built** on `feat/enable-go-yaml`. Its tests pass with go-yaml v0.0.5; the module still requires v0.0.4.
Non-test code still imports `yaml/v3` in `swag/yamlutils/internal/legacy` and `runtime/yamlpc/yaml.go`.

**`YAMLEq` loses information when it decodes** (run with `enable/go-yaml` and go-yaml v0.0.5):

| Case | Today | Wanted |
|---|---|---|
| 1.1 `y` and 1.2 `true`; 1.1 `010` and `8`; alias and its expansion | equal | equal |
| `? [a, b]` or `? {a: 1}` as a key | error | compared |
| `.nan` and `.NaN` | differ | equal |
| two floats that differ in the 19th digit | equal | differ |
| `!foo x` and `!bar x` | equal | differ |
| `1` and `1.0`; key `1` and key `"1"` | differ | differ |

**The swag helpers have bugs.** `YAMLEqualOrdered` never checks the order: it compares `expected` with itself. `JSONEqualOrdered`
accepts an empty or truncated `actual`, and reads numbers as `float64`. swag itself is fine: with the prototype in place of the
helper, the `yamlutils` tests pass, except `TestYAMLEqOrdered`, which should fail.

The [prototype](./ordered-assertions-prototype/ord.go.txt) compares events. The design below uses a tree instead.

## Design

| Part | Location | Role |
|---|---|---|
| Node and comparer | `internal/doctree` (core) | Compares two trees, ordered or not, and writes the failure message |
| JSON source | core | Builds nodes from `encoding/json` tokens, with `UseNumber` |
| Hook | `internal/assertions/enable/yaml`, exposed by `enable/stubs/yaml` | New function: takes a document and settings, returns nodes |
| YAML source | `enable/go-yaml` only | Parses, calls `ast.FoldMerges` and `ast.ExpandAliases`, resolves scalars |

- A node has a kind, a tag, a canonical value, a line and children.
- The comparer matches keys by a canonical name. For a sequence or mapping key, it builds the name recursively and sorts the entries
  of a mapping. `ast.KeyIdentity` does not sort them, and it rounds floats to `float64`, so we cannot use it as is.
- `YAMLEq*` and `YAMLMarshalAsT` use the comparer when a module registers the hook, and decode otherwise. `enable/yaml` is unchanged.
- The ordered assertions need the hook. Under `enable/yaml` they panic and ask for `enable/go-yaml`.

## Decisions

### Options

1. ✅ **Options** (Fred, 2026-12-14). Add them to `assert.New` and `require.New`, next to `WithHunkSize`. Keep the flags and variables.

   | Option | Flag, for the default |
   |---|---|
   | `WithYAML11(bool)` | `-testify.yaml.v11` (exists) |
   | `WithYAMLDuplicateKeys(bool)` | `-testify.yaml.allowduplicates` (exists) |
   | `WithYAMLMergeKeys(bool)`: bare `<<` merges, scalars keep the 1.2 rules | `-testify.yaml.mergekeys` (new) |

   - Precedence: `%YAML` directive (version only), then option, flag, variable, default.
   - Each option has three states: unset, true, false. Unset falls back to the flag.
   - Core declares them with plain Go types, so it does not import go-yaml. The hook receives them in a struct.
   - An option applies to both documents. To compare 1.1 with 1.2, use the `%YAML` directive.
   - Package-level functions take no options; they read the flags and variables.
   - An option set under `enable/yaml` must fail the assertion with a clear message, since `yaml/v3` cannot honour it.
   - `YAMLUnmarshalAsT` must honour them too, so the unmarshal hook also needs the settings.

### Settled

2. ✅ `YAMLEq` becomes semantic under `enable/go-yaml` (Fred, 2026-12-14)
3. ✅ Custom tags count: `!foo x` differs from `!bar x` (Fred, 2026-12-14)
4. ✅ No merge before everything is built and tested against other repos (Fred, 2026-12-14)

### Accepted with the proposal (2026-12-14)

5. ✅ go-yaml only. No ordered or semantic comparison with `yaml/v3`.
6. ✅ Support sequence and mapping keys. The comparer needs a canonical name for every key anyway.
7. ✅ Ignore flow or block style, quotes and comments.
8. ✅ JSON numbers: `1.0`, `1` and `1e0` are equal, compared on decimal text. YAML: an int and a float differ.
9. ✅ Ordered assertions compare every document of a stream. `YAMLEq` keeps comparing the first one only, as documented.
10. ✅ API: `JSONEqOrdered`, `JSONEqOrderedBytes`, `JSONEqOrderedT`, and the same for YAML. This replaces the earlier "`T` form only":
    `T` forms become methods only with go1.27, so on go1.26 they cannot receive options. Fred wants the `T` forms kept
    in any case. testify will require go1.27 once go1.28 is out.

## Trajectory

1. ✅ Core
   1. ✅ Node and comparer, ordered or not, in `internal/doctree`
   2. ✅ JSON source, which rejects empty, truncated and trailing input
   3. ✅ `JSONEqOrdered*`, with generated variants and docs
2. ✅ YAML
   1. ✅ Bump `enable/go-yaml` to go-yaml v0.0.5
   2. ✅ Hook and settings in the stubs
   3. ✅ go-yaml source
   4. ✅ Semantic `YAMLEq*`, then `YAMLEqOrdered*`
   5. ✅ Options on `New`, and the `mergekeys` flag
3. ✅ Tests [🏁]
   1. ✅ One table of cases, including the table in Context
   2. ✅ Fuzz: a document equals itself; swapping two keys fails the ordered comparison only
4. ✅ Local trials, in worktrees, nothing pushed
   > A `go.work` points each repo at the local testify. Only the test imports change.
   1. ✅ swag: `fixtures_test`, `yamlutils`, `loading`. Replace both helpers, fix `yamlutils/ordered_map_test.go:110`
   2. ✅ spec, loads, runtime, which import `enable/yaml` today
   3. ✅ List each test that changes verdict, and why
5. ✅ Review with Fred, then pull requests: testify #192, released as v2.9.0
6. ✅ Consumers migrated to testify v2.9.0 and `enable/go-yaml`
   1. ✅ swag #267: helpers removed, `fixtures_test` only loads fixtures; two self-comparing tests fixed
   2. ✅ loads: `fmts` tests go through `YAMLDoc` instead of the deprecated `YAMLToJSON`, with `JSONEqOrdered`
   3. ✅ runtime: `yamlpc` keeps `YAMLEqT`; the producer promises no key order
   4. ✅ spec: import switch only
7. 🔍 Later: an assertion on comments or layout, if a real use case appears [🧪]

## Actions

1. ♥️ `JSONEq` on nodes, bypassing the Go codec (parked: heavily used, needs care)
2. ♥️ Reduce the memory of YAML assertions (parked, see the appendix) [⚡]
3. ♥️ go-yaml: rendering nested block mappings with an anchor or a tag and comments is cubic in depth (parked)

`fix/colors-test-cache`: merged, unreleased

## Achievements

- ✅ Prototype, run on swag's `yamlutils` tests (2026-12-11) ⭐⭐
- ✅ `enable/go-yaml` module, with two flags (2026-12-11) ⭐⭐

- ✅ Core comparer and `JSONEqOrdered*` (2026-12-14) ⭐⭐
- ✅ Semantic `YAMLEq*`, `YAMLEqOrdered*`, options, `mergekeys` flag (2026-12-14) ⭐⭐
- ✅ Local trials on copies of swag, spec, loads and runtime (2026-12-14): no test changes verdict after the import switch.
  With both swag helpers replaced, only `TestYAMLEqOrdered` fails, as it should.
- ✅ go-yaml v0.0.6 bump, YAML compared with `parser.Walk` one document at a time (2026-12-14) ⭐⭐ [⚡]
- ✅ testify v2.9.0 released, with `enable/go-yaml/v2.9.0` as that module's first tag (2026-12-15)
- ✅ Consumers migrated: swag, loads, runtime, spec (2026-12-15) ⭐⭐
  Ordered assertions where the code promises an order (`BytesToJSON`), plain `YAMLEq` where it does not (`YAMLProducer`).

## Appendix: known difficulties

❌ **Merge keys have no order of their own.** `FoldMerges` keeps a mapping's own keys first, then adds the merged ones. The ordered
comparison follows that rule, and the docs must mention it.

❌ **Large exponents.** Do not compare numbers with `big.Rat`: `1e1000000000` would exhaust memory. Normalize the digits and the
exponent as text.

❌ **Directives.** In `ast.File`, a `%YAML` directive is a document of its own. Skip it when listing the documents.

❌ **Duplicate keys.** The parser only records them. The YAML source must reject them, or keep the last value with the option.

❌ **Version skew.** A new core with an older YAML module has no hook registered. The panic message must mention an upgrade.

❌ **go-yaml testing itself.** With `enable/go-yaml`, a parser bug affects both sides of a comparison and the test may pass. go-yaml's
own tests should use `enable/yaml`.

## Appendix: memory of the assertions

Two equal OpenAPI-like documents of 5.6 MB, formatted differently. Best of 5 runs. Measured on 2026-12-14, after the move to
`parser.Walk`. The old tree version took 347 MB.

| Comparison | Peak | Time |
|---|---|---|
| `YAMLEq` with `enable/yaml` (yaml/v3) | 184 MB | 2.9 s |
| `YAMLEq` with `enable/go-yaml` | 192 MB | 1.2 s |
| `YAMLEqOrdered`, stream of 20 documents, same total size | 26 MB | 1.1 s |
| `JSONEq` | 119 MB | 0.4 s |
| `JSONEqOrdered` | 182 MB | 0.3 s |

1. ✅ YAML: build the nodes with `parser.Walk`, one document at a time.
2. 🔍 YAML and JSON: compare both documents event by event, and build nodes at the first difference only. The lab measured 22 MB
   for one YAML document (`walkEvents`, uncommitted in the `lab/yaml-walk` worktree). It needs nodes for `YAMLEq`, anchors and
   duplicate keys.
3. 🔍 Make `doctree.Node` smaller: `Items` and `Entries` are never both set. It is public through the yaml stubs.

## Appendix: after go-yaml v0.0.6 (done)

* ✅ Bump `enable/go-yaml/go.mod`, and remove `replace` from `go.work`. It points to the go-yaml worktree `fix/fold-merges-keys`.
* ✅ Add a test with nested keys (`{? {? a : 1} : 1}`, 2,000 levels, under 200 MB). It never ends with v0.0.5.

## Appendix: parked

* ✅ Fred reviewed `internal/doctree` (2026-12-14): fine as is.
* 🔍 `JSONEq`: compare nodes instead of decoding into Go values, like `YAMLEq` does. Fred agrees with the idea, but `JSONEq` is
  used in many places, so it needs more care. Known changes of behavior to settle first: numbers past float64 precision would
  differ, and so would a repeated key, since `encoding/json` keeps the last value only.
