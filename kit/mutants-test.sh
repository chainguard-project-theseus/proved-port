#!/bin/sh
# kit/mutants-test.sh: tests of kit/make/mutants.sh (make verus-mutants)
# on a scratch port in git, with a stub cargo on PATH and a stub kani.sh
# beside a copy of the runner. The stubs read markers the mutants write
# into the copy: BROKEN_PROOF fails a verus check (a `verification
# results` line with an error), BROKEN_TEST a test check, BROKEN_KANI a
# kani check, NOBUILD every cargo check before it checks anything (a
# compiler error), NOLOCK every cargo check before the compiler (a lock
# file cargo cannot resolve), KANI_EXTRA has a kani check name another
# harness beside its own, KANI_TWICE its own twice, LONGKANI and
# LONGBUILD a kani or a build check with a reason of over 240 characters,
# KANI_FAILPAT a kani check that prints its verdict before its failed
# check (as kani.sh does under KANI_FAIL_PATTERN),
# FAKE every check with a compiler error that
# quotes the kinds' lines, HANG makes it hang, STUBBORN makes it hang
# ignoring TERM, with a child that ignores it too. Each case spells out
# the lines it expects:
#   - a list whose mutants are all killed or equivalent passes: verus,
#     test, kani, build and make kills (a kani kill with the file:line
#     Kani prints under its failed check, also when its verdict comes
#     first), a PASS check that passes first,
#     a mutant of two edits (one of them spanning lines, with \n, \t and
#     \\ escapes), FILE#N/M, the two control passes of each distinct
#     check (once each, then each again after all of them), the
#     flags the make variables give (KANI_ARGS among them), the summary
#     naming the head, and the port's files left as they were;
#   - each failing outcome on its own: a survivor, a timeout, a stale or
#     doubled FROM, an edit that changes nothing, a verus kill that does
#     not build, a PASS check that refuses, an equivalent mutant a PASS
#     check refuses, an unknown check, a MUTANT its theorem lacks, a
#     missing theorem file, lines of a mutant apart, a later line with a
#     KILL, malformed lines, FILE#N/M forms and FILEs git would not print
#     (src//a.rs, ./src/a.rs), an empty MUTANT on the
#     last line, an equivalent mutant with no reason, a file that does
#     not exist, an empty list, edits that undo each other, a verus check
#     of a crate VERUS_CRATES leaves out, a compiler error that quotes a
#     kind's line, a build check that fails before the compiler, an
#     equivalent mutant with no PASS that a KILL check of its list
#     refuses, one in a list with no KILL check, a KILL with blanks
#     around its words, a test check whose filter matches no test, a
#     FILE that is a symbolic link (one that points out of the port:
#     its target stays as it was) or that git does not track, a PASS of
#     `;` and blanks alone, a check that refuses the unmutated copy on
#     its second control run (a PASS check left a file in
#     CARGO_TARGET_DIR, also one the KILL check uses up as it refuses,
#     and a check that passes and refuses by turns; with two jobs, a
#     check that refuses on the copy of the job that runs it, before the
#     state another job's PASS check leaves), a KILL check that
#     refuses the unmutated copy too, from a file it left as it refused,
#     a PASS check that refuses the unmutated copy, run again before
#     the KILL check that refused,
#     a check that ignores TERM (it and its child are killed at the
#     limit), a make check that a signal ends (a KILL or a PASS check,
#     and one ended so as it runs again to confirm a kill: BAD, did not
#     finish, with no build hint), a kani check whose CBMC ran out of
#     memory or failed (did not finish), one that runs out of Kani's own
#     harness timeout (TIMEOUT; on the unmutated copy, exit 2; also with
#     Kani's lines after `Thread N: `), one that checks another harness
#     beside its own (BAD as a KILL and as a PASS check; on the
#     unmutated copy, exit 2), one that checks its harness twice (BAD;
#     on the unmutated copy, exit 2), one that prints no line that it
#     checked its harness (on the unmutated copy, exit 2);
#   - a check that ends under its limit while date moves is no timeout,
#     and the runner waits for no watcher, also one that has not made
#     its session yet;
#     a check that replaces a tracked directory with a link out of the
#     copy has nothing written through the link, one that replaces a
#     tracked link out with a directory has nothing deleted below the
#     link's target, and one that replaces tracked files with hard links
#     out has nothing written through them;
#   - a reason cut to 240 characters keeps the file:line Kani or rustc
#     gives (a long failed check, a long compiler error);
#   - an equivalent mutant with no PASS runs its list's KILL checks; a
#     verus check with no MODULE verifies the whole crate;
#   - FILE#N/M replaces the Nth occurrence; a file with no final newline
#     keeps none, and a FROM cannot match a newline it lacks; a name that
#     ends a sentence in the theorem is found;
#   - a check that writes into the copy, takes away a file's run bit or
#     points a link elsewhere, does not reach the next mutant, and a
#     PASS check's files do not
#     reach the KILL check; a file git archive would leave out
#     (export-ignore) is in the copy;
#   - a check that fails on the unmutated copy exits 2, also when an
#     earlier check reads stdin; an index git cannot read and a stash
#     that fails exit 2, a tracked file whose time alone changed does
#     not;
#   - --check reports a stale line, a FILE that is a link or untracked,
#     runs no cargo, and passes a good list;
#   - --changed picks the lists whose list, theorem or FILE changed (a
#     list alone, and with MUTANTS_DIR spelled ./dir/; a FILE whose name
#     git quotes; a FILE renamed away, with diff.renames on), and passes
#     with nothing to run;
#   - MUTANTS_JOBS=2 gives the table one job gives, and the shards split
#     the mutants between them (shard 0 prints the split);
#   - a setting a check cannot take exits 2 before any check, naming it,
#     when a check of the kind that takes it runs (as a KILL or a PASS
#     check): a package selection (-p, -vp, --package=, --workspace,
#     --all, --exclude), a --target-dir, a --manifest-path outside the
#     copy, or a `--`, in MUTANTS_CARGO_FLAGS, VERUS_CARGO_FLAGS,
#     KANI_FLAGS or KANI_ARGS; a word in MUTANTS_CARGO_FLAGS that is
#     neither an option nor an option's value (after a flag, after an
#     option's value); a Verus selection in VERUS_FLAGS
#     (--verify-only-module, --verify-module=, --verify-function,
#     --verify-root) and --no-verify; a --harness or any --manifest-path
#     in KANI_FLAGS and KANI_ARGS; a KANI_MANIFEST outside the copy;
#     package, workspace, exclude, target-dir or manifest-path in the
#     kani flags of the manifest Kani reads (a [table], an inline table
#     over lines, dotted and quoted keys, an escape in a key, a key that
#     carries its value after `=`, a spaced header, CRLF lines, the
#     manifest KANI_MANIFEST names); a manifest that is not TOML. A
#     --manifest-path inside the copy, other flags and options with
#     their values, the settings of a kind that does not run, and a
#     manifest whose words only look so (a dependency renamed with
#     package, kani flags of other keys, the words in comments, strings
#     and arrays) run;
#   - a mutant that sets such a key in the manifest, as it leaves it, is
#     BAD before its kani check runs;
#   - a tracked link into the port's own tree (also through a link
#     outside it), or one that leads elsewhere from a copy than from the
#     port (climbing above the tree's top, or out of it through another
#     link), exits 2 before any check; links into the tree, links that
#     lead nowhere, and links to the same place outside from both run;
#   - with CARGO_BUILD_BUILD_DIR set, each copy's checks build in a
#     build directory of its own, with one job and with two;
#   - usage and settings errors exit 2.
# No Verus, Kani or cargo runs. Run it from the repository root; it needs
# git and setsid.
set -eu

src=$(pwd)/kit/make/mutants.sh
[ -f "$src" ] || { echo "FAIL: run it from the repository root (no kit/make/mutants.sh)" >&2; exit 1; }
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

fail() {
	echo "FAIL: $*" >&2
	exit 1
}

# The runner, beside a stub kani.sh, as the package lays them out.
mkdir -p "$tmp/make" "$tmp/bin"
cp "$src" "$tmp/make/mutants.sh"
cat > "$tmp/make/kani.sh" <<'EOF'
#!/bin/sh
echo "kani.sh args=$* KANI_CRATES=$KANI_CRATES KANI_HARNESS=$KANI_HARNESS KANI_EXACT=${KANI_EXACT-} KANI_SHARD=${KANI_SHARD-} KANI_JOBS=${KANI_JOBS-}" >> "$STUB_LOG"
if grep -rq NOBUILD src; then echo "error[E0425]: cannot find value"; exit 1; fi
if grep -rq FAKE src; then echo "error: VERIFICATION:- FAILED"; exit 1; fi
# The harness Kani checks, as Kani 0.68.0 prints it (after `Thread N: `
# when it runs harnesses side by side); KANI_EXTRA adds another (a
# filter in a Cargo.toml's kani flags would), KANI_TWICE prints it twice
# (a package selection there would check another crate's harness of that
# name too), STUB_KANI_END=quiet prints none (--quiet would).
if [ "${STUB_KANI_END-}" != quiet ]; then
	echo "${STUB_KANI_THREAD:+Thread 1: }Checking harness $KANI_HARNESS..."
	if grep -rq KANI_TWICE src || [ "${STUB_KANI_END-}" = twice ]; then
		echo "${STUB_KANI_THREAD:+Thread 2: }Checking harness $KANI_HARNESS..."
	fi
	if grep -rq KANI_EXTRA src || [ "${STUB_KANI_END-}" = extra ]; then
		echo "${STUB_KANI_THREAD:+Thread 1: }Checking harness smoke::check_extra..."
	fi
fi
# Kani's own ends that are no verdict, as Kani 0.68.0 prints them.
if grep -rq KANI_TIMEOUT src || [ "${STUB_KANI_END-}" = timeout ]; then
	printf '\nCBMC failed\nVERIFICATION:- FAILED\nCBMC timed out. You may want to rerun your proof with a larger timeout or use stubbing to reduce the size of the code the verifier reasons about.\n'
	exit 1
fi
if grep -rq KANI_OOM src; then
	printf '\nCBMC failed\nVERIFICATION:- FAILED\nCBMC appears to have run out of memory. You may want to rerun your proof in an environment with additional memory or use stubbing to reduce the size of the code the verifier reasons about.\n'
	exit 1
fi
if grep -rq KANI_CBMC6 src; then
	printf '\nCBMC failed with status 6\nVERIFICATION:- FAILED\n'
	exit 1
fi
# kani.sh under KANI_FAIL_PATTERN: the lines the pattern keeps (the
# verdict among them) first, then the tail of the log.
if grep -rq KANI_FAILPAT src; then
	printf 'VERIFICATION:- FAILED\nComplete - 0 successfully verified harnesses, 1 failures, 1 total.\n\nSUMMARY:\n ** 1 of 1 failed\nFailed Checks: assertion failed: x == 1\n File: "src/a.rs", line 2, in core::check_one\n\nVERIFICATION:- FAILED\n'
	exit 1
fi
if grep -rq LONGKANI src; then
	printf '\nSUMMARY:\n ** 1 of 1 failed\nFailed Checks: assertion failed: %s\n File: "src/a.rs", line 2, in core::check_one\n\nVERIFICATION:- FAILED\n' \
		"$(awk 'BEGIN { while (n++ < 300) printf "x" }')"
	exit 1
fi
if grep -rq BROKEN_KANI src; then
	printf '\nSUMMARY:\n ** 1 of 1 failed\nFailed Checks: assertion failed: x == 1\n File: "src/a.rs", line 2, in core::check_one\n\nVERIFICATION:- FAILED\n'
	exit 1
fi
echo "VERIFICATION:- SUCCESSFUL"
EOF
cat > "$tmp/bin/cargo" <<'EOF'
#!/bin/sh
echo "cargo $* CARGO_TARGET_DIR=${CARGO_TARGET_DIR-}" >> "$STUB_LOG"
[ -z "${CARGO_BUILD_BUILD_DIR-}" ] || echo "build-dir $CARGO_BUILD_BUILD_DIR" >> "$STUB_LOG"
case "$*" in *' -p broken'*) echo "error: broken crate"; exit 1 ;; esac
if grep -rq HANG src; then sleep 30; fi
if grep -rq STUBBORN src; then
	trap '' TERM
	sleep 30 &
	echo $! > "$STUB_LOG.sleep"
	wait
