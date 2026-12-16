# Templates

Skeletons a new port copies: the proof ledgers' file headers, the seams
and theorem documents, the Kani record, the known-differences ledger, and
outlines of `AGENTS.md` and `CONTRIBUTING.md`. They come from the PCRE2 port
(a private repository) and chainguard-project-theseus/challoc at
`7ef336c4` with the project names taken out.
The rule text in each header (how FLOOR ratchets, how RLIMIT headroom
and REACH rows work) is the contract the counter enforces and agents
read, so keep it as written in the port's own file; fill in the
placeholders and the rows.

A port takes the kit as the theseus-proved-port package, pinned
`theseus-proved-port~{KIT_VERSION}` (v0.3.0 or later). The release is
the package pin (the Checks environments, the development sessions'
environment, `.chainguard/develop.yaml` or the file its `from:` names,
here `.chainguard/ci/env/dev.yaml`, and the Makefile's
`PROVED_PORT_VERSION`, with the proved-port
marketplace ref in `.claude/settings.json`), so no file names it in a
line of its own. `make verus-headers`
(`/usr/share/proved-port/make/headers.sh`) holds each file's header,
its whole leading `#` comment, to the installed template's, so the
port's own comments go after a blank line below it. The verus checks
(`.chainguard/ci/verus.yaml`) run it as their first step, so a header
that drifts fails the pull request that drifts it.

`AGENTS.md` and `CONTRIBUTING.md` point at those headers rather than
restating them.

