# Proofs: Verus and Kani practice

Both the PCRE2 port and challoc verify in place: functions inside
`verus! { ... }` are checked for overflow, out-of-bounds indexing,
reachable panics, termination and their `requires`/`ensures`. Ghost
code erases from ordinary builds, so the shipped library is unchanged.

## Choosing the spec

- Always specify against an independent definition when one exists,
  never against a restatement of the code. The PCRE2 port's
  `utf::decode` is
  specified with vstd's `valid_first_scalar` and `decode_first_scalar`,
  so the proof checks the decoder against a separate definition of
  UTF-8.
- Treat generated tables as the specification of their lookups, and say
  so in the trusted base (the PCRE2 port: the UCD tables; their match with
  upstream is checked by `ucdgen --check`, not proved).
- When a premise comes from a hand-written table and a test pins it
  rather than a proof (the Expat port's U1 needs the byte-type table to
  give a lead byte its sequence length), list it in the theorem file's
  Premises table with the test that pins it.
- Prefer theorems that remove a whole vulnerability class over theorems
  that rule out one defect. Pick them from upstream's CVE survey
  (`docs/research/cves.md`); `verus/VULN-CLASSES.md` (the kit's
  template is `kit/templates/verus/VULN-CLASSES.md`) maps each CVE to
  the theorem that rules its class out for every input of the exported
  functions, or to the `vuln class: <class> (<ids>)` issue that will
  (references/lifecycle.md, the survey step).
- Write the spec of the slow path first (an interpreter's state model,
  `vm_run_c`), so every fast path has something to be proved equal to.
- For whole-compile equality, prove an observational statement over a
  key rather than full functional correctness. The PCRE2 port's CD1
  proves the cache compares the whole key and checks mechanically that
  compile reads nothing but its key.

## Writing verifiable Rust

Choose constructs Verus can check. The PCRE2 port's `AGENTS.md` keeps a
table,
re-checked on each Verus upgrade:

| instead of | write |
|---|---|
| iterator adapters | index `while` loops with `invariant` and `decreases` |
| `dyn Fn` | a generic `F: FnMut` with `call_requires`, or one in-`verus!` trait |
| `thread_local!`, `Cell`, `OnceLock`, `Mutex` | an explicit field, eager construction, or one shared trusted shim |
| `HashMap` with a struct key | integer keys or a verified search over a sorted `Vec` |
| `Display` with `write!` | render into a `String` with verified helpers |

A rewrite made only to get through Verus must behave the same, and the
crate's tests must pass unchanged. Prefer a ghost or spec route that
adds no runtime cost, even when the proof is harder (SKILL.md, "Prove
the producer, not its output"). When none exists and the rewrite adds an
allocation, a copy or a pass on a shipped path (the `String` rendering
above, eager construction), the pull request carries a same-run box row
against the code it replaces and names the cost, as `references/perf.md`
re-measures after proving.

### When vstd cannot be a dependency of every build

A `verus!` block needs vstd's `verus!` macro in every build, so vstd
must be an ordinary dependency. A port whose MSRV is below vstd's
(the Expat port: Rust 1.82, while vstd's proc-macro dependencies need 1.85)
keeps vstd optional behind a feature and uses Verus's attribute form
instead: plain Rust functions carry their contracts in
`#[cfg_attr(feature = "verus", verus_spec(...))]` (with `verus_verify`),
proof steps go in `proof!` statements under `#[cfg(feature = "verus")]`,
and spec functions and lemmas live in a `#[cfg(feature = "verus")]
verus! { }` block. The cost is ghost code split across that block and
the function bodies. The kit counter classes an attribute-form function
as verified, and code under the feature as built only for Verus, when
`verus/count.toml` names the feature (`[crates] verus_features =
["verus"]`).

The counter credits a proof only where the proof run is sure to compile
it: a function under any other `cfg` (a platform, `not(miri)`, a default
feature) counts as trusted until `verus/count.toml` says the proof run
settles that atom (`verus_sets = ['feature = "jit"']`,
`verus_never_sets = ["miri"]`; kit/count/README.md, "Verus's build").
Declare only what `make verus` really sets: a declaration is a
narrowing the configuration check holds to a `[[narrowed]]` reason.

## Refinement layering

Each layer extends the spec first, then the code over it, in its own PR:

1. A layer's theorem file states what is proved, where (file and
   function), and the premises it needs from callers.
2. Its `### Seams` table lists only the seams that layer introduces;
   later layers cite seam ids, never copy rows.
3. A fast-path layer is proved only for the operations the spec covers;
   anything else declines to the slow path, and the decline is tested.

The PCRE2 port's JIT1 is the model: JS1 (memory safety) and JS2
(bounded steps) from a certificate; JS3 (the code answers as its
program); JS4 (the program answers as the table); JS5 (W^X and the
call); JS6 (a call answered natively answers as with no native code,
over the never-JIT-compiled baseline); JS7 (what a pattern can put in
the code); JS8 (no silent fallback, tested). A profile maps code only
once every one of its theorems holds.

DE1 (direct emit equals the full compile) grew a construct at a time,
23 items, each with its proof, and the emit declines at the first unit
it does not cover. Grow a fast path's subset the same way.

## Transport over a neutral layer (multi-arch)

Never port proofs per architecture. The PCRE2 port's design:

- A neutral operation enum with a meaning of its own (`op::nstep`) that
  names no architecture's model.
- Per architecture, a lowering into machine instructions and a proved
  refinement per operation (`lemma_a64_step`, `lemma_x64_step`).
- The JIT theorems are stated over the operations and transported to
  each architecture through the run equalities.
- Each refactor PR keeps the existing architecture's bytes identical (a
  golden byte test) or proves the change.