fi
if grep -rq NOBUILD src; then
	echo "error[E0425]: cannot find value \`z\` in this scope"
	echo "  --> src/a.rs:2:5"
	echo "error: could not compile \`core\` (lib) due to 1 previous error"
	exit 101
fi
if grep -rq LONGBUILD src; then
	echo "error[E0308]: mismatched types: $(awk 'BEGIN { while (n++ < 300) printf "y" }')"
	echo "  --> src/a.rs:2:5"
	echo "error: could not compile \`core\` (lib) due to 1 previous error"
	exit 101
fi
if grep -rq NOLOCK src; then
	echo "error: the lock file needs to be updated but --locked was passed to prevent this"
	exit 101
fi
if grep -rq FAKE src; then
	echo "error: verification results:: 1 verified, 1 errors"
	echo "test result: FAILED. (a line of the compiler's note)"
	echo "error: could not compile \`core\` (lib) due to 1 previous error"
	exit 101
fi
case $1 in
verus)
	if grep -rq BROKEN_PROOF src; then
		echo "error: postcondition not satisfied"
		echo "   --> src/a.rs:1:1"
		echo "verification results:: 4 verified, 1 errors"
		exit 1
	fi
	echo "verification results:: 5 verified, 0 errors"
	;;
test)
	case "$*" in *' -- nosuch') echo "running 0 tests"; echo "test result: ok. 0 passed; 0 failed"; exit 0 ;; esac
	if grep -rq BROKEN_TEST src; then
		echo "thread 'tests::one' panicked at src/a.rs:9:5:"
		echo "test result: FAILED. 0 passed; 1 failed"
		echo "error: test failed, to rerun pass \`-p core --lib\`"
		exit 101
	fi
	echo "test result: ok. 1 passed; 0 failed"
	;;
check) ;;
*) echo "stub cargo: unexpected $*"; exit 3 ;;
esac
EOF
chmod +x "$tmp/bin/cargo"
export PATH="$tmp/bin:$PATH" STUB_LOG="$tmp/log"
mut=$tmp/make/mutants.sh
unset MUTANTS_DIR MUTANTS_THEOREMS MUTANTS_JOBS MUTANTS_SHARD MUTANTS_SHARDS MUTANTS_TIMEOUT \
	MUTANTS_KEEP MUTANTS_CARGO_FLAGS VERUS_CARGO_FLAGS VERUS_FLAGS VERUS_THREADS \
	KANI_FLAGS KANI_ARGS KANI_MANIFEST CARGO_BUILD_BUILD_DIR 2>/dev/null || true
export MUTANTS_WORK="$tmp"

# The scratch port.
port=$tmp/port
mkdir -p "$port/src" "$port/verus/mutants" "$port/verus/theorems"
cd "$port"
cat > src/a.rs <<'EOF'
fn one() -> u32 {
    1
}
fn two() {
    let x = 2;
    let y = 2;
}
EOF
printf 'fn three() {\n\tlet s = "a\\\\b";\n}\n' > src/b.rs
mkdir -p data ci
printf abc > data/c.txt
printf '#!/bin/sh\n' > ci/check.sh
chmod +x ci/check.sh
# git archive would leave data/c.txt out; the runner's copy keeps it.
printf 'data/c.txt export-ignore\n' > .gitattributes
cat > Makefile <<'EOF'
both:
	! { grep -q PART_ONE src/a.rs && grep -q PART_TWO src/a.rs; }
drain:
	cat > /dev/null
smoke:
	mkdir smoke-output
	printf 'x\n' >> data/c.txt
nth1:
	! sed -n 5p src/a.rs | grep -q NTH
nth2:
	! sed -n 6p src/a.rs | grep -q NTH
nonl:
	[ "$$(cat data/c.txt; echo .)" != abd. ]
modes:
	test -x ci/check.sh
	chmod a-x ci/check.sh
prepare:
	touch prepared
unprepared:
	test ! -e prepared
prepare-target:
	mkdir -p "$$CARGO_TARGET_DIR" && touch "$$CARGO_TARGET_DIR/prepared"
unprepared-target:
	test ! -e "$$CARGO_TARGET_DIR/prepared"
relink:
	[ "$$(readlink data/lnk)" = c.txt ]
	ln -sfn ../Makefile data/lnk
selfkill:
	! grep -q SELFKILL src/a.rs || kill -KILL $$PPID
markkill:
	if grep -q MARKKILL src/a.rs; then mkdir -p "$$CARGO_TARGET_DIR" && touch "$$CARGO_TARGET_DIR/mk"; exit 1; fi
passkill:
	test ! -e "$$CARGO_TARGET_DIR/mk" || kill -KILL $$PPID
killafter:
	if grep -q KILLAFTER src/a.rs; then mkdir -p "$$CARGO_TARGET_DIR" && touch "$$CARGO_TARGET_DIR/ka"; exit 1; fi
	test ! -e "$$CARGO_TARGET_DIR/ka" || kill -KILL $$PPID
swapdir:
	test -f fixtures/input.txt
	mv fixtures fixtures.gone && ln -s "$$SWAP_TO" fixtures
pend:
	mkdir -p "$$CARGO_TARGET_DIR" && touch "$$CARGO_TARGET_DIR/pending"
consume:
	if [ -e "$$CARGO_TARGET_DIR/pending" ]; then mv "$$CARGO_TARGET_DIR/pending" "$$CARGO_TARGET_DIR/consumed"; exit 1; fi
markfail:
	if grep -q MARKFAIL src/a.rs; then mkdir -p "$$CARGO_TARGET_DIR" && touch "$$CARGO_TARGET_DIR/prepared"; exit 1; fi
toggle:
	if [ -e "$$CARGO_TARGET_DIR/toggled" ]; then mv "$$CARGO_TARGET_DIR/toggled" "$$CARGO_TARGET_DIR/untoggled"; exit 1; fi
	mkdir -p "$$CARGO_TARGET_DIR" && touch "$$CARGO_TARGET_DIR/toggled"
sticky:
	if grep -q STICKY src/a.rs; then mkdir -p "$$CARGO_TARGET_DIR" && touch "$$CARGO_TARGET_DIR/stuck"; exit 1; fi
	test ! -e "$$CARGO_TARGET_DIR/stuck"
leave:
	mkdir -p "$$CARGO_TARGET_DIR" && touch "$$CARGO_TARGET_DIR/left"
needleft:
	if [ ! -e "$$CARGO_TARGET_DIR/left" ]; then mkdir -p "$$CARGO_TARGET_DIR" && touch "$$CARGO_TARGET_DIR/left"; exit 1; fi
nestswap:
	test -f nest/cache
	mv nest nest.gone && mkdir nest && ln -s ../Makefile nest/cache
hardlink:
	[ "$$(cat data/h.txt)" = h ]
	cmp -s "$$HARD_SAME" "$$HARD_ORIG"
	ln -f "$$HARD_TO" data/h.txt
	ln -f "$$HARD_SAME" src/a.rs