`make verus-headers` holds only the kit's Verus files, which
`kit/make/VERUS-FILES` names (the package installs that list beside
`headers.sh`, with every template under its own name in
`/usr/share/proved-port/templates/`, and holds only the listed ones):
the headers of `verus/FLOOR`, `RLIMIT`,
`REACH`, `MINTS` and `verus/count.toml`, of `.chainguard/ci/verus.yaml`,
`.chainguard/ci/miri.yaml` and `.chainguard/reviewers.yaml`, and the
kit rule (the item whose first words are `- The kit`) of
`.chainguard/review-prompt.md`. A port has
no copy of the counter or the make targets. Every other template here is a starting point,
not held: the port reshapes it to its own checks ("Repository
configuration" below).

The placeholders are `{PORT}` and its kin throughout. A port started
from a port template whose files say `__PROJECT__` writes
`{PORT}`'s value there too: the kit's spelling is the one these
templates and their checks use.

The FLOOR raise rule is the same in every port: FLOOR and the README
badge rise in a pull request of their own, to the figures the check
names, never in the pull request that earns them, so that pull requests
landing in parallel do not conflict there. One exception is the
port's first proof pull request, which may raise FLOOR from 0.0 in the
same pull request, whether it brings the counter or the counter landed
earlier with FLOOR at 0.0 (FLOOR's header; `kit/count/README.md`,
"Bootstrapping a port"). A FLOOR pull request may also stop below the
figure the check names, never below the base revision's, for an open
pull request that lands that share lower (FLOOR's header).

| template | copy to | what it holds |
|---|---|---|
| `verus/FLOOR` | `verus/FLOOR` | the coverage ratchet: four figures, `lowered` lines |
| `verus/count.toml` | `verus/count.toml` | the counter's configuration: `[crates]`, with the `cfg` atoms the proof run settles (`verus_sets`, `verus_never_sets`), `[floor]` and `[badge]`; add the sections of the checks the port runs (kit/count/README.md, "Configuration") |
| `PORT-README.md` | `README.md` | the port's README: its title, the Verus badge at FLOOR's figures (0.0 until the first proof), and outline sections |
| `verus/RLIMIT` | `verus/RLIMIT` | rlimit headroom: `max-share`, `allow`, `rlimit-raised` |
| `verus/REACH` | `verus/REACH` | functions a C caller reaches that Verus does not check |
| `verus/MINTS` | `verus/MINTS` | the C caller's token kinds and mints, for a port that mints tokens through one trusted function |
| `verus/README.md` | `verus/README.md` | the sections the headers cite: Coverage (the run commands, the `shipped` row, FLOOR and the badge, which links to `verus/README.md#coverage`) and Counter in prose, shaped on the PCRE2, Expat and zlib ports; the rest as headings |
| `verus/SEAMS.md` | `verus/SEAMS.md` | the core-library seams table and its columns, for hand-written seams tables. A port on the counter's generated-ledger back end (`[ledger]`) keeps a SEAMS.md that defines the ledger's kinds, categories, tools and statuses, with a "Status" section, which verus/FLOOR's header cites (challoc's; kit step 3 templates it) |
| `verus/seams.rules` | `verus/seams.rules` | the rules of the kit's seam ledger generator (`kit/verus/seams`, PLAN step 3): ledger and source paths, tools, categories, category heuristics, cited-check tags; a starting point (challoc's lists) that the port reshapes, which no kit check compares. The package installs the generator as `proved-port-seams` (a checkout's `kit/install.sh` too), which the template's `command` names; a port that runs it another way sets `command` to how. `-check` fails on a discharged status that cites no check, on a `TAG: ` that names nothing, and on a discharged status citing a tag marked `partial`, and resolves the citations of tags with `cite-fn` (Kani harnesses, guard tests), `cite-assert` (labeled assertions), `cite-test` (tests of a test crate, challoc's loom models; commented in the template), `cite-case` (pass cases of a cases table, challoc's GenMC cases; commented in the template) and `cite-row` (table rows) lines; the port's own script resolves the other tags' citations (challoc's Isla and emptyasm) from `seams -cites` (one line per citation). With a `notcopy FILE TAG` line (challoc's, commented in the template), `-check` also fails a `tracked struct` or `tracked enum` with no not-Copy check in FILE (`<T as NotCopy<_>>::HOLDS` and `<T as NotClone<_>>::HOLDS` under a `` `T` `` label, FILE holding the second impls), a second tracked type of a name, a tracked type whose name it cannot read (a macro's `$n`), and a tracked-type seam whose TAG citations hold no not-Copy check of its type; write a generic type's check at Copy arguments (`K<u8>`). With a `pins FILE` line (challoc's `verus/kani/pins.txt`, commented in the template), `-check` also holds FILE's `SRC<TAB>LINE[<TAB>NAME:ROLE]` rows in place in SRC (the lines a Kani harness runs a copy of), each `NAME:copy` row equal to its `NAME:orig` row, and fails a status naming FILE with no row for its source file. With a `vuln-classes FILE` line (commented in the template), `-check` also reads the vulnerability-class catalog FILE in `verus/VULN-CLASSES.md`'s layout and fails each `ID (#n)` theorem citation and `gap: #n` there that does not resolve, a ruled out by cell that cites neither form and is neither `not shipped` nor `by construction:`, and a class section whose **Proved.** or **Gap.** paragraph is missing or cites neither form (ids written otherwise are not read) |
| `verus/THEOREMS.md` | `verus/THEOREMS.md` | the trusted base; each theorem file's first line is its index entry |
| `verus/VULN-CLASSES.md` | `verus/VULN-CLASSES.md` | the vulnerability-class catalog: one row per upstream CVE or advisory (id, year, class, upstream function, the port's counterpart, the theorem that rules the class out for every input or the `vuln class:` issue that will, sources), a section per class, the gaps list, and keeping it current; a starting point; with a `vuln-classes` line in `verus/seams.rules` (commented in the template), `proved-port-seams -check` fails its `ID (#n)` and `gap: #n` citations that do not resolve (a theorem with no `verus/theorems/ID.md`, a `gap: #n` not in Gaps or a Gaps item nothing cites), a row's class with no section, a ruled out by cell citing neither form that is neither `not shipped` nor `by construction:`, and a class section whose **Proved.** or **Gap.** paragraph is missing or cites neither form; an id written otherwise, and a `by construction:` row's named check, are not read, and the rest stays true by review |
| `verus/theorems/TEMPLATE.md` | `verus/theorems/<ID>.md` | one theorem: statement, mutants, checks, what it does not say, seams |
| `verus/seams/kani-TEMPLATE.md` | `verus/seams/kani-<seam id>.md`, or `verus/seams/kani-<crate>-<path under src/, / as ->.md`, one per source file, for functions outside `verus!` | one Kani record: contract, statement, translation, review, tests |
| `docs/abi/README.md` | `docs/abi/README.md` | the `ABI-nnn` known-differences ledger: entry format, ID rules, the check |
| `docs/abi/ABI-001.md` | `docs/abi/ABI-<nnn>.md` | one ledger entry, a file of its own whose first line is its heading |
| `AGENTS.md` | `AGENTS.md` | outline: non-negotiables, workflow, proofs |
| `CONTRIBUTING.md` | `CONTRIBUTING.md` | outline: hard rules, tests, FLOOR and rlimit, sending a change |

## Applying them

1. Copy each file you need to its path in the port. Copy
   `theorems/TEMPLATE.md` and `seams/kani-TEMPLATE.md` to their real
   names; never leave the `TEMPLATE` files in the port, since the
   counter reads every `verus/theorems/*.md` as a seams table and every
   `verus/seams/kani-*.md` as a record.
2. Replace every `{PLACEHOLDER}`. A placeholder in capitals is a value
   (`{PORT}`, `{LIBRARY}`, `{UPSTREAM_VERSION}`, `{CAPI_CRATE}`,
   `{VERUS_RELEASE}`, `{KANI_RELEASE}`, `{RUST_STREAM}`, `{MSRV}`,
   `{KIT_VERSION}`, the release the package pin names, such as `0.3.0`);
   one with a colon (`{SIGNING_POLICY: ...}`) is a value its text
   describes, and where it lists choices split by `|`, keep one; one in
   a sentence (`{How to run the gate ...}`) is prose to write, or to
   delete with its item when it does not apply. When you are done, this
   finds none:

   ```sh
   grep -rnE '\{[A-Z][A-Z_]*[}:]|\{[A-Z][a-z]' README.md AGENTS.md CONTRIBUTING.md docs/abi/ verus/
   ```
3. Start FLOOR at the counter's first run: record the figures its
   `shipped` row names, rounded down, as the check prints them. A port
   with no proofs yet starts at `0.0`, and its first proof pull request
   may raise it in the same pull request. From then on it rises only in
   pull requests of its own (above).
   README.md's badge line gives FLOOR's `functions` and `lines`, and with
   `[badge]` the check fails when it does not, so each change that moves
   those figures replaces the line with what `verus-count --badge .`
   prints (kit/count/README.md, "The badge").
4. Delete the sections that do not apply: `verus/MINTS` for a port whose
   C API makes no ghost tokens on trust, `verus/REACH`'s macro-root item
   for a port without an exports macro, the unwinding rule's allocator
   variant for a port that returns error codes.
5. Keep the files true from then on: a change that adds a theorem adds
   its file, headed `# <ID>. <title>`, a seam its row, a Kani-discharged
   seam its record.

The coverage counter that reads FLOOR, RLIMIT, REACH, MINTS, the seams
tables and the Kani records is kit step 2 (`kit/PLAN.md`).

## Repository configuration

The Chainguard Checks files a port's repository needs: its checks, its
development and deps-agent environments, its reviewer and its code
owners, and the Claude Code settings that give its sessions the
proved-c-port skill. Each copies to the same path in the port, except
`.chainguard/requested/mutants-all.yaml`, which goes to the port's
`.chainguard/ci/mutants-all.yaml` (Checks and Claude Code read them
only at the repository root, so the copies here run nothing). They come from
chainguard-project-theseus/challoc main at `6268155e` (#688 merged) with
#689 (`2e452c18`), and from the PCRE2, zlib and Expat ports, which
are developed in private repositories.

| template | what it holds | shaped on |
|---|---|---|
| `.chainguard/ci/lint.yaml` | rustfmt, clippy, the source rules (`make lint-unsafe`, `make kit-calls` over `ci/kit-calls.rules`, `ci/header-check.sh`), shellcheck from the packaged `shellcheck~` | the PCRE2 and Expat ports; shellcheck as the zlib port |
| `.chainguard/ci/test.yaml` | cargo test and `ci/abi.sh` on amd64 and arm64; msrv on the `rust-version` toolchain | the PCRE2, Expat and zlib ports |
| `.chainguard/ci/verus.yaml` | `verus` and `kani` against the pull request's base; `verus-main` and `kani-main` on main, `verus-main` against the start of the push; one architecture (large-arm64, 60 and 30 minutes) by default, with a commented `verus-amd64` for proved code that differs by target | the PCRE2 port, challoc, the Expat port; `verus-amd64` as challoc's `verus-arm64` |
| `.chainguard/ci/mutants.yaml` | the proof mutants (`make verus-mutants`, the kit's `mutants.sh`): `mutants` on the lists a pull request touches, `mutants-check` (`make verus-mutants-check`, no cargo) on every pull request, both call checks in `ci/kit-calls.rules`; verus.yaml's packages and class, with a commented `mutants-amd64` | the libxml2 port's interim check (its lists in `verus/mutants/<ID>.tsv`) |
| `.chainguard/requested/mutants-all.yaml` | copied to the port's `.chainguard/ci/mutants-all.yaml`: `mutants-all`, `make verus-mutants-all` over every list in two shards (no `MUTANTS_BASE`, `VERUS_BASE` or `MUTANTS_ARGS` narrows it, and the mutants targets fail one, or a `MUTANTS_SHARD` or `MUTANTS_SHARDS`, that the port's Makefile sets, even to nothing), on request only (`ci/run:mutants-all`), with no call line; mutants.yaml's packages. Kept out of `.chainguard/ci` here, whose checks calls-test holds to a call line for every kit target; its own test is calls-test's `TestRequestedMutantsAll`, run by `kit-calls-test.sh` | the libxml2 port's interim check |
| `.chainguard/ci/fuzz.yaml` | `fuzz`, `fuzz-diff` and `fuzz-abi` on request, each fuzzer after its self-test; `known-citations` on every pull request | the PCRE2 and Expat ports |
| `.chainguard/ci/conformance.yaml` | the deviations ratchet on both architectures; `differential` on request | the PCRE2, zlib and Expat ports |
| `.chainguard/ci/consumers.yaml` | one instance per consumer, on request | the PCRE2, zlib and Expat ports |
| `.chainguard/ci/env/default.yaml` | the empty default environment | all four |
| `.chainguard/ci/env/dev.yaml` | the union of the checks' packages (consumers.yaml's apk-tools and wolfi-keys included), for sessions and the deps agent | the PCRE2 and zlib ports, challoc#688 |
| `.chainguard/develop.yaml` | sessions `from: .chainguard/ci/env/dev.yaml`, plus `claude` (Claude Code for owner agents in sessions), which no check installs | the PCRE2 and zlib ports, challoc#688 |
| `.chainguard/deps.yaml` | the Checks deps agent: crates, toolchain (Rust, Verus with vstd, and Kani as one set), msrv (rust-version with the msrv check's toolchain), kit (the theseus-proved-port pin with `PROVED_PORT_VERSION` and the held headers), tools, the reference library, consumers | the PCRE2 port, challoc#689, the zlib and Expat ports |
| `.chainguard/reviewers.yaml` | the Checks reviewer `{PORT}`: `approve: true`, the read limits, no `diff_lines` (deprecated), and `rerun_on_checks` on the presubmit aggregate, since the reviewer reads its results | the zlib port and challoc |
| `.chainguard/review-prompt.md` | the sections the four prompts share, plus the runtime-costs-of-proof check (with the coverage-first rule) and the shared-coverage-lines check, which cite AGENTS.md; the port writes its own checks. Evidence reads the presubmit results, as the zlib port's does; the kit rule holds the kit's pins to one release, moved as one | all four; Evidence from the zlib port, the kit rule from the PCRE2 port's counter rule, the check from proved-c-port's "Prove the producer, not its output" (#13) |
| `.github/codeowners.yaml` | the codeowners-gate sidecar: one gated `*` entry, the maintainers and `bot:{PORT}` | the PCRE2 port, challoc, the zlib port |
| `.github/CODEOWNERS` | the sidecar's rendering, without the `bot:` owner | the PCRE2 port, challoc, the zlib port |
| `.claude/settings.json` | the proved-port plugin marketplace (chainguard-project-theseus/proved-port) at `v{KIT_VERSION}`, the release the package pin names, and the `proved-c-port` plugin enabled | the PCRE2 port, with the public repository and the release's ref |

Of these, the Verus files (`.chainguard/ci/verus.yaml`,
`.chainguard/ci/miri.yaml`, `.chainguard/reviewers.yaml` and the
kit rule of `.chainguard/review-prompt.md`) are held to the kit
by `make verus-headers`. The rest (conformance, consumers, fuzz, test,
lint, the environments, `develop.yaml`, `deps.yaml`, the codeowners
files, `.claude/settings.json`) are starting points: the port copies
them, then reshapes them to its own checks, and nothing holds them to
the kit afterwards (the Expat port
and the Rust port template each keep a shape of their own for several).

### The required Verus check set

A port has every Verus check name from its first commit, so its check
selection only grows. Chainguard Checks refuses a run whose change
deselects one of its own checks (a check key deleted or renamed, the
way the zlib port hit it), so a port that starts without a check and drops
it later cannot land that change; one that adds a check later is fine,
but has no gate there until it does. From the first commit:

| file | check | trigger |
|---|---|---|
| `.chainguard/ci/verus.yaml` | `verus` (`make verus` against the pull request's base) | presubmit |
| `.chainguard/ci/verus.yaml` | `verus-main` (`make verus` against the start of the push) | postsubmit |
| `.chainguard/ci/verus.yaml` | `kani` (`make kani`), for a port that will discharge seams with Kani | presubmit |
| `.chainguard/ci/verus.yaml` | `kani-main` (`make kani`), likewise | postsubmit |
| `.chainguard/ci/test.yaml` | `msrv` (`cargo build --release` on the `rust-version` toolchain) | presubmit, postsubmit |
| `.chainguard/ci/mutants.yaml` | `mutants` (`make verus-mutants` on the lists the pull request touches) | presubmit |
| `.chainguard/ci/mutants.yaml` | `mutants-check` (`make verus-mutants-check`) | presubmit |

Each passes on a port with no proofs yet:

- `verus` and `verus-main` pass at FLOOR 0.0 with the 0.0 badge, on a
  port with no `verus!` code, with the base Checks sets (a pull
  request's, or the start of a push to main) and also when that base
  predates `verus/`. On such a
  port `cargo verus focus` (Verus 0.2026.10.18) warns that no crate
  opted into verification, exits 0 and writes empty statistics, which
  the counter reads as no verified function; the counter's
  `a_port_with_no_proofs_passes_at_floor_zero` test holds both that and
  statistics with no module times.
- `mutants` and `mutants-check` pass with nothing to run while
  `verus/mutants/` holds no list, and `mutants` also when a pull request
  touches none of the lists (`mutants.sh` says so).
- `kani` and `kani-main` fail when the selection has no harnesses,
  since cargo kani passes a crate with none and so would check nothing.
  A port with no harnesses yet declares it in its Makefile, before the
  include:

  ```make
  KANI_NONE = yes
  PROVED_PORT_VERSION = {KIT_VERSION}
  PROVED_PORT_HOME ?= /usr/share/proved-port
  include $(PROVED_PORT_HOME)/make/proved-port.mk
  ```

  `make kani` then lists the harnesses, passes when there are none, and
  fails when there are any, so the pull request that adds the first
  harness deletes the line. `kani.sh`'s header says the same.

A port that will never use Kani (the Expat port) leaves `kani` and
`kani-main` out from its first commit, as verus.yaml's header says, and
sets `VERIFY_TARGETS = verus` in its Makefile.

`make verify` runs every target `VERIFY_TARGETS` lists, by default
`verus kani`. The package build runs it (the package-build
repository's `theseus/verify` pipeline, with `VERUS_BASE=none`) and nothing else,
so a port whose checks verify more (challoc's second quantum, its
not-Copy control and Kani bool-comparison scan, its regular-format Kani
run, `make kani-regular`) lists those
targets too, in the Makefile, before the include:

```make
VERIFY_TARGETS = verus verus-q8 notcopy-control kani-boolcmp kani kani-q8 kani-regular kani-regular-q8
```

A check that adds verification adds its target to the list in the same
pull request.

lint.yaml's `source-rules` check runs `make lint-unsafe`, which fails
until the Makefile names the packages allowed unsafe code. A port sets
them before the include, and `UNSAFE_WORKSPACE_LINTS = no` too if its
root manifest has no `[workspace.lints.rust]` denying `unsafe_code`:

```make
UNSAFE_CRATES = {CAPI_CRATE}
```

`make lint-unsafe` does not check `SAFETY:` comments. The clippy check
(`-D warnings`) holds them once `{CAPI_CRATE}` has clippy's
`undocumented_unsafe_blocks` on. It is a restriction lint, off by
default. So a port turns it on where `{CAPI_CRATE}`'s lints come from:
`undocumented_unsafe_blocks = "deny"` under `[workspace.lints.clippy]`
if `{CAPI_CRATE}` inherits the workspace lints (`[lints] workspace =
true`, possible with `unsafe_code = "deny"`), or under its own
`[lints.clippy]` if it does not (needed with `unsafe_code = "forbid"`,
which `lint-unsafe.sh`'s header covers). A port that keeps its own
`SAFETY:` check, or any other rule of its own (a budget of unsafe
blocks), adds it as a script under `ci/` and a step of `source-rules`
after `make kit-calls`.

`source-rules` then runs `make kit-calls`, which holds the port's
checks to `ci/kit-calls.rules` (copied from `templates/ci/kit-calls.rules`):
each check a `call` line names gates a merge, installs the kit, sets
no variable the line does not allow, has no `when.changed` list, and
runs the named kit targets in its first steps; and no check names a
path a `forbid` line names, an in-tree copy the kit replaced. The
target reads what `chainctl checks explain --output=json .` resolves,
so the check installs `chainctl`, pinned (`chainctl~{CHAINCTL_RELEASE}`)
because the checker refuses a field of explain's output it does not
read: a chainctl that prints a new one fails on the deps agent's tools
pull request that moves the pin, which waits for a kit release, and
not on an unrelated one. The kit's own `kit-calls-template` check runs
the newest chainctl, so it sees such a change first. A port adds a call line for each
check of its own that runs a kit target, and drops the kani lines if it
leaves Kani out; a check that splits Kani between instances cannot be
a call check (the rules file's header says why).

Where the ports differ, a template takes the shape most of them share,
and its comments say what a port may change: a second architecture for
the proofs (verus.yaml's `verus-amd64`), a larger class with its reason,
no Kani (verus.yaml's header lists what to delete), or consumers from
packages that run on every pull request. Check keys are
the ones the ports use, so the `ci/run:<check>` labels carry over. The
deps entries each repeat the rules the agent must keep, since it sees
only its entry's prompt: FLOOR never goes down and gains no `lowered`
line (but in the kit entry, where a release's notes say a share its
counting rule drops takes a `lowered` line: the entry checks the drop
against `verus-count --list`, prepares the line naming the release and
change, moves README.md's badge, and leaves the bump a draft for a
person, who may verify more instead), the
kit's pin (`theseus-proved-port~`, `PROVED_PORT_VERSION`, and
the proved-port marketplace ref in `.claude/settings.json`) moves only
through the kit entry, and a reference bump
updates the `docs/abi/` entries, the deviations lists and the
known-differences rows in the same pull request. The kit entry moves
every kit pin together to the newest release, with no waiting period
(the kit is first-party), takes the kit's header text where `make
verus-headers` reports drift, applies what the release's CHANGELOG asks
of ports that is new since the old pin, within the entry's paths only
(the rest is listed for a person; with no CHANGELOG, only its
`make verify` example), and leaves a bump whose counter fails any
other gate the old one passed for a person. The toolchain entry
commits the pin moves before it runs any suite, so a run that outlasts
the deps agent's two-hour budget still pushes a draft, then runs every
suite in the guest, Kani included, as the PCRE2 port's does. A port whose
suites do not fit the budget together leaves `make kani` to the pull
request's kani check and fixes what it reports on a turn, as the zlib
port's and challoc's do; its body then says Kani was left to the check. A port
with this file deletes `.github/dependabot.yml`.

The `verus` and `verus-main` checks run no counter tests: the package's
own build tests the counter. `make verus` fails when the installed KIT
or `verus-count --version` names another release than
`PROVED_PORT_VERSION`, so a stale install or another counter on PATH
fails.

The verus checks compare verus/FLOOR and verus/RLIMIT with one base, by
one rule: the base Checks sets (`CHAINGUARD_BASE_REVISION`), which both
`verus` and `verus-main` read. On a pull request (`verus`, presubmit) it
is the pull request's base. On main (`verus-main`, postsubmit) it is the
start of the push the run covers: Checks settles a burst of pushes into
one run at the last, and names as its base the tip its previous run
planned (when that is a first-parent ancestor, else the first parent).
`HEAD^` is not the base there: when a run covers two merges, `HEAD^` is
the first of them, and that merge would never be compared with main
before it. A run with no base fails rather than SKIP.

Every verus run compares FLOOR with that base. Where verus/FLOOR exists, a
run with no base fails, never SKIPs: the port's `make verus` passes
`--base-rev` and fails when `VERUS_BASE` is empty, as verus.yaml's
header says. A wrapper that prints SKIP and passes when no base is set
(the zlib port's early `verus/count.sh`) lets main lower FLOOR unseen. A local
run passes `VERUS_BASE=none`, which gives the counter `--no-base`; the
counter refuses a `--floor` run with neither `--base-rev` nor
`--no-base` (proved-port#20).

A port whose `.chainguard/ci/identities.yaml` has a `trust` section
places chainguard[bot] (107423345), which opens the deps agent's pull
requests, in the group its member subring trusts, as challoc's `bots`
group does; without it those pull requests run at ring 0 and cannot
reach crates.io. deps.yaml's header says the same, since the kit ships
no identities.yaml template.

Apply them as above: copy, fill the placeholders (also `{MSRV}`,
`{SHELLCHECK_RELEASE}`, `{CHAINCTL_RELEASE}`, `{CLANG_STREAM}`, `{REFERENCE_PACKAGES}`, the
reference library's Wolfi packages as a comma-separated list such as
`zlib~1.3.2.1, zlib-dev~1.3.2.1`, `{REFERENCE_NAME}`, `{VERUS_CRATES}`,
`{PORT_ENV}`, `{DEPS_HOUR}`, `{CONSUMER_NAME}`, `{MAINTAINERS}` and
`{MAINTAINER_HANDLES}`), and delete the checks and entries that do not
apply. Then `chainctl checks validate` passes, and these find none (the
YAML files hold flow maps such as `{CONSUMER: selftest}`, so they take
the stricter pattern):

```sh
grep -rnE '\{[A-Z][A-Z_]*\}|\{[A-Z][a-z]' .chainguard/ci .chainguard/*.yaml .github/codeowners.yaml .github/CODEOWNERS .claude/settings.json
grep -nE '\{[A-Z][A-Z_]*[}:]|\{[A-Z][a-z]' .chainguard/review-prompt.md
```

Render `.github/CODEOWNERS` from the sidecar with the codeowners-gate
tool's apply step rather than by hand; the template shows what it
writes.

### The required check

A repository file cannot make a check required. The default branch's
protection must require `Chainguard Checks (presubmit)`, pinned to the
`chainguard` check app so that no other app can satisfy it, and nothing
else: the aggregate fails whenever a presubmit check fails, and the
on-request checks stay out of it. That setting is a repository ruleset
that the organization's administrators manage as code, not one made by
hand: a new port asks them to add it to the ruleset that requires that
context with the `chainguard` app's `integration_id`.

### The optional Miri checks

A port whose C API crate has unsafe code may run its tests under Miri.
These files are optional: a port without them deletes the deps.yaml
`miri` entry and env/dev.yaml's `libgcc`. They come from the PCRE2 and
Expat ports.

| template | copy to | what it holds |
|---|---|---|
| `.chainguard/ci/miri.yaml` | `.chainguard/ci/miri.yaml` | `miri` (Stacked Borrows, the thread seeds and the plain known tests) on every pull request and merge; `miri-tree` (Tree Borrows and the `tree-borrows` known tests) on request |
| `ci/miri.sh` | `ci/miri.sh` | the passes, sharded one per vCPU, with a dated nightly from rustup |
| `ci/miri-known.txt` | `ci/miri-known.txt` | the tests that hit an open, Miri-confirmed bug: `TEST #ISSUE REASON`, or `TEST #ISSUE tree-borrows REASON` for a report only Tree Borrows makes |
| `ci/lib.sh` | `ci/lib.sh` | `fetch`, `rust_host` and `rustup_pinned`, which pin rustup-init and the nightly's channel manifest by SHA-256 |

The deps.yaml `miri` entry moves the nightly and the rustup-init pin. A
port where another script installs a toolchain with `rustup_pinned`
(the PCRE2 port's ci/test-32.sh) moves the rustup-init pin in the entry
that owns that script instead (the PCRE2 port's toolchain entry), and the `miri` entry
leaves it alone.

A known test must still fail with undefined behaviour (the Expat port's rule):
ci/miri.sh leaves a plain row's test out of every pass, runs it alone
under Stacked Borrows (the `miri` check) and fails when it passes, so
the fix deletes its row, and when it fails another way, so the row is
updated. A `tree-borrows` row is for a report only Tree Borrows makes:
its test runs in the Stacked Borrows passes (the thread seeds included)
like any other, is left out of the Tree Borrows pass, and is run alone
there (the `miri-tree` check) under the same rule. A row that names no
listed test, or no `#issue`, fails it too. A test Miri cannot run is not a row: it says so
with `cfg(miri)`, or its file goes in `nomiri`.

Where the two ports differ, ci/miri.sh's settings choose:

- `nomiri`: the test files Miri cannot run. The Expat port runs only
  the library's tests, since tests/c_link_test.rs links C; the PCRE2
  port runs every test binary. The template finds the binaries as the
  PCRE2 port does and leaves out those `nomiri` names.
- `thread_tests`: the PCRE2 port's tests start threads, so it runs them
  again over the scheduler seeds 0..4; the Expat port's start none. With
  `no`, a test that starts a thread fails the script until it says
  `yes`. The thread tests are found by scanning the source, as the PCRE2
  port does. The PCRE2 port fails when a name it finds is not in the Miri listing. The template skips
  that name instead, as a test that `cfg(not(miri))` or a feature leaves
  out of the Miri build. A name that matches more than one listed test
  still fails.
- `flags`: the PCRE2 port passes `-Zmiri-permissive-provenance` for the
  one integer-to-pointer cast it keeps (its recursion guard); the Expat
  port passes nothing.
- The PCRE2 port has no known list, the Expat port lists three tests.
  The template keeps the list, empty.
- The Expat port runs one Miri process per test, so the first undefined
  behaviour in a shard does not hide the shard's later tests; the PCRE2
  port runs each shard's tests of a binary in one process, which is
  faster. The template does as the PCRE2 port does; the failing shard's
  log names the test.
- The PCRE2 port's ci/miri.sh installs curl in a session that lacks it; the
  template's env/dev.yaml has curl, so the template does not.

Fill the placeholders as above, also `{MIRI_NIGHTLY}`,
`{MIRI_MANIFEST_SHA256}`, `{CAPI_CRATE_DIR}` (the crate's directory, such
as `crates/{CAPI_CRATE}`), `{RUSTUP_RELEASE}` and the two
`{RUSTUP_INIT_SHA256_...}` values (both sources pin rustup 1.29.2), and
keep one choice of each of `nomiri`, `thread_tests` and `flags`. Add a
`miri` target to the Makefile that runs `sh ci/miri.sh` in a session.
The shell files use `${VAR:-}`, so they take a pattern that skips `${`;
this finds none when you are done:

```sh
grep -nE '(^|[^$])\{[A-Z][A-Z0-9_]*[}:]|\{[A-Z][a-z]' ci/miri.sh ci/lib.sh ci/miri-known.txt .chainguard/ci/miri.yaml
```