- The instruction model stays one trusted row per machine instruction;
  for x86-64 that includes the claim that the processor decodes the
  bytes as the model says.

The result: x86-64 reached functional parity in about ten layered PRs
with no new trusted seam beyond the instruction model and the mapping.

## Trusted-seam discipline

A seam is anything a verified function relies on without proof:
`assume_specification` contracts for `core`, `external_body` functions,
`external_fn_specification`, `external_type_specification` and
`external_trait_specification` items, `#[verifier::external]` code,
`axiom fn` declarations, `assume` and `admit` in proof code,
`Tracked::assume_new` ghost-token mints for the C caller's premises, and
`#[verifier::assume_unsupported_attributes]`, which trusts the symbol
or section a `no_mangle`, `export_name` or `link_section` item gets
(its body stays verified; the ABI tests are the grounds), and
`#[verifier::exec_allows_no_decreases_clause]`, which lets the exec
functions it covers go without a termination proof (the counter
classes them trusted; give each loop and recursive call its
`decreases` instead). SKILL.md's audit grep matches every one of these
spellings.

- One `external_body` or `assume_specification` around the single
  unverifiable call, with a contract stating only what callers rely on.
- One row per seam, with an id that is never reused, in the owning
  theorem's table (the PCRE2 port) or a generated per-file ledger
  (challoc's `verus/seams.sh --write`, checked by `--check` in CI).
- Statuses: trusted, discharged (another tool covers the whole
  contract), discharged on premises (named C or platform premises stay),
  partly checked.
- With hand-written tables (the PCRE2 port), a Kani discharge needs
  four things in the same change: the harness, a
  `verus/seams/kani-<id>.md` record (contract quoted, harnesses, inputs
  and bounds, toolchain, mutation check), the row's status, and the
  inert
  `#[cfg_attr(any(), discharged_by = "kani")]` marker. The counter fails
  a marker with no record.
- A shipped function outside `verus!` (plain Rust, such as FFI glue)
  has no seam, row or Verus contract. Its Kani discharge needs three
  things in the same change: the harness, its source file's record,
  `verus/seams/kani-<crate>-<path under src/, / as ->.md`, one per
  file for every marked function in it (the signature and marker
  quoted, the properties the harnesses assert, and the rest as above;
  each function named by its path in backquotes, as `A::new`,
  `<A as From<u8>>::from`, `a::init` or `init`, and each harness by its
  file and name in backquotes), and the marker. The counter fails the
  run unless the record names the file and name of a `#[kani::proof]`
  harness of the crate, outside `cfg(test)`, whose body calls the
  function (and, for a method, mentions its owner), and when two marked
  functions in one file share a path (`cfg` twins). With `[ledger]` the
  marker is refused.
- `make kani` (the kit's `kani.sh`) fails a run with no harness to
  check, since cargo kani passes a crate with none. Until its first
  harness, a port with the kani checks sets `KANI_NONE = yes` in its
  Makefile: `make kani` then passes only while there are none, so the
  pull request that adds the first harness deletes the line, or its
  kani check fails.
- With a generated ledger (challoc), the discharge is the status column
  of the seam's overrides line, naming the harness and copying the
  item's contract and body hashes from its ledger entry; the ledger
  check fails once the item changes, until the status is revisited. The
  counter refuses the marker in this mode, so a function cannot be
  discharged twice.
- Cross-project discharge by reading is allowed but stays trusted:
  the PCRE2 port's `c_malloc`/`c_free` seam is discharged by reading
  challoc's theorems at a pinned commit, and the record says nothing
  re-checks it.
- challoc adds tools per seam kind: Isla traces inline assembly on
  Sail's Arm and x86 models; `make emptyasm` checks empty `asm!`
  templates emit nothing; loom and GenMC check copies of atomics
  protocols (partly checked only, since they run copies); pin tests fail
  when a copied source line changes.
- Guard tests: a trusted item that is sound only at certain call sites
  gets a unit test that scans `src/` and fails on a new call site
  (challoc's `assert_only_at`).

Never add any of the seam spellings above to make a proof pass. Lint
for them (the PCRE2 port's `ci/lint-unsafe.sh`,
challoc's `no_assume_or_admit_in_verified_code`). The counter classes a
function as trusted rather than refusing it, so keep the lint beside the
counter; the zlib port's `verus/count.sh` also refuses an `external`
attribute on an `impl` or a `mod`.

## The FLOOR ratchet

A source-reading counter (the kit's `kit/count`, configured by the
port's `verus/count.toml`; built on `verus_syn`) classes every
executable function and line as verified, trusted, discharged or
outside `verus!`, leaving out test-only and verifier-only code. It
fails when:

- a shipped share drops below `verus/FLOOR`;
- FLOOR is set below the base revision's copy without a new
  `lowered FIGURE P REASON` line for that figure and value;
- a discharged marker has no record;
- a recursion cycle or a nondeterministic compile read is not in its
  theorem's table (the PCRE2 port's RN1 and CD1 checks).

Rules:

- A proof PR keeps its figures in its theorem file and its body, and
  edits no shared coverage line (a README figure or row, the design or
  handoff docs' coverage rows): the FLOOR PR updates them from main, so
  parallel proof PRs do not conflict there (the template AGENTS.md,
  "Shared coverage lines"). The exceptions are FLOOR's header's: the
  first proof PR raises FLOOR and the badge from 0.0, and a PR with a
  `lowered` line replaces the badge to match.
- The check passes a share above its figure and names the figure to
  record: the share, or, for a port whose count.toml `[floor]` sets
  `room_functions`/`room_lines` (its own FLOOR paragraph below the
  header says so), the share with that room for unverified code, and
  none while the share is within it. Every port records it the same way, as the kit's FLOOR header
  states: FLOOR, and the README badge that shows it, rise in a PR of
  their own, to the figures the check names on main, never in the PR
  that earns them, so parallel PRs never conflict there (the PCRE2
  port's same-PR raises once cost one PR four updates from main;
  `references/pitfalls.md`). One exception is the port's first
  proof PR, which may raise FLOOR from 0.0 in the same PR, whether it
  brings the counter or the counter landed earlier at FLOOR 0.0
  (`references/lifecycle.md`, phase 4). A FLOOR PR may record a figure
  below the one the check names, never below the base's, when an open
  PR lands that share lower without a `lowered` line (code that
  verifies in fewer lines); its description names that PR, and the next
  FLOOR PR records the figure the check names then (as the bzip2 port
  did).
- FLOOR compares with one base, the one Checks sets
  (`CHAINGUARD_BASE_REVISION`): the PR's base on a PR, and on main the
  start of the push the run covers. Not `HEAD^`: Checks settles a burst
  of merges into one run, and `HEAD^` would compare only the last. A run
  with no base fails; it never SKIPs.
- The README's Verus badge carries FLOOR's `functions` and `lines`
  figures in its text, since shields.io cannot read a private
  repository. With `[badge]` in `verus/count.toml` the counter fails
  `--floor` unless the README holds exactly the badge line FLOOR gives,
  so the PR that raises FLOOR replaces the badge with what
  `verus-count --badge .` prints, in that same PR. Never keep the badge
  by hand or fix it in a follow-up: the check refuses the drift.
- Every verus run compares FLOOR with that base, on presubmit and on
  main. Where FLOOR exists, a run with no base
  fails; a wrapper that prints SKIP and passes lets main lower FLOOR
  unseen. A local run says so: `make verus VERUS_BASE=none`.
- A port with no proofs yet runs the gate from its first commit: at
  FLOOR 0.0 with the 0.0 badge, `make verus` passes against any base,
  one from before `verus/` included, so the verus checks are in place
  before the first theorem (`references/lifecycle.md`, phase 0).
- A drop is closed by verifying more code, in the PR or in a small PR
  that lands first. A `lowered` line is the last resort, and its reason
  names exactly which functions or lines became trusted or outside, with
  counts (the PCRE2 port's FLOOR has examples). Deleting verified code,
  whole functions or lines of one, lowers a share with nothing becoming
  trusted or outside; that reason names the functions removed or
  shortened, says nothing became trusted or outside, and gives the same
  counts (the FLOOR template's header).
- Code built only for the verifier still counts if it is trusted: a
  shipped proof can rest on it.

## rlimit headroom

Z3's resource count is deterministic, so a proof near its limit passes
every run of its own PR and fails on main once a neighbour in the same
module adds a little. Each PR passes on its own base; the merge fails.

- Gate in CI: every function's share of its rlimit stays under
  `max-share` (the PCRE2 port: 65%), read from Verus's `--output-json`
  statistics. The allowlist only shrinks; a raised
  `#[verifier::rlimit(N)]` needs an `rlimit-raised NAME N REASON` line.
- Work to 55%: when a function crosses 55% in development, restore
  headroom before pushing.
- Restore in this order: `#[verifier::spinoff_prover]`; split the proof
  into lemmas, each on its own prover; a smaller context (fewer facts in
  scope, a lemma in place of an inline proof). Raise the rlimit last, if
  at all. Never weaken a contract or add an `assume`.
- Prefer `requires`/`ensures` pairs over implications in builder
  contracts; the PCRE2 port measured implications at 2 to 4 times the
  cost.
- Keep a large derived view out of commonly named types: the PCRE2
  port's CD1 found a `View` on `CompileOptions` tripled a neighbour's
  rlimit use.

## Mutants: proving that tests and proofs bite

Every specification change and every safety check gets a mutation check
in the same PR:

- Proof mutants: break the code the way the spec is meant to catch and
  confirm Verus rejects it.
- Checker mutants: mutate emitted code (drop a bound check, invert a
  guard, replace an advancing add with a move) and confirm the test-only
  checker refuses every mutant of each kind, with counts in the theorem
  file.
- Kani mutants: a wrong body, or a wrong expected value in the harness,
  must report `VERIFICATION:- FAILED`.
- Test mutants: a new test must fail on the base or on a deliberate
  mutation (`is_default` inverted, an anchoring check removed).

Proof, Kani and test mutants go into the tree as the theorem's list,
`verus/mutants/<ID>.tsv`, one tab-separated line per edit: the mutant's
name, the file (or `FILE#N/M`), the text it replaces (`\n` for a
newline), the replacement, and what must refuse it (`verus CRATE
[MODULE]`, `kani CRATE HARNESS` with the full name `kani.sh --list`
prints, `test CRATE [FILTER]`, `build CRATE`,
`make TARGET`, or `equivalent: REASON`), optionally followed by checks
it must pass first. The kit's `mutants.sh` runs it (`make
verus-mutants`; `make verus-mutants-check` in seconds, with no cargo),
and the `mutants` check of `.chainguard/ci/mutants.yaml` runs the lists
a pull request touches at its head. A mutant that does not build is
`BAD` for a verus, kani or test kill: name `build CRATE` when the
compiler's refusal is the evidence. The theorem's Mutants section names
each mutant of the list and cites the run's commit.

## Test doubles and duplicated decisions

A test that exercises a path production does not take certifies
something untrue, just as a double that diverges does (the Checks
platform's guide to test doubles). For ports:

- When a decision exists on a fast and a slow path, test the one that
  runs, or assert the two agree on a shared table.
- When a restated body stands in for executable code in a proof
  (challoc's verification-only theorems), add a test that compares the
  restatement's calls with the body's (`src/api/restated.rs`).
- When a fast path is compiled only on some architectures, a test must
  fail when no code was made, on each architecture's CI leg.

## What to prove versus what to test

| prove | test |
|---|---|
| memory safety of anything that maps or runs generated code | that refused code falls back (JS8) |
| equality of fast path and slow path | equality with the C library (the oracle is outside Verus) |
| bounds: offsets, ovector values, work, recursion depth, heap limit | consumer behaviour, error text |
| allocator invariants: disjoint blocks, metadata integrity, valid frees never abort | weak-memory behaviour on hardware (stress tests) |
| what attacker input can place in executable bytes | that generated tables match upstream's |

Run Verus locally only while writing new proofs, and then focused
(`cargo verus focus`, `--verify-only-module`). Let CI's leg verify
rebases, conflict-only restacks, and doc or test-only changes.