EOF
theorem() { # ID MUTANT...: a theorem file whose Mutants section names them
	f=verus/theorems/$1.md
	shift
	{
		printf '# Theorem\n\n## Statement\n\nm0 is not a mutant here.\n\n## Mutants\n\n| mutant | result |\n|---|---|\n'
		for m in "$@"; do printf '| %s: a change | refused |\n' "$m"; done
		printf '\n## Checks\n\nlate is not in the section.\n'
	} > "$f"
}
row() { # LIST MUTANT FILE FROM TO KILL [PASS]
	l=verus/mutants/$1.tsv
	shift
	if [ $# -eq 6 ]; then
		printf '%s\t%s\t%s\t%s\t%s\t%s\n' "$1" "$2" "$3" "$4" "$5" "$6" >> "$l"
	else
		printf '%s\t%s\t%s\t%s\t%s\n' "$1" "$2" "$3" "$4" "$5" >> "$l"
	fi
}

# GOOD: every mutant killed or equivalent.
printf '# the good list\n\n' > verus/mutants/GOOD.tsv
theorem GOOD g1 g2 g3 g4 g5 g6 g7 g8 g9
row GOOD g1 src/a.rs '    1' '    1 // BROKEN_PROOF' 'verus core a'
row GOOD g2 src/a.rs '    1\n}' '    1 // BROKEN_TEST\n}' 'test core one' 'verus core a'
row GOOD g3 src/a.rs 'fn one' 'fn one /* BROKEN_KANI */' 'kani core check_one'
row GOOD g4 src/a.rs 'let y' 'let y = NOBUILD; let w' 'build core'
row GOOD g5 src/a.rs 'fn one' 'fn one /* PART_ONE */' 'make both'
row GOOD g5 src/a.rs 'fn two' 'fn two /* PART_TWO */' ''
row GOOD g6 'src/a.rs#2/2' '2;' '2; // BROKEN_PROOF' 'verus core a'
row GOOD g7 src/a.rs 'let x' 'let _x' 'equivalent: the name is unused' 'test core; verus core a'
row GOOD g8 src/b.rs '\tlet s = "a\\\\b";' '\tlet s = "a\\\\b"; // BROKEN_TEST' 'test core'
row GOOD g9 'src/a.rs#1/2' '2;' '2; // BROKEN_TEST' 'test core one'
git init -q .
git config user.email t@example.com
git config user.name t
git add -A
git commit -qm one
head=$(git rev-parse HEAD)
tree=$(git rev-parse 'HEAD^{tree}')
cp -R src "$tmp/src.before"

: > "$STUB_LOG"
out=$(VERUS_CARGO_FLAGS='--features verus' VERUS_FLAGS='--rlimit 30' VERUS_THREADS=4 MUTANTS_CARGO_FLAGS='--features x' KANI_ARGS='--features q8' sh "$mut") ||
	fail "GOOD: got = exit $?, want = 0: $out"
want="mutants: at $head (tree $tree): 9 mutants of 1 lists
control: verus core a passes
control: test core one passes
control: kani core check_one passes
control: build core passes
control: make both passes
control: test core passes
control: each check passes again, run after all of them
KILLED GOOD/g1 by verus core a: error: postcondition not satisfied (src/a.rs:1:1)
KILLED GOOD/g2 by test core one: thread 'tests::one' panicked at src/a.rs:9:5:
KILLED GOOD/g3 by kani core check_one: Failed Checks: assertion failed: x == 1 (src/a.rs:2)
KILLED GOOD/g4 by build core: error[E0425]: cannot find value \`z\` in this scope (src/a.rs:2:5)
KILLED GOOD/g5 by make both: (no error line)
KILLED GOOD/g6 by verus core a: error: postcondition not satisfied (src/a.rs:1:1)
EQUIVALENT GOOD/g7: the name is unused
KILLED GOOD/g8 by test core: thread 'tests::one' panicked at src/a.rs:9:5:
KILLED GOOD/g9 by test core one: thread 'tests::one' panicked at src/a.rs:9:5:
mutants: the table (theorem, mutant, outcome):
GOOD g1 KILLED
GOOD g2 KILLED
GOOD g3 KILLED
GOOD g4 KILLED
GOOD g5 KILLED
GOOD g6 KILLED
GOOD g7 EQUIVALENT
GOOD g8 KILLED
GOOD g9 KILLED
mutants: at $head (tree $tree): 8 killed, 1 equivalent, 0 survived, 0 timeouts, 0 bad, in 1 lists"
[ "$out" = "$want" ] || fail "GOOD: got =
$out
want =
$want"
diff -r "$tmp/src.before" src > /dev/null || fail "GOOD: the port's src changed"
[ -z "$(git status --porcelain)" ] || fail "GOOD: the port's tree changed: $(git status --porcelain)"
grep -q -- '^cargo verus focus --locked -p core --features verus -- --verify-only-module a --num-threads 4 --rlimit 30 CARGO_TARGET_DIR=.*/copy1/target$' "$STUB_LOG" ||
	fail "GOOD: no verus call with the make variables' flags in $(cat "$STUB_LOG")"
grep -q -- '^cargo test --locked -p core --features x -- one CARGO_TARGET_DIR=' "$STUB_LOG" ||
	fail "GOOD: no test call with MUTANTS_CARGO_FLAGS and the filter in $(cat "$STUB_LOG")"
grep -q -- '^cargo check --locked -p core --all-targets --features x CARGO_TARGET_DIR=' "$STUB_LOG" ||
	fail "GOOD: no build call in $(cat "$STUB_LOG")"
grep -q '^kani.sh args=--features q8 KANI_CRATES=core KANI_HARNESS=check_one KANI_EXACT=yes KANI_SHARD= KANI_JOBS=$' "$STUB_LOG" ||
	fail "GOOD: no kani.sh call with KANI_ARGS, its crate and harness (exact) in $(cat "$STUB_LOG")"
for d in "$tmp"/mutants.*; do [ ! -e "$d" ] || fail "GOOD: the copies were left in $d"; done

# one NAME WANT-EXIT WANT-LINE...: runs the runner on list NAME alone and
# checks its exit and that each WANT-LINE is a line of its output.
one() {
	name=$1 code=$2
	shift 2
	set +e
	got=$(sh "$mut" "verus/mutants/$name.tsv" 2>&1)
	rc=$?
	set -e
	[ "$rc" -eq "$code" ] || fail "$name: got = exit $rc, want = $code: $got"
	for w in "$@"; do
		printf '%s\n' "$got" | grep -qxF -- "$w" || fail "$name: no line
$w
in
$got"
	done
}
commit() { git add -A && git commit -qm "$1"; }

theorem SURV s1
row SURV s1 src/a.rs '    1' '    1 // harmless' 'verus core a'
theorem HANG h1
row HANG h1 src/a.rs '    1' '    1 // HANG' 'test core'
theorem STALE st1 st2 st3
row STALE st1 src/a.rs 'not there' 'x' 'test core'
row STALE st2 src/a.rs '2;' 'x' 'test core'
row STALE st3 'src/a.rs#1/3' '2;' 'x' 'test core'
theorem SAME n1
row SAME n1 src/a.rs 'fn one' 'fn one' 'test core'
theorem NOBUILD nb1
row NOBUILD nb1 src/a.rs '    1' '    NOBUILD' 'verus core a'
theorem PASSREF p1
row PASSREF p1 src/a.rs '    1' '    1 // BROKEN_PROOF' 'test core' 'verus core a'
theorem EQKILL e1
row EQKILL e1 src/a.rs '    1' '    1 // BROKEN_TEST' 'equivalent: nothing reads it' 'test core'
theorem UNKNOWN u1 u2 u3
row UNKNOWN u1 src/a.rs '    1' '    2' 'prove core'
row UNKNOWN u2 src/a.rs '    1' '    2' 'verus'
row UNKNOWN u3 src/a.rs '    1' '    2' 'test core' 'verus core a; miri core'
theorem EQNOPASS q1
row EQNOPASS q1 src/a.rs 'let x' 'let _x' 'equivalent: the name is unused'
theorem VNOMOD v1
row VNOMOD v1 src/a.rs '    1' '    1 // BROKEN_PROOF' 'verus core'
theorem NOTINTHM m1
row NOTINTHM m1 src/a.rs '    1' '    1 // BROKEN_TEST' 'test core'
row NOTINTHM late src/a.rs '    1' '    1 // BROKEN_TEST' 'test core'
row NOTHM x1 src/a.rs '    1' '    1 // BROKEN_TEST' 'test core'
theorem APART a1 a2
row APART a1 src/a.rs 'fn one' 'fn one /* BROKEN_TEST */' 'test core'
row APART a2 src/a.rs 'fn two' 'fn two /* BROKEN_TEST */' 'test core'
row APART a1 src/a.rs 'let x' 'let _x' ''
theorem LATER l1
row LATER l1 src/a.rs 'fn one' 'fn one /* BROKEN_TEST */' 'test core'
row LATER l1 src/a.rs 'fn two' 'fn two /* x */' 'test core'
theorem FORM f1 f2 f3 f4 f5 f6 f7 f8 f9 f10 f11 f12
printf 'f1\tsrc/a.rs\tfn one\n' >> verus/mutants/FORM.tsv
row FORM f2 'src/a.rs#3/2' '2;' 'x' 'test core'
row FORM f3 'src/a.rs#1/1' 'fn one' 'x' 'test core'
row FORM f4 'src/a.rs#01/2' '2;' 'x' 'test core'
row FORM f5 'src/a.rs#1/2' '2;' 'x' 'equivalent: no' 'test core'
row FORM f6 '../a.rs' 'fn one' 'x' 'test core'
row FORM f7 src/a.rs '' 'x' 'test core'
row FORM f8 src/a.rs 'fn one' 'x' 'equivalent:'
row FORM 'f 9' src/a.rs 'fn one' 'x' 'test core'
row FORM f10 'src//a.rs' 'fn one' 'x' 'test core'
row FORM f11 'src/a.rs/' 'fn one' 'x' 'test core'
row FORM f12 './src/a.rs' 'fn one' 'x' 'test core'
theorem NOFILE nf1
row NOFILE nf1 src/none.rs 'fn one' 'x' 'test core'
theorem EMPTY
printf '# nothing\n' > verus/mutants/EMPTY.tsv
theorem TRAIL t1
row TRAIL t1 src/a.rs '    1' '    1 // BROKEN_TEST' 'test core'
printf '\tsrc/a.rs\tfn two\tx\ttest core\n' >> verus/mutants/TRAIL.tsv
theorem CANCEL c1
row CANCEL c1 src/a.rs 'fn one' 'fn uno' 'test core'
row CANCEL c1 src/a.rs 'fn uno' 'fn one' ''
theorem NONL n1 n2 n3
row NONL n1 data/c.txt 'abc\n' 'x' 'test core'
row NONL n2 data/c.txt 'abc' 'abc' 'test core'
row NONL n3 data/c.txt 'abc' 'abd' 'test core'
theorem NONL2 nl1
row NONL2 nl1 data/c.txt 'abc' 'abd' 'make nonl'
theorem NTH n1 n2
row NTH n1 'src/a.rs#1/2' '2;' '2; // NTH' 'make nth1'
row NTH n2 'src/a.rs#2/2' '2;' '2; // NTH' 'make nth2'
theorem SMOKE sm1 sm2
row SMOKE sm1 src/a.rs 'fn one' 'fn one /* harmless */' 'make smoke'
row SMOKE sm2 src/a.rs 'fn two' 'fn two /* harmless */' 'make smoke'
printf '# Theorem\n\n## Mutants\n\nThe test refuses d1, and so is d2.\n' > verus/theorems/DOT.md
row DOT d1 src/a.rs 'fn one' 'fn one /* BROKEN_TEST */' 'test core'
row DOT d2 src/a.rs 'fn two' 'fn two /* BROKEN_TEST */' 'test core'
row VCRATE v1 src/a.rs '    1' '    1 // BROKEN_PROOF' 'verus extra a'
row VCRATE v2 src/a.rs '    1' '    1 // BROKEN_PROOF' 'verus core a'
row VCRATE v3 src/a.rs 'fn one' 'fn one /* BROKEN_TEST */' 'test core' 'verus extra'
row VCRATE v4 src/a.rs '    1' '    1 // BROKEN_PROOF' ' verus  extra a'
theorem VCRATE v1 v2 v3 v4
theorem MODES x1 x2
row MODES x1 src/a.rs 'fn one' 'fn one /* harmless */' 'make modes'
row MODES x2 src/a.rs 'fn two' 'fn two /* harmless */' 'make modes'
theorem ORDER o1
row ORDER o1 src/a.rs 'fn one' 'fn one /* harmless */' 'make unprepared' 'make prepare'
theorem ZERO z1
row ZERO z1 src/a.rs 'let x' 'let _x' 'equivalent: the name is unused' 'test core nosuch'
theorem FAKE fk1 fk2 fk3 fk4
row FAKE fk1 src/a.rs '    1' '    1 // FAKE' 'verus core a'
row FAKE fk2 src/a.rs '    1' '    1 // FAKE' 'test core'
row FAKE fk3 src/a.rs '    1' '    1 // FAKE' 'kani core check_one'
row FAKE fk4 src/a.rs '    1' '    1 // FAKE' 'build core'
theorem NOLOCK nl1
row NOLOCK nl1 src/a.rs '    1' '    1 // NOLOCK' 'build core'
theorem EQLIST q1 q2
row EQLIST q1 src/a.rs 'let x' 'let _x' 'equivalent: the name is unused'
row EQLIST q2 src/a.rs 'fn two' 'fn two /* BROKEN_TEST */' 'test core'
theorem EQNOKILL e1 e2
row EQNOKILL e1 src/a.rs '    1' '    1 // BROKEN_TEST' 'equivalent: nothing reads it'
row EQNOKILL e2 src/a.rs 'fn two' 'fn two /* BROKEN_TEST */' 'test core'
theorem TSTATE ts1
row TSTATE ts1 src/a.rs 'fn one' 'fn one /* harmless */' 'make unprepared-target' 'make prepare-target'
theorem LINK lk1 lk2
row LINK lk1 src/a.rs 'fn one' 'fn one /* harmless */' 'make relink'
row LINK lk2 src/a.rs 'fn two' 'fn two /* harmless */' 'make relink'
ln -s c.txt data/lnk
# A tracked link out of the port, and a file git ignores (data/, which
# the src the cases compare leaves out).
printf 'fn out() {}\n' > "$tmp/outside.rs"
ln -s "$tmp/outside.rs" data/out.rs
printf 'data/gen.rs\n' >> .git/info/exclude
printf 'fn gen() {}\n' > data/gen.rs
theorem OUTLINK ol1
row OUTLINK ol1 data/out.rs 'fn out' 'fn out /* BROKEN_TEST */' 'test core'
theorem UNTRACKED un1
row UNTRACKED un1 data/gen.rs 'fn gen' 'fn gen /* BROKEN_TEST */' 'test core'
theorem EQSEP es1
row EQSEP es1 src/a.rs 'let x' 'let _x' 'equivalent: nothing reads it' ' ; '
theorem STUBBORN sb1
row STUBBORN sb1 src/a.rs '    1' '    1 // STUBBORN' 'test core'
theorem SIGNAL sg1
row SIGNAL sg1 src/a.rs 'fn one' 'fn one /* SELFKILL */' 'make selfkill'
theorem SIGPASS spa1
row SIGPASS spa1 src/a.rs 'fn one' 'fn one /* SELFKILL */' 'verus core a' 'make selfkill'
theorem SIGREPLAY srp1
row SIGREPLAY srp1 src/a.rs 'fn one' 'fn one /* MARKKILL */' 'make markkill' 'make passkill'
theorem SIGAGAIN sag1
row SIGAGAIN sag1 src/a.rs 'fn one' 'fn one /* KILLAFTER */' 'make killafter'
mkdir fixtures
printf 'input\n' > fixtures/input.txt
theorem SWAP sw1 sw2
row SWAP sw1 src/a.rs 'fn one' 'fn one /* harmless */' 'make swapdir'
row SWAP sw2 src/a.rs 'fn two' 'fn two /* harmless */' 'make swapdir'
theorem CONSUME cs1
row CONSUME cs1 src/a.rs 'fn one' 'fn one /* harmless */' 'make consume' 'make pend'
theorem MARKFAIL mf1
row MARKFAIL mf1 src/a.rs 'fn one' 'fn one /* MARKFAIL */' 'make markfail' 'make unprepared-target'
theorem TOGGLE tg1
row TOGGLE tg1 src/a.rs 'fn one' 'fn one /* harmless */' 'make toggle'
theorem STICKY sk1
row STICKY sk1 src/a.rs 'fn one' 'fn one /* STICKY */' 'make sticky'
theorem KTIME kt1
row KTIME kt1 src/a.rs 'fn one' 'fn one /* KANI_TIMEOUT */' 'kani core check_one'
theorem KOOM ko1 ko2
row KOOM ko1 src/a.rs 'fn one' 'fn one /* KANI_OOM */' 'kani core check_one'
row KOOM ko2 src/a.rs 'fn two' 'fn two /* KANI_CBMC6 */' 'kani core check_one'
theorem KEXTRA ke1 ke2
row KEXTRA ke1 src/a.rs 'fn one' 'fn one /* KANI_EXTRA BROKEN_KANI */' 'kani core check_one'
row KEXTRA ke2 src/a.rs 'fn two' 'fn two /* KANI_EXTRA */' 'make both' 'kani core check_one'
theorem KTWICE kw1
row KTWICE kw1 src/a.rs 'fn one' 'fn one /* KANI_TWICE BROKEN_KANI */' 'kani core check_one'
theorem KLONG kl1 kl2
row KLONG kl1 src/a.rs 'fn one' 'fn one /* LONGKANI */' 'kani core check_one'
row KLONG kl2 src/a.rs 'let y' 'let y = LONGBUILD; let w' 'build core'
theorem KPAT kp1
row KPAT kp1 src/a.rs 'fn one' 'fn one /* KANI_FAILPAT */' 'kani core check_one'
theorem JOBSTATE js1 js2
row JOBSTATE js1 src/a.rs 'fn one' 'fn one /* harmless */' 'equivalent: a comment' 'make leave'
row JOBSTATE js2 src/a.rs 'fn two' 'fn two /* harmless */' 'make needleft'
mkdir "$tmp/nestout"
printf 'keep\n' > "$tmp/nestout/cache"
ln -s "$tmp/nestout" nest
theorem NEST ne1 ne2
row NEST ne1 src/a.rs 'fn one' 'fn one /* harmless */' 'make nestswap'
row NEST ne2 src/a.rs 'fn two' 'fn two /* harmless */' 'make nestswap'
printf 'h\n' > data/h.txt
theorem HARD hl1 hl2
row HARD hl1 src/a.rs 'fn one' 'fn one /* harmless */' 'make hardlink'
row HARD hl2 src/a.rs 'fn two' 'fn two /* harmless */' 'make hardlink'
commit two
head=$(git rev-parse HEAD)
tree=$(git rev-parse 'HEAD^{tree}')

one SURV 1 'SURVIVED SURV/s1 by verus core a: it passed' 'SURV s1 SURVIVED' \
	"mutants: at $head (tree $tree): 0 killed, 0 equivalent, 1 survived, 0 timeouts, 0 bad, in 1 lists"
# A check that ends under its limit is no timeout, whatever a clock says
# meanwhile: here date moves 100 s at each call, so a runner that timed
# the check by date, in whole seconds, would call it one (a check from
# 100.9 s to 101.1 s under MUTANTS_TIMEOUT=1 did). The runner does not
# wait for the watcher's limit either.
mkdir "$tmp/clock"
# shellcheck disable=SC2016  # the stub's own script
printf '#!/bin/sh\nn=$(cat "%s/clock/n" 2> /dev/null || echo 100)\necho $((n + 100)) > "%s/clock/n"\necho "$n"\n' "$tmp" "$tmp" > "$tmp/clock/date"
chmod +x "$tmp/clock/date"
t0=$(date +%s)
path=$PATH
PATH="$tmp/clock:$PATH"
export MUTANTS_TIMEOUT=5
one SURV 1 'SURVIVED SURV/s1 by verus core a: it passed' 'SURV s1 SURVIVED' \
	"mutants: at $head (tree $tree): 0 killed, 0 equivalent, 1 survived, 0 timeouts, 0 bad, in 1 lists"
PATH=$path
[ $(($(date +%s) - t0)) -lt 5 ] || fail "SURV under MUTANTS_TIMEOUT=5: the run waited for the watcher's limit"
# A check that ends before its watcher has made its session (here a
# setsid that waits 3 s before it runs the watcher): the watcher has no
# group yet, and the runner still does not wait out its limit and the
# 5 s after it (the mutant's run; the control's has no limit).
mkdir "$tmp/slowsetsid"
real_setsid=$(command -v setsid)
# shellcheck disable=SC2016  # the stub's own script
printf '#!/bin/sh\ncase "$*" in *late.*) sleep 3 ;; esac\nexec %s "$@"\n' "$real_setsid" > "$tmp/slowsetsid/setsid"
chmod +x "$tmp/slowsetsid/setsid"
t0=$(date +%s)
PATH="$tmp/slowsetsid:$PATH"
export MUTANTS_TIMEOUT=20
one SURV 1 'SURVIVED SURV/s1 by verus core a: it passed' 'SURV s1 SURVIVED'
PATH=$path
[ $(($(date +%s) - t0)) -lt 15 ] || fail "SURV with a watcher that makes its session late: the run waited for the watcher's limit ($(($(date +%s) - t0)) s)"
export MUTANTS_TIMEOUT=1
one HANG 1 'TIMEOUT HANG/h1 by test core: no answer in 1 s' 'HANG h1 TIMEOUT'
# The shell's report of a check a signal ended stays out of the output.
! printf '%s\n' "$got" | grep -Eq '^(Terminated|Killed)' || fail "HANG: the shell's report of the signal is in the output: $got"
# A check that ignores TERM, with a child that ignores it too: both are
# killed at the limit, and the runner does not wait for them.
one STUBBORN 1 'TIMEOUT STUBBORN/sb1 by test core: no answer in 1 s' 'STUBBORN sb1 TIMEOUT'
! printf '%s\n' "$got" | grep -Eq '^(Terminated|Killed)' || fail "STUBBORN: the shell's report of the signal is in the output: $got"
sp=$(cat "$STUB_LOG.sleep")
i=0
while kill -0 "$sp" 2> /dev/null && [ "$(cut -d ' ' -f 3 "/proc/$sp/stat" 2> /dev/null)" != Z ]; do
	i=$((i + 1))
	[ "$i" -le 20 ] || fail "STUBBORN: the check's child $sp still runs after the run"
	sleep 0.1
done
unset MUTANTS_TIMEOUT
# A make check that a signal ends (KILL, here sent to make by its
# recipe) is no kill: make refuses in its kind's way by any other status.
# The BAD line says that it did not finish, and gives no build hint: a
# PASS check too, and one that a signal ends when it runs again on the
# unmutated copy to confirm a kill (a PASS check, then the KILL check;
# each reads the marker the KILL check left as it refused the mutant).
sig='error: mutants: a signal ended the check (status 137), not its limit'
one SIGNAL 1 "BAD verus/mutants/SIGNAL.tsv:1 SIGNAL/sg1: make selfkill did not finish: $sig"
one SIGPASS 1 "BAD verus/mutants/SIGPASS.tsv:1 SIGPASS/spa1: make selfkill did not finish: $sig"
one SIGREPLAY 1 "BAD verus/mutants/SIGREPLAY.tsv:1 SIGREPLAY/srp1: make markkill refused the mutant; run again before it on the unmutated copy, make passkill did not finish ($sig): the kill is not confirmed"
one SIGAGAIN 1 "BAD verus/mutants/SIGAGAIN.tsv:1 SIGAGAIN/sag1: make killafter refused the mutant, then did not finish on the unmutated copy ($sig): the kill is not confirmed"
# A check that replaces a tracked directory with a link out of the copy
# (the control run's too): the link goes before anything is restored,
# so nothing is written through it, and the next check sees the
# directory again.
mkdir "$tmp/swapto"
chmod 700 "$tmp/swapto"
export SWAP_TO="$tmp/swapto"
one SWAP 1 'SURVIVED SWAP/sw1 by make swapdir: it passed' 'SURVIVED SWAP/sw2 by make swapdir: it passed'
unset SWAP_TO
[ -z "$(ls -A "$tmp/swapto")" ] || fail "SWAP: the runner wrote through the link: $(ls -A "$tmp/swapto")"
[ "$(stat -c %a "$tmp/swapto")" = 700 ] || fail "SWAP: the runner changed the mode of the link's target: $(stat -c %a "$tmp/swapto")"
# A check that replaces a tracked link out of the copy with a directory
# that holds a link of a name the link's target holds too: the link
# comes back, and nothing below it is deleted, since that is the
# target's.
one NEST 1 'SURVIVED NEST/ne1 by make nestswap: it passed' 'SURVIVED NEST/ne2 by make nestswap: it passed'
[ "$(cat "$tmp/nestout/cache" 2> /dev/null)" = keep ] || fail "NEST: the runner deleted or changed a file below the link's target"
# A check that replaces tracked files with hard links to files out of
# the copy, one of them the same text: the links go before anything is
# restored, so neither the restore nor the next mutant writes through
# them.
printf 'outside\n' > "$tmp/hardto"
cp src/a.rs "$tmp/hardsame"
cp src/a.rs "$tmp/hardorig"
export HARD_TO="$tmp/hardto" HARD_SAME="$tmp/hardsame" HARD_ORIG="$tmp/hardorig"
one HARD 1 'SURVIVED HARD/hl1 by make hardlink: it passed' 'SURVIVED HARD/hl2 by make hardlink: it passed'
unset HARD_TO HARD_SAME HARD_ORIG
[ "$(cat "$tmp/hardto")" = outside ] || fail "HARD: the runner wrote through a hard link: $(cat "$tmp/hardto")"
cmp -s "$tmp/hardsame" "$tmp/hardorig" || fail "HARD: the runner wrote a mutant through a hard link"
one STALE 1 'BAD verus/mutants/STALE.tsv:1 STALE/st1: (verus/mutants/STALE.tsv:1) FROM occurs 0 times in src/a.rs, want once: not there' \
	'BAD verus/mutants/STALE.tsv:2 STALE/st2: (verus/mutants/STALE.tsv:2) FROM occurs 2 times in src/a.rs, want once: 2;' \
	'BAD verus/mutants/STALE.tsv:3 STALE/st3: (verus/mutants/STALE.tsv:3) FROM occurs 2 times in src/a.rs, want 3: 2;' \
	"mutants: at $head (tree $tree): 0 killed, 0 equivalent, 0 survived, 0 timeouts, 3 bad, in 1 lists"
one SAME 1 'BAD verus/mutants/SAME.tsv:1 SAME/n1: (verus/mutants/SAME.tsv:1) the edit changes nothing in src/a.rs: fn one -> fn one'
# shellcheck disable=SC2016  # backquotes of the expected text
one NOBUILD 1 'BAD verus/mutants/NOBUILD.tsv:1 NOBUILD/nb1: verus core a fails before it checks anything (the mutant does not build? the kind build counts that): error[E0425]: cannot find value `z` in this scope (src/a.rs:2:5)'
one PASSREF 1 'BAD verus/mutants/PASSREF.tsv:1 PASSREF/p1: refused by verus core a, which the line says it passes: error: postcondition not satisfied (src/a.rs:1:1)'
one EQKILL 1 "BAD verus/mutants/EQKILL.tsv:1 EQKILL/e1: refused by test core, which the line says it passes: thread 'tests::one' panicked at src/a.rs:9:5:"
one UNKNOWN 1 'BAD verus/mutants/UNKNOWN.tsv:1 UNKNOWN/u1: unknown KILL: prove core' \
	'BAD verus/mutants/UNKNOWN.tsv:2 UNKNOWN/u2: unknown KILL: verus' \
	'BAD verus/mutants/UNKNOWN.tsv:3 UNKNOWN/u3: unknown PASS check: miri core'
# An equivalent mutant with no PASS runs its list's KILL checks: none
# here, so it is BAD and nothing runs. A verus check with no MODULE
# verifies the whole crate.
: > "$STUB_LOG"
one EQNOPASS 1 'BAD verus/mutants/EQNOPASS.tsv:1 EQNOPASS/q1: marked equivalent with no PASS, and its list has no KILL check to pass'
[ ! -s "$STUB_LOG" ] || fail "EQNOPASS: an equivalent mutant in a list with no KILL check ran $(cat "$STUB_LOG")"
# Here test core: its two control runs, q1, q2, and q2's kill confirmed
# on the unmutated copy.
: > "$STUB_LOG"
one EQLIST 0 'EQUIVALENT EQLIST/q1: the name is unused' "KILLED EQLIST/q2 by test core: thread 'tests::one' panicked at src/a.rs:9:5:"
[ "$(grep -c '^cargo test --locked -p core ' "$STUB_LOG")" -eq 5 ] || fail "EQLIST: got = $(cat "$STUB_LOG"), want = test core five times"
one EQNOKILL 1 "BAD verus/mutants/EQNOKILL.tsv:1 EQNOKILL/e1: marked equivalent, but refused by test core, a KILL check of its list: thread 'tests::one' panicked at src/a.rs:9:5:"
one VNOMOD 0 'KILLED VNOMOD/v1 by verus core: error: postcondition not satisfied (src/a.rs:1:1)'
grep -q '^cargo verus focus --locked -p core -- *CARGO' "$STUB_LOG" || fail "VNOMOD: got = $(cat "$STUB_LOG"), want = cargo verus focus with no --verify-only-module"
one NOTINTHM 1 'KILLED NOTINTHM/m1 by test core: thread '"'"'tests::one'"'"' panicked at src/a.rs:9:5:' \
	'BAD verus/mutants/NOTINTHM.tsv:2 NOTINTHM/late: late is not in verus/theorems/NOTINTHM.md'"'"'s "Mutants" section'
one NOTHM 1 'BAD verus/mutants/NOTHM.tsv:1 NOTHM: no theorem file verus/theorems/NOTHM.md for the list'
export MUTANTS_THEOREMS=
one NOTHM 0 "KILLED NOTHM/x1 by test core: thread 'tests::one' panicked at src/a.rs:9:5:"
unset MUTANTS_THEOREMS
one APART 1 'BAD verus/mutants/APART.tsv:3 APART/a1: the lines of a mutant come together: a1 began before'
one LATER 1 'BAD verus/mutants/LATER.tsv:2 LATER/l1: a later line of mutant l1 leaves KILL and PASS empty'
# shellcheck disable=SC2016  # backquotes of the expected text
one FORM 1 'BAD verus/mutants/FORM.tsv:1 FORM/f1: want MUTANT<TAB>FILE<TAB>FROM<TAB>TO<TAB>KILL[<TAB>PASS], got 3 fields' \
	'BAD verus/mutants/FORM.tsv:2 FORM/f2: want FILE#N/M, the Nth of M occurrences (1 <= N <= M, M >= 2; a FROM that occurs once takes FILE alone): src/a.rs#3/2' \
	'BAD verus/mutants/FORM.tsv:3 FORM/f3: want FILE#N/M, the Nth of M occurrences (1 <= N <= M, M >= 2; a FROM that occurs once takes FILE alone): src/a.rs#1/1' \
	'BAD verus/mutants/FORM.tsv:4 FORM/f4: want FILE#N/M, the Nth of M occurrences (1 <= N <= M, M >= 2; a FROM that occurs once takes FILE alone): src/a.rs#01/2' \
	'BAD verus/mutants/FORM.tsv:5 FORM/f5: a mutant marked equivalent names one place: widen FROM until it occurs once and write FILE alone: src/a.rs#1/2' \
	'BAD verus/mutants/FORM.tsv:6 FORM/f6: FILE is a path from the root as git prints it, with no . or .. part, no // and no / at either end: ../a.rs' \
	'BAD verus/mutants/FORM.tsv:7 FORM/f7: FROM is empty' \
	'BAD verus/mutants/FORM.tsv:8 FORM/f8: a mutant marked equivalent gives the reason: `equivalent: REASON`' \
	'BAD verus/mutants/FORM.tsv:9 FORM/f 9: MUTANT is letters, digits, _, . and -: f 9' \
	'BAD verus/mutants/FORM.tsv:10 FORM/f10: FILE is a path from the root as git prints it, with no . or .. part, no // and no / at either end: src//a.rs' \
	'BAD verus/mutants/FORM.tsv:11 FORM/f11: FILE is a path from the root as git prints it, with no . or .. part, no // and no / at either end: src/a.rs/' \
	'BAD verus/mutants/FORM.tsv:12 FORM/f12: FILE is a path from the root as git prints it, with no . or .. part, no // and no / at either end: ./src/a.rs' \
	"mutants: at $head (tree $tree): 0 killed, 0 equivalent, 0 survived, 0 timeouts, 12 bad, in 1 lists"
one NOFILE 1 'BAD verus/mutants/NOFILE.tsv:1 NOFILE/nf1: no file src/none.rs'
one EMPTY 1 'BAD verus/mutants/EMPTY.tsv:1 EMPTY: no mutant in the list'
one TRAIL 1 "KILLED TRAIL/t1 by test core: thread 'tests::one' panicked at src/a.rs:9:5:" \
	'BAD verus/mutants/TRAIL.tsv:2 TRAIL/: MUTANT is letters, digits, _, . and -: '
one CANCEL 1 "BAD verus/mutants/CANCEL.tsv:1 CANCEL/c1: (verus/mutants/CANCEL.tsv:1) the mutant's edits together leave src/a.rs as it was"
one NONL2 0 'KILLED NONL2/nl1 by make nonl: (no error line)'
one NTH 0 'KILLED NTH/n1 by make nth1: (no error line)' 'KILLED NTH/n2 by make nth2: (no error line)'
one SMOKE 1 'SURVIVED SMOKE/sm1 by make smoke: it passed' 'SURVIVED SMOKE/sm2 by make smoke: it passed'
one DOT 0 "KILLED DOT/d2 by test core: thread 'tests::one' panicked at src/a.rs:9:5:"
export VERUS_CRATES='core  other'
one VCRATE 1 'BAD verus/mutants/VCRATE.tsv:1 VCRATE/v1: KILL verus extra a: extra is not in VERUS_CRATES (core other), which make verus checks' \
	'KILLED VCRATE/v2 by verus core a: error: postcondition not satisfied (src/a.rs:1:1)' \
	'BAD verus/mutants/VCRATE.tsv:3 VCRATE/v3: PASS check verus extra: extra is not in VERUS_CRATES (core other), which make verus checks' \
	'BAD verus/mutants/VCRATE.tsv:4 VCRATE/v4: KILL  verus  extra a: extra is not in VERUS_CRATES (core other), which make verus checks'
# A check that takes away a file's run bit does not reach the next
# mutant; a PASS check's files do not reach the KILL check; a test check
# whose filter matches no test is no pass.
one MODES 1 'SURVIVED MODES/x1 by make modes: it passed' 'SURVIVED MODES/x2 by make modes: it passed'
one ORDER 1 'SURVIVED ORDER/o1 by make unprepared: it passed'
one ZERO 2 'mutants: test core nosuch runs no test on the unmutated copy (its filter matches none?)'
# A file a PASS check leaves in CARGO_TARGET_DIR, outside the copy, makes
# the KILL check refuse the unmutated copy: the control's second round,
# each check again after all of them ran, finds it before any mutant.
again='passes on the unmutated copy, but run there again, after each check ran once, it fails: (no error line): a check gives one answer on one tree, else a kill it confirms may not be the mutant'"'"'s (state it or another check keeps outside the copy?)'
one TSTATE 2 'control: make unprepared-target passes' 'control: make prepare-target passes' "mutants: make unprepared-target $again"
# A KILL check that refuses the state a PASS check left, and uses it up:
# the same, though it would pass the unmutated copy a third time.
one CONSUME 2 "mutants: make consume $again"
# A check that leaves a file in CARGO_TARGET_DIR as it passes, and
# refuses and takes it away when it finds it: after its control run it
# would refuse a mutant it never read, and pass the confirmation right
# after; its second control run refuses.
one TOGGLE 2 'control: make toggle passes' "mutants: make toggle $again"
! printf '%s\n' "$got" | grep -q '^KILLED' || fail "TOGGLE: a mutant was killed: $got"
# A KILL check that refuses the mutant and leaves state outside the copy
# that makes it refuse the unmutated copy too: no kill.
one STICKY 1 'BAD verus/mutants/STICKY.tsv:1 STICKY/sk1: make sticky refused the mutant, and refuses the unmutated copy too, run again as the mutant ran (state it keeps outside the copy?): (no error line)'
# A kani check whose harness ran out of Kani's own time (its
# --harness-timeout): Kani prints VERIFICATION:- FAILED, and it is a
# timeout, not a kill; on the unmutated copy it stops the run.
one KTIME 1 "TIMEOUT KTIME/kt1 by kani core check_one: no answer within Kani's own harness timeout (CBMC timed out)"
set +e
got=$(STUB_KANI_END=timeout sh "$mut" verus/mutants/KTIME.tsv 2>&1)
rc=$?
set -e
[ "$rc" -eq 2 ] || fail "KTIME, control: got = exit $rc, want = 2: $got"
printf '%s\n' "$got" | grep -qxF "mutants: kani core check_one gives no answer within Kani's own harness timeout (CBMC timed out) on the unmutated copy" ||
	fail "KTIME, control: no line for Kani's timeout on the unmutated copy: $got"
# CBMC out of memory, or failed: no verdict on the harness, no kill.
one KOOM 1 'BAD verus/mutants/KOOM.tsv:1 KOOM/ko1: kani core check_one did not finish: error: mutants: CBMC ran out of memory, as Kani reports: no verdict' \
	'BAD verus/mutants/KOOM.tsv:2 KOOM/ko2: kani core check_one did not finish: error: mutants: CBMC failed with status 6, as Kani reports: no verdict'
# Kani's lines after `Thread N: ` (harnesses side by side) name the
# harness as well.
set +e
got=$(STUB_KANI_THREAD=1 sh "$mut" verus/mutants/KTIME.tsv 2>&1)
rc=$?
set -e
[ "$rc" -eq 1 ] || fail "KTIME, threads: got = exit $rc, want = 1: $got"
printf '%s\n' "$got" | grep -qxF "TIMEOUT KTIME/kt1 by kani core check_one: no answer within Kani's own harness timeout (CBMC timed out)" ||
	fail "KTIME, threads: no TIMEOUT line: $got"
# A kani check that checks another harness beside its own (a filter in
# a Cargo.toml's kani flags) answers for neither: as a KILL check its
# failure is no kill, as a PASS check its pass no pass, and on the
# unmutated copy it stops the run; one that checks its harness twice
# (in two crates), or prints no line that it checked it (--quiet), stops
# it too.
# shellcheck disable=SC2016  # the backquotes are Kani's, not a command
extra='checked another harness too, `Checking harness smoke::check_extra...` (a filter in a Cargo.toml'"'"'s kani flags?), so its answer is not check_one'"'"'s alone'
one KEXTRA 1 "BAD verus/mutants/KEXTRA.tsv:1 KEXTRA/ke1: kani core check_one $extra" \
	"BAD verus/mutants/KEXTRA.tsv:2 KEXTRA/ke2: kani core check_one $extra"
! printf '%s\n' "$got" | grep -q '^KILLED' || fail "KEXTRA: a mutant was killed: $got"
twice='checked check_one 2 times (a package selection in a Cargo.toml'"'"'s kani flags?), so its answer is not one crate'"'"'s check_one alone'
one KTWICE 1 "BAD verus/mutants/KTWICE.tsv:1 KTWICE/kw1: kani core check_one $twice"
got=$(STUB_KANI_THREAD=1 sh "$mut" verus/mutants/KTWICE.tsv 2>&1) && fail "KTWICE, threads: exit 0: $got"
printf '%s\n' "$got" | grep -qxF "BAD verus/mutants/KTWICE.tsv:1 KTWICE/kw1: kani core check_one $twice" ||
	fail "KTWICE, threads: no BAD line: $got"
for end in extra quiet twice; do
	set +e
	got=$(STUB_KANI_END=$end sh "$mut" verus/mutants/KEXTRA.tsv 2>&1)
	rc=$?
	set -e
	[ "$rc" -eq 2 ] || fail "KEXTRA, control, $end: got = exit $rc, want = 2: $got"
	# shellcheck disable=SC2016  # the backquotes are Kani's, not a command
	case $end in
	extra) w="mutants: kani core check_one, on the unmutated copy, $extra" ;;
	twice) w="mutants: kani core check_one, on the unmutated copy, $twice" ;;
	quiet) w='mutants: kani core check_one, on the unmutated copy, printed no `Checking harness check_one...` line (--quiet or --log-file in KANI_ARGS?), so nothing says that it checked check_one' ;;
	esac
	printf '%s\n' "$got" | grep -qxF -- "$w" || fail "KEXTRA, control, $end: no line
$w
in
$got"
done
# A reason of over 240 characters is cut before the file:line Kani or
# rustc gives goes after it.
kl1=$(printf 'Failed Checks: assertion failed: %s' "$(awk 'BEGIN { while (n++ < 300) printf "x" }')" | cut -c1-240)
kl2=$(printf 'error[E0308]: mismatched types: %s' "$(awk 'BEGIN { while (n++ < 300) printf "y" }')" | cut -c1-240)
one KLONG 0 "KILLED KLONG/kl1 by kani core check_one: $kl1 (src/a.rs:2)" \
	"KILLED KLONG/kl2 by build core: $kl2 (src/a.rs:2:5)"
# A verdict before the failed check: the failed check and its file:line.
one KPAT 0 'KILLED KPAT/kp1 by kani core check_one: Failed Checks: assertion failed: x == 1 (src/a.rs:2)'
# A KILL check that passes only once a PASS check of another mutant left
# a file in CARGO_TARGET_DIR, and leaves it as it refuses: in one job it
# passes after its control run there, so the comment survives; with two
# jobs the second copy, which runs only that mutant, runs its own
# control, where it refuses, so no worker credits the comment with a kill
# its confirmation, in the state the refusal left, would pass.
one JOBSTATE 1 'EQUIVALENT JOBSTATE/js1: a comment' 'SURVIVED JOBSTATE/js2 by make needleft: it passed'
set +e
got=$(MUTANTS_JOBS=2 sh "$mut" verus/mutants/JOBSTATE.tsv 2>&1)
rc=$?
set -e
[ "$rc" -eq 2 ] || fail "JOBSTATE, two jobs: got = exit $rc, want = 2: $got"
printf '%s\n' "$got" | grep -qxF 'control: make leave passes' || fail "JOBSTATE, two jobs: no control line of the first job: $got"
printf '%s\n' "$got" | grep -qxF 'mutants: make needleft fails on the unmutated copy of job 2: (no error line)' ||
	fail "JOBSTATE, two jobs: no control failure of the second job: $got"
! printf '%s\n' "$got" | grep -q '^KILLED' || fail "JOBSTATE, two jobs: a mutant was killed: $got"
# A KILL check that leaves state outside the copy as it refuses: the
# PASS check run again before it refuses the unmutated copy, so the
# kill is not confirmed.
one MARKFAIL 1 'BAD verus/mutants/MARKFAIL.tsv:1 MARKFAIL/mf1: make markfail refused the mutant, but make unprepared-target, run again before it, refuses the unmutated copy (state a check keeps outside the copy?): (no error line)'
# A check that points a tracked link elsewhere does not reach the next
# mutant.
one LINK 1 'SURVIVED LINK/lk1 by make relink: it passed' 'SURVIVED LINK/lk2 by make relink: it passed'
[ "$(readlink data/lnk)" = c.txt ] || fail "LINK: the port's link changed"
# A FILE that is a link (here out of the port) or that git does not
# track; a PASS of separators alone.
one OUTLINK 1 'BAD verus/mutants/OUTLINK.tsv:1 OUTLINK/ol1: FILE is a symbolic link, which an edit would follow out of the copy: data/out.rs'
[ "$(cat "$tmp/outside.rs")" = 'fn out() {}' ] || fail "OUTLINK: the link's target changed: $(cat "$tmp/outside.rs")"
one UNTRACKED 1 'BAD verus/mutants/UNTRACKED.tsv:1 UNTRACKED/un1: FILE is not a file git tracks, which the run does not copy: data/gen.rs'
set +e
got=$(sh "$mut" --check verus/mutants/OUTLINK.tsv verus/mutants/UNTRACKED.tsv 2>&1)
rc=$?
set -e
want='BAD verus/mutants/OUTLINK.tsv:1 OUTLINK/ol1: FILE is a symbolic link, which an edit would follow out of the copy: data/out.rs
BAD verus/mutants/UNTRACKED.tsv:1 UNTRACKED/un1: FILE is not a file git tracks, which the run does not copy: data/gen.rs
mutants --check: 0 mutants in 2 lists, 2 bad'
[ "$rc" -eq 1 ] && [ "$got" = "$want" ] || fail "--check, a link and an untracked FILE: got = exit $rc,
$got
want = exit 1,
$want"
one EQSEP 1 'BAD verus/mutants/EQSEP.tsv:1 EQSEP/es1: PASS " ; " names no check'
unset VERUS_CRATES
one FAKE 1 'BAD verus/mutants/FAKE.tsv:1 FAKE/fk1: verus core a fails before it checks anything (the mutant does not build? the kind build counts that): error: verification results:: 1 verified, 1 errors' \
	'BAD verus/mutants/FAKE.tsv:2 FAKE/fk2: test core fails before it checks anything (the mutant does not build? the kind build counts that): error: verification results:: 1 verified, 1 errors' \
	'BAD verus/mutants/FAKE.tsv:3 FAKE/fk3: kani core check_one fails before it checks anything (the mutant does not build? the kind build counts that): error: VERIFICATION:- FAILED' \
	'KILLED FAKE/fk4 by build core: error: verification results:: 1 verified, 1 errors'
# shellcheck disable=SC2016  # backquotes of the expected text
one NOLOCK 1 'BAD verus/mutants/NOLOCK.tsv:1 NOLOCK/nl1: build core fails with no `error: could not compile` line (cargo stopped before the compiler?): error: the lock file needs to be updated but --locked was passed to prevent this'

# An index git cannot read: the files git tracks are not known, exit 2.
printf 'not an index' > "$tmp/badindex"
set +e
got=$(GIT_INDEX_FILE=$tmp/badindex sh "$mut" verus/mutants/SURV.tsv 2>&1)
rc=$?
set -e
[ "$rc" -eq 2 ] || fail "an index git cannot read: got = exit $rc, want = 2: $got"
printf '%s\n' "$got" | grep -q '^mutants: git ls-files fails, so the files git tracks are not known: ' || fail "an index git cannot read: got = $got"
# A stash that fails (here a git whose stash refuses) is no copy of the
# working tree: exit 2, not a run of HEAD.
mkdir -p "$tmp/nostash"
realgit=$(command -v git)
cat > "$tmp/nostash/git" <<EOF
#!/bin/sh
[ "\$1" != stash ] || { echo "fatal: no stash here" >&2; exit 128; }
exec "$realgit" "\$@"
EOF
chmod +x "$tmp/nostash/git"
set +e
got=$(PATH="$tmp/nostash:$PATH" sh "$mut" verus/mutants/SURV.tsv 2>&1)
rc=$?
set -e
[ "$rc" -eq 2 ] || fail "a failing stash: got = exit $rc, want = 2: $got"
printf '%s\n' "$got" | grep -qx 'mutants: git stash create fails, so the working tree cannot be copied: fatal: no stash here' || fail "a failing stash: got = $got"
# A tracked file whose time changed and whose text did not, which the
# index has not seen (git stash create alone would exit 1 on it, saying
# nothing): the run copies the tree as it does with no change.
touch -t 200101010000 src/a.rs
one SURV 1 'SURVIVED SURV/s1 by verus core a: it passed' 'SURV s1 SURVIVED'

# A check that fails on the unmutated copy stops the run.
theorem CONTROL c1
row CONTROL c1 src/a.rs '    1' '    1 // BROKEN_TEST' 'test broken'
# make drain reads stdin: the next check's control still runs.
theorem DRAIN d0 d1
row DRAIN d0 src/a.rs 'let x' 'let _x' 'equivalent: the name is unused' 'make drain'
row DRAIN d1 src/a.rs '    1' '    1 // BROKEN_TEST' 'test broken'
commit control
one CONTROL 2 'mutants: test broken fails on the unmutated copy: error: broken crate'
one DRAIN 2 'control: make drain passes' 'mutants: test broken fails on the unmutated copy: error: broken crate'

# --check: no cargo, the stale lines named, a good list passes.
: > "$STUB_LOG"
set +e
got=$(sh "$mut" --check verus/mutants/GOOD.tsv verus/mutants/STALE.tsv verus/mutants/SAME.tsv 2>&1)
rc=$?
set -e
[ "$rc" -eq 1 ] || fail "--check with stale lines: got = exit $rc, want = 1: $got"
want='BAD verus/mutants/STALE.tsv:1 STALE/st1: (verus/mutants/STALE.tsv:1) FROM occurs 0 times in src/a.rs, want once: not there
BAD verus/mutants/STALE.tsv:2 STALE/st2: (verus/mutants/STALE.tsv:2) FROM occurs 2 times in src/a.rs, want once: 2;
BAD verus/mutants/STALE.tsv:3 STALE/st3: (verus/mutants/STALE.tsv:3) FROM occurs 2 times in src/a.rs, want 3: 2;
BAD verus/mutants/SAME.tsv:1 SAME/n1: (verus/mutants/SAME.tsv:1) the edit changes nothing in src/a.rs: fn one -> fn one
mutants --check: 13 mutants in 3 lists, 4 bad'
[ "$got" = "$want" ] || fail "--check: got =
$got
want =
$want"
[ ! -s "$STUB_LOG" ] || fail "--check ran cargo or kani.sh: $(cat "$STUB_LOG")"
set +e
got=$(sh "$mut" --check verus/mutants/NONL.tsv verus/mutants/CANCEL.tsv 2>&1)
rc=$?
set -e
want='BAD verus/mutants/NONL.tsv:1 NONL/n1: (verus/mutants/NONL.tsv:1) FROM occurs 0 times in data/c.txt, want once: abc\n
BAD verus/mutants/NONL.tsv:2 NONL/n2: (verus/mutants/NONL.tsv:2) the edit changes nothing in data/c.txt: abc -> abc
BAD verus/mutants/CANCEL.tsv:1 CANCEL/c1: (verus/mutants/CANCEL.tsv:1) the mutant'"'"'s edits together leave src/a.rs as it was
mutants --check: 4 mutants in 2 lists, 3 bad'
[ "$rc" -eq 1 ] && [ "$got" = "$want" ] || fail "--check, no final newline and edits that cancel: got = exit $rc,
$got
want = exit 1,
$want"
got=$(sh "$mut" --check verus/mutants/GOOD.tsv) || fail "--check GOOD: got = exit $?, want = 0: $got"
[ "$got" = 'mutants --check: 9 mutants in 1 lists, 0 bad' ] || fail "--check GOOD: got = $got"
diff -r "$tmp/src.before" src > /dev/null || fail "--check: the port's src changed"

# --changed: only the lists whose list, theorem or FILE changed.
mkdir -p "$tmp/c" && cd "$tmp/c"
mkdir -p src verus/mutants verus/theorems
cp "$port/src/a.rs" "$port/src/b.rs" "$port/Makefile" src/ 2>/dev/null || true
mv src/Makefile .
theorem A a1
row A a1 src/a.rs '    1' '    1 // BROKEN_TEST' 'test core'
theorem B b1
row B b1 src/b.rs 'fn three' 'fn three /* BROKEN_TEST */' 'test core'
theorem C c1
row C c1 src/a.rs 'fn two' 'fn two /* BROKEN_TEST */' 'test core'
printf 'fn four() {}\n' > "src/caf$(printf '\303\251').rs"
theorem D d1
row D d1 "src/caf$(printf '\303\251').rs" 'fn four' 'fn four /* BROKEN_TEST */' 'test core'
git init -q .
git config user.email t@example.com
git config user.name t
commit base
b0=$(git rev-parse HEAD)
got=$(sh "$mut" --changed "$b0") || fail "--changed with nothing changed: got = exit $?"
[ "$got" = "mutants: at $b0: no list in verus/mutants changed since $b0, nor its theorem or its files: nothing to run" ] ||
	fail "--changed with nothing changed: got = $got"
printf '\n' >> src/b.rs
printf 'more\n' >> verus/theorems/C.md
commit change
got=$(sh "$mut" --changed "$b0") || fail "--changed: got = exit $?: $got"
printf '%s\n' "$got" | grep -q '^mutants: .*2 killed, 0 equivalent, 0 survived, 0 timeouts, 0 bad, in 2 lists$' || fail "--changed: got = $got"
printf '%s\n' "$got" | grep -qx 'B b1 KILLED' || fail "--changed: B (a FILE changed) did not run: $got"
printf '%s\n' "$got" | grep -qx 'C c1 KILLED' || fail "--changed: C (its theorem changed) did not run: $got"
printf '%s\n' "$got" | grep -q '^A ' && fail "--changed: A ran, though nothing of it changed: $got"
# A list alone changed, with MUTANTS_DIR spelled two ways.
b1=$(git rev-parse HEAD)
printf '# a comment\n' >> verus/mutants/A.tsv
commit list
for d in verus/mutants ./verus/mutants/; do
	got=$(MUTANTS_DIR=$d sh "$mut" --changed "$b1") || fail "--changed, MUTANTS_DIR=$d, a list alone: got = exit $?: $got"
	printf '%s\n' "$got" | grep -q '^mutants: .*1 killed, 0 equivalent, 0 survived, 0 timeouts, 0 bad, in 1 lists$' ||
		fail "--changed, MUTANTS_DIR=$d: got = $got, want = one list run"
	printf '%s\n' "$got" | grep -qx 'A a1 KILLED' || fail "--changed, MUTANTS_DIR=$d: A (its list changed) did not run: $got"
done
# A file whose name git quotes (core.quotePath) changed alone.
b2=$(git rev-parse HEAD)
printf '\n' >> "src/caf$(printf '\303\251').rs"
commit quoted
got=$(sh "$mut" --changed "$b2") || fail "--changed, a quoted name: got = exit $?: $got"
printf '%s\n' "$got" | grep -qx 'D d1 KILLED' || fail "--changed: D (its FILE, a name git quotes, changed) did not run: $got"
# A FILE renamed away, with rename detection on: the list runs under the
# old name, and its line is BAD.
b3=$(git rev-parse HEAD)
git config diff.renames true
git mv src/b.rs src/b2.rs
commit rename
set +e
got=$(sh "$mut" --changed "$b3" 2>&1)
rc=$?
set -e
[ "$rc" -eq 1 ] || fail "--changed, a FILE renamed away: got = exit $rc, want = 1: $got"
printf '%s\n' "$got" | grep -qxF 'BAD verus/mutants/B.tsv:1 B/b1: no file src/b.rs' ||
	fail "--changed: B (its FILE renamed away) did not run: $got"
cd "$port"

# Jobs and shards.
table() { printf '%s\n' "$1" | sed -n '/^mutants: the table/,/^mutants: at/p'; }
j1=$(sh "$mut" verus/mutants/GOOD.tsv) || fail "one job: exit $?"
j2=$(MUTANTS_JOBS=2 sh "$mut" verus/mutants/GOOD.tsv) || fail "two jobs: exit $?: $j2"
[ "$(table "$j1")" = "$(table "$j2")" ] || fail "two jobs: got = $(table "$j2"), want = $(table "$j1")"
got=$(MUTANTS_SHARDS=2 MUTANTS_SHARD=0 sh "$mut" verus/mutants/GOOD.tsv)
want='shard 1: GOOD/g1
shard 2: GOOD/g2
shard 1: GOOD/g3
shard 2: GOOD/g4
shard 1: GOOD/g5
shard 2: GOOD/g6
shard 1: GOOD/g7
shard 2: GOOD/g8
shard 1: GOOD/g9'
[ "$got" = "$want" ] || fail "shard 0: got = $got"
s1=$(MUTANTS_SHARDS=2 MUTANTS_SHARD=1 sh "$mut" verus/mutants/GOOD.tsv) || fail "shard 1: exit $?"
s2=$(MUTANTS_SHARDS=2 MUTANTS_SHARD=2 sh "$mut" verus/mutants/GOOD.tsv) || fail "shard 2: exit $?"
printf '%s\n' "$s1" | grep -q ': 4 killed, 1 equivalent, 0 survived, 0 timeouts, 0 bad, in 1 lists$' || fail "shard 1: got = $s1"
printf '%s\n' "$s2" | grep -q ': 4 killed, 0 equivalent, 0 survived, 0 timeouts, 0 bad, in 1 lists$' || fail "shard 2: got = $s2"

# Settings a check cannot take: the run stops with exit 2 before any
# check, on a line that names the setting, when a check of the kind that
# takes it runs.
cd "$port"
theorem FLAGT ft1
row FLAGT ft1 src/a.rs '    1' '    1 // BROKEN_TEST' 'test core'
theorem FLAGB fb1
row FLAGB fb1 src/a.rs 'let y' 'let y = NOBUILD; let w' 'build core'
theorem FLAGP fp1
row FLAGP fp1 src/a.rs 'let x' 'let _x' 'equivalent: the name is unused' 'test core'
theorem FLAGV fv1
row FLAGV fv1 src/a.rs '    1' '    1 // BROKEN_PROOF' 'verus core a'
theorem FLAGK fk1
row FLAGK fk1 src/a.rs 'fn one' 'fn one /* BROKEN_KANI */' 'kani core check_one'
# takesnot WHAT LIST WANT-LINE VAR=VALUE...: exit 2, WANT-LINE, no check.
takesnot() {
	what=$1 list=$2 want=$3
	shift 3
	: > "$STUB_LOG"
	set +e
	got=$(env "$@" sh "$mut" "verus/mutants/$list.tsv" 2>&1)
	rc=$?
	set -e
	[ "$rc" -eq 2 ] || fail "$what: got = exit $rc, want = 2: $got"
	printf '%s\n' "$got" | grep -qxF -- "$want" || fail "$what: no line
$want
in
$got"
	[ ! -s "$STUB_LOG" ] || fail "$what: a check ran: $(cat "$STUB_LOG")"
}
# takes WHAT LIST WANT-LINE VAR=VALUE...: the list runs, exit 0, WANT-LINE.
takes() {
	what=$1 list=$2 want=$3
	shift 3
	: > "$STUB_LOG"
	got=$(env "$@" sh "$mut" "verus/mutants/$list.tsv" 2>&1) || fail "$what: got = exit $?, want = 0: $got"
	printf '%s\n' "$got" | grep -qxF -- "$want" || fail "$what: no line
$want
in
$got"
}
pkg="a check runs the crate it names alone, and another crate's refusal would read as the mutant's"
dir="each copy builds in its own, and copies that share one read each other's builds"
out="a manifest outside the copy: the check would read the port's tree, not the mutant"
takesnot "-p in MUTANTS_CARGO_FLAGS" FLAGT "mutants: MUTANTS_CARGO_FLAGS selects packages (-p): $pkg" MUTANTS_CARGO_FLAGS='-p helper'
takesnot "--package= in MUTANTS_CARGO_FLAGS, a build check" FLAGB "mutants: MUTANTS_CARGO_FLAGS selects packages (--package=helper): $pkg" MUTANTS_CARGO_FLAGS='--features x --package=helper'
takesnot "--workspace in MUTANTS_CARGO_FLAGS" FLAGT "mutants: MUTANTS_CARGO_FLAGS selects packages (--workspace): $pkg" MUTANTS_CARGO_FLAGS='--workspace'
takesnot "--all in MUTANTS_CARGO_FLAGS" FLAGT "mutants: MUTANTS_CARGO_FLAGS selects packages (--all): $pkg" MUTANTS_CARGO_FLAGS='--all'
takesnot "--exclude in MUTANTS_CARGO_FLAGS" FLAGT "mutants: MUTANTS_CARGO_FLAGS selects packages (--exclude): $pkg" MUTANTS_CARGO_FLAGS='--exclude x'
takesnot "-p in a cluster of short flags" FLAGT "mutants: MUTANTS_CARGO_FLAGS selects packages (-vphelper): $pkg" MUTANTS_CARGO_FLAGS='-vphelper'
takesnot "-p in MUTANTS_CARGO_FLAGS, a PASS check" FLAGP "mutants: MUTANTS_CARGO_FLAGS selects packages (-p): $pkg" MUTANTS_CARGO_FLAGS='-p helper'
takesnot "--target-dir in MUTANTS_CARGO_FLAGS, two jobs" FLAGT "mutants: MUTANTS_CARGO_FLAGS sets the target directory (--target-dir): $dir" MUTANTS_CARGO_FLAGS="--target-dir $tmp/shared" MUTANTS_JOBS=2
[ ! -e "$tmp/shared" ] || fail "--target-dir in MUTANTS_CARGO_FLAGS: $tmp/shared was made"
takesnot "--target-dir= in MUTANTS_CARGO_FLAGS" FLAGT "mutants: MUTANTS_CARGO_FLAGS sets the target directory (--target-dir=t): $dir" MUTANTS_CARGO_FLAGS='--target-dir=t'
takesnot "an absolute --manifest-path in MUTANTS_CARGO_FLAGS" FLAGT "mutants: MUTANTS_CARGO_FLAGS gives --manifest-path $port/Cargo.toml, $out" MUTANTS_CARGO_FLAGS="--manifest-path $port/Cargo.toml"
takesnot "a --manifest-path= with .. in MUTANTS_CARGO_FLAGS" FLAGT "mutants: MUTANTS_CARGO_FLAGS gives --manifest-path=sub/../../Cargo.toml, $out" MUTANTS_CARGO_FLAGS='--manifest-path=sub/../../Cargo.toml'
takes "a --manifest-path inside the copy, -Z and -F" FLAGT 'FLAGT ft1 KILLED' MUTANTS_CARGO_FLAGS='--manifest-path sub/Cargo.toml -Zunstable-options -Fpq -j2'
grep -q -- '--manifest-path sub/Cargo.toml -Zunstable-options -Fpq -j2' "$STUB_LOG" || fail "MUTANTS_CARGO_FLAGS: not passed to cargo: $(cat "$STUB_LOG")"
takes "MUTANTS_CARGO_FLAGS with verus checks alone" FLAGV 'FLAGV fv1 KILLED' MUTANTS_CARGO_FLAGS='-p helper --target-dir t'
takesnot "--workspace in VERUS_CARGO_FLAGS" FLAGV "mutants: VERUS_CARGO_FLAGS selects packages (--workspace): $pkg" VERUS_CARGO_FLAGS='--workspace'
takesnot "--target-dir in VERUS_CARGO_FLAGS" FLAGV "mutants: VERUS_CARGO_FLAGS sets the target directory (--target-dir): $dir" VERUS_CARGO_FLAGS='--target-dir t'
takes "VERUS_CARGO_FLAGS with test checks alone" FLAGT 'FLAGT ft1 KILLED' VERUS_CARGO_FLAGS='--workspace'
takesnot "-p in KANI_ARGS" FLAGK "mutants: KANI_ARGS selects packages (-p): $pkg" KANI_ARGS='-p helper'
takesnot "--target-dir in KANI_ARGS" FLAGK "mutants: KANI_ARGS sets the target directory (--target-dir=t): $dir" KANI_ARGS='--target-dir=t'
takesnot "--manifest-path in KANI_FLAGS" FLAGK "mutants: KANI_FLAGS gives a manifest (--manifest-path=Cargo.toml): KANI_MANIFEST names the manifest of a kani check" KANI_FLAGS='-Z unstable-options --manifest-path=Cargo.toml'
takesnot "--harness in KANI_FLAGS" FLAGK "mutants: KANI_FLAGS names a harness (--harness): a kani check runs the harness it names alone" KANI_FLAGS='--harness other'
takesnot "an absolute KANI_MANIFEST" FLAGK "mutants: KANI_MANIFEST names a manifest outside the copy ($port/Cargo.toml): a kani check would read the port's tree, not the mutant" KANI_MANIFEST="$port/Cargo.toml"
takesnot "a KANI_MANIFEST with .." FLAGK "mutants: KANI_MANIFEST names a manifest outside the copy (../Cargo.toml): a kani check would read the port's tree, not the mutant" KANI_MANIFEST=../Cargo.toml
takes "KANI_ARGS with test checks alone" FLAGT 'FLAGT ft1 KILLED' KANI_ARGS='-p helper' KANI_FLAGS='--target-dir t'
takes "KANI_FLAGS that select nothing" FLAGK 'FLAGK fk1 KILLED' KANI_FLAGS='-Z unstable-options --ignore-global-asm'
dash="after which cargo hands the words to the program the check runs: a check runs the test or the module its line names alone, and another's refusal would read as the mutant's"
takesnot "-- in MUTANTS_CARGO_FLAGS" FLAGT "mutants: MUTANTS_CARGO_FLAGS gives --, $dash" MUTANTS_CARGO_FLAGS='--features x -- --exact'
takesnot "-- in VERUS_CARGO_FLAGS" FLAGV "mutants: VERUS_CARGO_FLAGS gives --, $dash" VERUS_CARGO_FLAGS='-- --verify-only-module b'
name="a word that is neither an option nor an option's value, which cargo test takes as a test name: a test check runs the tests its line names alone, and another test's refusal would read as the mutant's"
takesnot "a test name after an option's value in MUTANTS_CARGO_FLAGS" FLAGT "mutants: MUTANTS_CARGO_FLAGS gives other, $name" MUTANTS_CARGO_FLAGS='--features x other'
takesnot "a test name after a flag in MUTANTS_CARGO_FLAGS" FLAGT "mutants: MUTANTS_CARGO_FLAGS gives other, $name" MUTANTS_CARGO_FLAGS='--release other'
takes "options and their values in MUTANTS_CARGO_FLAGS" FLAGT 'FLAGT ft1 KILLED' MUTANTS_CARGO_FLAGS='--features x -F y -j 2 --profile dev --target x86_64-unknown-linux-gnu --config build.jobs=2 -Z unstable-options --release'
grep -q -- '--features x -F y -j 2 --profile dev --target x86_64-unknown-linux-gnu --config build.jobs=2 -Z unstable-options --release' "$STUB_LOG" ||
	fail "MUTANTS_CARGO_FLAGS with values: not passed to cargo: $(cat "$STUB_LOG")"
vsel="a verus check verifies the module its line names, and another module's failure would read as the mutant's"
takesnot "--verify-only-module in VERUS_FLAGS" FLAGV "mutants: VERUS_FLAGS selects what Verus verifies (--verify-only-module): $vsel" VERUS_FLAGS='--rlimit 30 --verify-only-module semantics'
takesnot "--verify-module= in VERUS_FLAGS" FLAGV "mutants: VERUS_FLAGS selects what Verus verifies (--verify-module): $vsel" VERUS_FLAGS='--verify-module=semantics'
takesnot "--verify-function in VERUS_FLAGS" FLAGV "mutants: VERUS_FLAGS selects what Verus verifies (--verify-function): $vsel" VERUS_FLAGS='--verify-function f'
takesnot "--verify-root in VERUS_FLAGS" FLAGV "mutants: VERUS_FLAGS selects what Verus verifies (--verify-root): $vsel" VERUS_FLAGS='--verify-root'
takesnot "--no-verify in VERUS_FLAGS" FLAGV "mutants: VERUS_FLAGS gives --no-verify: a verus check would verify nothing, and every mutant would survive it" VERUS_FLAGS='--no-verify'
takes "VERUS_FLAGS that select nothing" FLAGV 'FLAGV fv1 KILLED' VERUS_FLAGS='--rlimit 30 --expand-errors'
takes "VERUS_FLAGS with test checks alone" FLAGT 'FLAGT ft1 KILLED' VERUS_FLAGS='--verify-only-module b --no-verify'
# A build directory the environment sets for all: each copy builds in
# one of its own.
takes "CARGO_BUILD_BUILD_DIR" FLAGT 'FLAGT ft1 KILLED' CARGO_BUILD_BUILD_DIR="$tmp/sharedb"
grep -q '^build-dir .*/copy1/build$' "$STUB_LOG" || fail "CARGO_BUILD_BUILD_DIR: no check built in its copy's own build directory: $(cat "$STUB_LOG")"
if grep '^build-dir ' "$STUB_LOG" | grep -qv '/copy1/build$'; then
	fail "CARGO_BUILD_BUILD_DIR: a check built in another build directory: $(cat "$STUB_LOG")"
fi
# Two jobs: each copy's control and its worker run apart from the
# runner's own shell, and the checks of both build in that copy's own.
: > "$STUB_LOG"
got=$(MUTANTS_JOBS=2 CARGO_BUILD_BUILD_DIR="$tmp/sharedb" sh "$mut" verus/mutants/GOOD.tsv 2>&1) ||
	fail "CARGO_BUILD_BUILD_DIR, two jobs: got = exit $?, want = 0: $got"
for c in 1 2; do
	grep -q "^build-dir .*/copy$c/build\$" "$STUB_LOG" ||
		fail "CARGO_BUILD_BUILD_DIR, two jobs: no check built in copy $c's own build directory: $(cat "$STUB_LOG")"
done
if grep '^build-dir ' "$STUB_LOG" | grep -qv '/copy[12]/build$'; then
	fail "CARGO_BUILD_BUILD_DIR, two jobs: a check built in another build directory: $(cat "$STUB_LOG")"
fi

# Links the tree tracks: one that leads elsewhere from a copy than from
# the port, or into the port's own tree, stops the run; one that leads
# into the tree, nowhere, or to the same place outside it from both (as
# nest and data/out.rs do in every run here) does not.
lwhy="a check would read in a copy what the port's own run does not"
lport="a check that reads through it reads the port's files, not the mutant"
ln -s "$port/src" crate-link
git add crate-link
takesnot "a tracked link into the port's tree" FLAGT "mutants: the tree tracks a link into the port's own tree (crate-link -> $port/src): $lport" MUTANTS_CARGO_FLAGS='--manifest-path crate-link/Cargo.toml'
git rm -qf crate-link
ln -s "$port/src/a.rs" "$tmp/hop"
ln -s "$tmp/hop" via.rs
git add via.rs
takesnot "a tracked link into the port's tree through a link outside it" FLAGT "mutants: the tree tracks a link into the port's own tree (via.rs -> $tmp/hop): $lport"
git rm -qf via.rs
mkdir deep
ln -s ../../x deep/up
git add deep/up
takesnot "a tracked link that climbs above the tree's top" FLAGT "mutants: the tree tracks a link that leads elsewhere from a copy than from the port (deep/up -> ../../x): $lwhy"
git rm -qf deep/up
mkdir -p deep/e
ln -s ../../src deep/e/c
ln -s deep/e/c/../.. above
git add deep/e/c above
takesnot "a tracked link that leaves the tree through another" FLAGT "mutants: the tree tracks a link that leads elsewhere from a copy than from the port (above -> deep/e/c/../..): $lwhy"
git rm -qf deep/e/c above
mkdir -p fuzz
ln -s src inner
ln -s dict/xml.dict fuzz/x.dict
ln -s "$tmp/none/x" gone
git add inner fuzz/x.dict gone
takes "tracked links into the tree, and ones that lead nowhere" FLAGT 'FLAGT ft1 KILLED'
git rm -qf inner fuzz/x.dict gone
[ -z "$(git status --porcelain -uno)" ] || fail "links: the port's tree changed: $(git status --porcelain -uno)"

# The kani flags of the manifest Kani reads, on a port with one:
# package, target-dir and manifest-path in them stop the run, in each
# form TOML has; the manifest is tracked, and the run reads it as the
# working tree has it.
mkdir -p "$tmp/k/src" "$tmp/k/sub" "$tmp/k/verus/mutants" "$tmp/k/verus/theorems"
cd "$tmp/k"
cp "$port/src/a.rs" src/
theorem KM km1
row KM km1 src/a.rs 'fn one' 'fn one /* BROKEN_KANI */' 'kani core check_one'
theorem KT kt1
row KT kt1 src/a.rs '    1' '    1 // BROKEN_TEST' 'test core'
theorem KB kb1
row KB kb1 src/a.rs 'fn one' 'fn one /* BROKEN_KANI */' 'kani core check_one'
row KB kb1 Cargo.toml 'default-unwind = "8"' 'package = "ky"' ''
printf '[package]\nname = "core"\n' > Cargo.toml
printf '[package]\nname = "sub"\n' > sub/Cargo.toml
git init -q .
git config user.email t@example.com
git config user.name t
commit base
# manifest WHAT TEXT: Cargo.toml as printf writes TEXT.
# shellcheck disable=SC2059  # TEXT is the format
manifest() { printf "$2" > Cargo.toml; }
flags="among the kani flags Kani puts before kani.sh's: a kani check takes no package selection (package, workspace, exclude: it runs the harness of the crate it names alone), target-dir or manifest-path (it runs in its copy, built in that copy's directory) from them"
manifest a '[package]\nname = "core"\n\n[workspace.metadata.kani.flags]\npackage = "ky"\n'
takesnot "package under [workspace.metadata.kani.flags]" KM "mutants: Cargo.toml, line 5 sets workspace.metadata.kani.flags.package, $flags"
manifest b '[workspace.metadata.kani]\nflags = { default-unwind = "8", package = ["ky"] }\n'
takesnot "package in an inline table" KM "mutants: Cargo.toml, line 2 sets workspace.metadata.kani.flags.package, $flags"
manifest c '[workspace]\nmetadata.kani.flags."target-dir" = "/tmp/k"\n'
takesnot "a dotted, quoted target-dir" KM "mutants: Cargo.toml, line 2 sets workspace.metadata.kani.flags.target-dir, $flags"
manifest d 'kani = {\n  flags = {\n    manifest-path = "x/Cargo.toml",\n  },\n}\n'
takesnot "manifest-path in the top-level kani table, inline over lines" KM "mutants: Cargo.toml, line 3 sets kani.flags.manifest-path, $flags"
manifest e '[ package.metadata . "kani" . flags ] # flags\n\tpackage\t=\t'"'"'ky'"'"'\r\n'
takesnot "a spaced, quoted header and CRLF" KM "mutants: Cargo.toml, line 2 sets package.metadata.kani.flags.package, $flags"
manifest f 'package.metadata.kani.flags."pack\\u0061ge" = "ky"\n'
takesnot "an escape in a key" KM "mutants: Cargo.toml, line 1 sets package.metadata.kani.flags.package, $flags"
manifest g '[package]\nname = "core\n'
takesnot "a manifest that is not TOML" KM "mutants: cannot read Cargo.toml as TOML, so what its kani flags select is not known: line 2: a line break in a one-line string"
manifest h '[package]\nname = "core"\n[dependencies]\nfoo = { package = "bar", version = "1" }\n[lints.rust]\nunexpected_cfgs = { level = "warn", check-cfg = ['"'"'cfg(kani)'"'"'] }\n[workspace.metadata.kani.flags]\ndefault-unwind = "8"\n# package = "ky"\ncbmc-args = ["package = ky", "--x"]\nnote = """\npackage = "ky"\n"""\n[[bin]]\nname = "b"\n"kani.flags.package" = 1\n'
takes "a manifest whose words only look so" KM 'KM km1 KILLED'
manifest j '[workspace.metadata.kani.flags]\n"package=ky" = true\n'
takesnot "a key that carries its value after =" KM "mutants: Cargo.toml, line 2 sets workspace.metadata.kani.flags.package=ky, $flags"
manifest k '[kani.flags]\nworkspace = true\n'
takesnot "workspace in the kani flags" KM "mutants: Cargo.toml, line 2 sets kani.flags.workspace, $flags"
manifest l '[package.metadata.kani]\nflags.exclude = ["x"]\n'
takesnot "exclude in the kani flags" KM "mutants: Cargo.toml, line 2 sets package.metadata.kani.flags.exclude, $flags"
# A mutant that sets such a key, in its manifest as it leaves it: BAD,
# before its kani check runs (the two runs of that check are the
# unmutated copy's).
manifest m '[package]\nname = "core"\n[workspace.metadata.kani.flags]\ndefault-unwind = "8"\n'
: > "$STUB_LOG"
one KB 1 "BAD verus/mutants/KB.tsv:1 KB/kb1: Cargo.toml, as the mutant leaves it, line 4 sets workspace.metadata.kani.flags.package, $flags"
[ "$(grep -c '^kani.sh ' "$STUB_LOG")" -eq 2 ] || fail "KB: a kani check ran on the mutant: $(cat "$STUB_LOG")"
manifest i '[package]\nname = "core"\n'
printf '[package]\nname = "sub"\n[package.metadata.kani.flags]\ntarget-dir = "t"\n' > sub/Cargo.toml
takesnot "target-dir in the manifest KANI_MANIFEST names" KM "mutants: sub/Cargo.toml, line 4 sets package.metadata.kani.flags.target-dir, $flags" KANI_MANIFEST=sub/Cargo.toml
takes "a manifest's kani flags with test checks alone" KT 'KT kt1 KILLED' KANI_MANIFEST=sub/Cargo.toml
git checkout -q -- Cargo.toml sub/Cargo.toml
cd "$port"

# Usage and settings.
usage() { # WHAT CMD...: exits 2
	what=$1
	shift
	set +e
	"$@" > /dev/null 2>&1
	rc=$?
	set -e
	[ "$rc" -eq 2 ] || fail "$what: got = exit $rc, want = 2"
}
usage "an unknown flag" sh "$mut" --frob
usage "--changed with no revision" sh "$mut" --changed
usage "--changed and a list" sh "$mut" --changed HEAD verus/mutants/GOOD.tsv
usage "a missing list" sh "$mut" verus/mutants/NONE.tsv
usage "an unknown revision" sh "$mut" --changed no-such-rev
usage "MUTANTS_JOBS=0" env MUTANTS_JOBS=0 sh "$mut" verus/mutants/GOOD.tsv
usage "MUTANTS_SHARD past MUTANTS_SHARDS" env MUTANTS_SHARDS=2 MUTANTS_SHARD=3 sh "$mut" verus/mutants/GOOD.tsv
usage "MUTANTS_SHARD alone" env MUTANTS_SHARD=1 sh "$mut" verus/mutants/GOOD.tsv
usage "MUTANTS_TIMEOUT not a number" env MUTANTS_TIMEOUT=1m sh "$mut" verus/mutants/GOOD.tsv
(cd src && usage "outside the port's root" sh "$mut" ../verus/mutants/GOOD.tsv)

# No list at all passes, saying so.
mkdir -p "$tmp/none" && cd "$tmp/none" && git init -q . && git config user.email t@example.com && git config user.name t
git commit -q --allow-empty -m empty
got=$(sh "$mut") || fail "no list: got = exit $?"
[ "$got" = "mutants: at $(git rev-parse HEAD): no list in verus/mutants: nothing to run" ] || fail "no list: got = $got"

echo PASS
