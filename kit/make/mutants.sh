#!/bin/sh
# mutants.sh [--check] [--changed REV] [LIST...]: a port's proof mutants
# (`make verus-mutants`, `make verus-mutants-all` and `make
# verus-mutants-check`, proved-port.mk),
# which the theseus-proved-port package installs in
# /usr/share/proved-port/make/. Run it from the port's root, the top of
# its git checkout.
#
# A theorem's mutants are a list in the tree, MUTANTS_DIR/<ID>.tsv
# (default verus/mutants/<ID>.tsv) beside the theorem's file
# MUTANTS_THEOREMS/<ID>.md (default verus/theorems/<ID>.md). Each line
# is one edit, tab-separated:
#
#   MUTANT  FILE  FROM  TO  KILL  [PASS]
#
#   MUTANT  the theorem's name for the mutant (letters, digits, `_`, `.`
#           and `-`), as its "Mutants" section names it: every MUTANT
#           of the list must occur there as a word, so the table and the
#           list can be read against each other (MUTANTS_THEOREMS empty
#           turns that off). Consecutive lines with one MUTANT are one
#           mutant made of several edits, applied in order; the later
#           lines leave KILL and PASS empty.
#   FILE    a path from the port's root as git prints it (no `.` or
#           `..` part, no `//`, no `/` at either end), or `FILE#N/M` for
#           the Nth of M occurrences of a FROM that occurs more than once
#           (1 <= N <= M, M >= 2, each at most 9 digits).
#   FROM    text that occurs exactly once in FILE (exactly M times for
#           FILE#N/M), counted left to right over the whole file, not
#           overlapping. `\n` is a newline, `\t` a tab and `\\` a
#           backslash, so a FROM may span lines.
#   TO      its replacement, with the same escapes; it may be empty.
#   KILL    what must refuse the mutant, one of:
#             verus CRATE [MODULE] `cargo verus focus -p CRATE`, with
#                                  `--verify-only-module MODULE` when
#                                  given, prints a line that begins
#                                  `verification results:: ... N errors`
#                                  with N > 0; with VERUS_CRATES set,
#                                  CRATE is one of them
#             kani CRATE HARNESS   kani.sh with KANI_CRATES=CRATE,
#                                  KANI_HARNESS=HARNESS and
#                                  KANI_EXACT=yes prints a line that
#                                  begins `VERIFICATION:- FAILED`;
#                                  HARNESS is the full name that
#                                  `kani.sh --list` prints, and that
#                                  harness alone runs (Kani's --exact),
#                                  not every one whose name holds it,
#                                  and Kani's output says that it
#                                  checked HARNESS (a `Checking harness
#                                  HARNESS...` line) and no other
#                                  harness, else the check is BAD (a
#                                  filter in a Cargo.toml's kani flags
#                                  adds one; KANI_ARGS with --quiet or
#                                  --log-file prints no such line)
#             test CRATE [FILTER]  `cargo test -p CRATE -- FILTER` prints
#                                  a line that begins `test result:
#                                  FAILED`, and no `error: could not
#                                  compile` line (no test ran then); as
#                                  a PASS check or on the unmutated
#                                  copy it passes only with a line that
#                                  begins `test result: ok. N passed`,
#                                  N > 0 (a FILTER that matches no test
#                                  checks nothing)
#             build CRATE          `cargo check -p CRATE --all-targets`
#                                  fails with cargo's `error: could not
#                                  compile` line: the compiler refuses it
#                                  (a manifest or lock file cargo cannot
#                                  resolve is no kill)
#             make TARGET          `make TARGET` fails (the port's own
#                                  test script)
#             equivalent: REASON   nothing has to refuse it: it must pass
#                                  its PASS checks, and with no PASS the
#                                  distinct KILL checks of its list's
#                                  other mutants; the run fails if one
#                                  of them refuses it (in a list with no
#                                  such check it is BAD: nothing would
#                                  show that it builds)
#   PASS    checks of the KILL forms above, separated by `;`, that the
#           mutant must pass before KILL runs: "Verus takes it, test X
#           refuses it" is checked as the theorem states it, not only
#           "something refused it". A PASS that names no check (only
#           `;` and blanks) is BAD.
#
# `#` lines and blank lines are comments. FILE is a file git tracks (in
# its index), and not a symbolic link: the run copies only what git
# tracks, --check reads the same files, and no edit follows a link out
# of the copy.
#
# Which lists: the LISTs named; else, with --changed REV, every list of
# MUTANTS_DIR that changed since REV, whose theorem file changed, or one
# of whose FILEs changed (git diff --no-renames REV...HEAD: a FILE
# renamed away counts as changed under its old name, and a base that
# moved on adds nothing); else every list of MUTANTS_DIR. No list to
# run passes, saying so. A change to anything else a mutant's checks
# read (a spec in another file, a test a KILL runs, the Makefile)
# selects no list: such a change runs every list, with no --changed
# (`make verus-mutants-all`).
#
# A run copies the tracked tree (the working tree's tracked files, as
# `git stash create` records them once the index is refreshed, or HEAD
# when nothing changed; a stash that fails exits 2), checked out as a checkout writes it (not git
# archive's export-ignore or export-subst), to a directory under
# MUTANTS_WORK (default
# mktemp's, TMPDIR or /tmp), one copy for each job (MUTANTS_JOBS). On
# each copy it runs each distinct check of the mutants that copy's job
# takes once, unmutated (each must pass, else exit 2), then each once
# more, in the same order (each must pass again, else exit 2: a check
# whose answer turns on state an earlier run left outside the copy
# would make kills that are not the mutant's; each copy does it, as
# each keeps its own state), then
# for each mutant: applies its edits, fails it when a FROM does not
# occur as stated, an edit changes nothing or its edits together leave
# every file as it was, runs PASS and then KILL, each check under its
# own MUTANTS_TIMEOUT seconds (default 1800; 0 for no limit) on a copy
# made again for it. A KILL check that refuses the mutant runs once
# more, at once, on the unmutated copy, after the mutant's PASS checks
# run again there in their order, each on a copy put back for it, and
# each must pass: a refusal the KILL check would give anyway, from state
# it or a PASS check keeps outside the copy (in CARGO_TARGET_DIR or
# elsewhere), is no kill. So a KILLED mutant runs each of its checks
# twice. After each run the copy is put back as it was:
# first each file with another name (a hard link a check made) goes, and
# each link the unmutated tree lacks, or that points elsewhere, goes,
# and what the tree has at its path comes back, so that nothing is
# written or deleted through a link out of the copy (a directory a check
# replaced with one, or a file; a path below a link that came back is
# the link's target, not the copy's); then a file the mutant or a check
# changed or deleted is
# restored, one a check created is deleted, each file and directory has
# its mode back, and the copy is then checked against the unmutated
# tree (after each control run too). That reads the whole copy once for
# each check.
# Each copy has its own CARGO_TARGET_DIR, outside its tree. Every check
# reads its stdin from /dev/null and runs in a session of its own
# (setsid): at its limit, which a watcher's sleep measures, it gets TERM,
# and KILL 5 seconds later. A check is a timeout when it ends after its
# limit has passed, and only then, or, a kani check, when Kani says that
# CBMC timed out (its own --harness-timeout); whatever it started and
# left running is killed when it ends. A kani check whose CBMC ran out
# of memory or failed, as Kani reports, did not finish, as one that
# another signal ends.
#
# Each mutant prints one line:
#
#   KILLED <ID>/<MUTANT> by <KILL>: <first error line, with file:line>
#   SURVIVED <ID>/<MUTANT> by <KILL>: it passed
#   EQUIVALENT <ID>/<MUTANT>: <REASON>
#   TIMEOUT <ID>/<MUTANT> by <check>: no answer in N s (a hang is no kill)
#   BAD <LIST>:<line> <ID>/<MUTANT>: <why>
#
# BAD is a malformed or stale line (a FROM that moved), a FILE git does
# not track or that is a link, a mutant that changes nothing, an unknown
# check, a PASS that names none, a check that fails in a way its kind
# does not count (a verus, kani or test check that does not reach the
# prover or the tests: the mutant does not build; a test check that
# runs no test; a kani check whose output does not say that it checked
# its harness alone), a mutant that sets a key a kani check cannot take
# in the manifest Kani reads (below), an equivalent mutant with nothing
# to pass, a PASS check that
# refuses it (for an equivalent mutant with no PASS, a KILL check of its
# list), a KILL check that refuses the unmutated copy too, right after
# it refused the mutant, or gives no answer there, or a MUTANT its
# theorem's "Mutants" section lacks. Then a
# table, one `<ID> <MUTANT> <OUTCOME>` line each, and a summary line that
# names the commit and the tree the run read:
#
#   mutants: at <commit> (tree <tree>): K killed, E equivalent,
#   S survived, T timeouts, B bad, in L lists
#
# Exit 0 only when every mutant is KILLED by its KILL or is EQUIVALENT;
# 1 on any other outcome; 2 on usage, a list or REV that cannot be read,
# a setting a check cannot take (below), a check that fails on the
# unmutated copy, or a copy or restore that fails.
#
# --check applies no mutant to the port: it checks every line's form, its
# checks' form, that each FILE is a tracked file and no link, that each
# FROM still occurs as stated (edits applied in
# order to scratch copies of the files) and that each edit changes the
# file, and that each MUTANT is in its theorem's "Mutants" section. It
# runs no cargo and takes seconds, so a check can run it on every pull
# request: one that moves the code under a mutant learns which lines went
# stale. It prints the BAD lines and `mutants --check: N mutants in L
# lists, B bad`.
#
# The environment:
#
#   MUTANTS_DIR        the lists' directory (verus/mutants)
#   MUTANTS_THEOREMS   the theorems' directory (verus/theorems); empty
#                      skips the check against their "Mutants" sections
#   MUTANTS_JOBS       mutants at once, each in its own copy (1)
#   MUTANTS_SHARDS     split the selected mutants into this many shards,
#   MUTANTS_SHARD      in order, the kth to shard ((k-1) mod SHARDS)+1,
#                      and run shard MUTANTS_SHARD (1 to SHARDS); shard
#                      0 prints the split and runs nothing
#   MUTANTS_TIMEOUT    seconds each check of a mutant may take (1800);
#                      a mutant with PASS checks runs several
#   MUTANTS_WORK       where the copies go (mktemp's default: TMPDIR,
#                      else /tmp)
#   MUTANTS_KEEP       non-empty keeps the copies, and says where
#   MUTANTS_CARGO_FLAGS  cargo flags for test and build checks
#   VERUS_CARGO_FLAGS, VERUS_FLAGS, VERUS_THREADS
#                      as `make verus` passes them: cargo flags, Verus
#                      flags and --num-threads for verus checks
#   VERUS_CRATES       the crates `make verus` checks: a verus check of
#                      another crate is BAD (empty: any crate)
#   KANI_*             as `make kani` passes them to kani.sh; a kani
#                      check sets KANI_CRATES, KANI_HARNESS and
#                      KANI_EXACT=yes and clears
#                      KANI_ONLY, KANI_EXCLUDE, KANI_SHARD, KANI_SHARDS,
#                      KANI_NONE and KANI_JOBS
#   KANI_ARGS          kani.sh's arguments, as `make kani` passes them
#
# A check answers for the crate it names, and for the test, module or
# harness its line names, in its own copy, built in that copy's target
# directory. No link the tree tracks leads elsewhere from a copy than
# from the port (one that climbs above the tree's top, or out of it
# through other links) or into the port's own tree. The cargo flags a
# check takes (MUTANTS_CARGO_FLAGS for test and build checks,
# VERUS_CARGO_FLAGS for verus checks, KANI_FLAGS and KANI_ARGS for kani
# checks) select no package (-p, also in a
# cluster such as -vp, --package, --workspace, --all, --exclude), give no
# --target-dir, no --manifest-path outside the copy (absolute, or with a
# `..` part) and no `--`; MUTANTS_CARGO_FLAGS give no word that is
# neither an option nor an option's value (cargo test's test name). The
# Verus flags of a verus check (VERUS_FLAGS) give none of --verify-root,
# --verify-module, --verify-only-module, --verify-function and
# --no-verify. A kani check takes no --harness and no --manifest-path in
# its flags (KANI_MANIFEST names the manifest), no KANI_MANIFEST outside
# the copy, and none of the keys package, workspace, exclude, target-dir
# and manifest-path in the kani flags of the manifest Kani reads
# (KANI_MANIFEST, else Cargo.toml). Each is a setting a check cannot
# take: the run stops before any check, with exit 2, when the kind of
# check that takes it runs (`--- what the checks take ---` below says
# why). A mutant that leaves such a key in that manifest, or leaves it
# no TOML, is BAD before any of its kani checks runs. Where the
# environment sets
# CARGO_BUILD_BUILD_DIR, each copy builds in a build directory of its
# own instead.
set -u

usage() {
	echo "usage: sh mutants.sh [--check] [--changed REV] [LIST...]" >&2
	exit 2
}

here=$(cd "$(dirname "$0")" && pwd) || exit 2
check='' base=''
while [ $# -gt 0 ]; do
	case $1 in
	--check) check=1; shift ;;
	--changed)
		[ $# -ge 2 ] && [ -n "$2" ] || usage
		base=$2
		shift 2
		;;
	--) shift; break ;;
	-*) usage ;;
	*) break ;;
	esac
done
[ -z "$base" ] || [ $# -eq 0 ] || usage

# norm: paths as git prints them, with no leading ./, no // and no
# trailing /.
norm() { sed 's|//*|/|g; s|^\(\./\)*||; s|/\./|/|g; s|/$||'; }
dir=$(printf '%s\n' "${MUTANTS_DIR-verus/mutants}" | norm)
[ -n "$dir" ] || { echo "mutants: MUTANTS_DIR is empty" >&2; exit 2; }
thm=$(printf '%s\n' "${MUTANTS_THEOREMS-verus/theorems}" | norm)
jobs=${MUTANTS_JOBS:-1}
tmo=${MUTANTS_TIMEOUT:-1800}
shard=${MUTANTS_SHARD:-}
shards=${MUTANTS_SHARDS:-}

# isnum VALUE: digits only, at most 9 (test's comparisons cannot fail).
isnum() {
	case $1 in '' | *[!0-9]*) return 1 ;; esac
	[ ${#1} -le 9 ]
}
isnum "$jobs" && [ "$jobs" -ge 1 ] || { echo "mutants: MUTANTS_JOBS is a number from 1: $jobs" >&2; exit 2; }
isnum "$tmo" || { echo "mutants: MUTANTS_TIMEOUT is a number of seconds, 0 for none: $tmo" >&2; exit 2; }
if [ -n "$shard$shards" ]; then
	isnum "$shard" && isnum "$shards" && [ "$shards" -ge 1 ] && [ "$shard" -le "$shards" ] ||
		{ echo "mutants: MUTANTS_SHARD is 0 to MUTANTS_SHARDS, set together: $shard of $shards" >&2; exit 2; }
fi

top=$(git rev-parse --show-toplevel 2>/dev/null) || { echo "mutants: not in a git checkout" >&2; exit 2; }
[ "$(cd "$top" && pwd -P)" = "$(pwd -P)" ] || { echo "mutants: run it from the port's root ($top)" >&2; exit 2; }
if [ -z "$check" ]; then
	command -v setsid >/dev/null 2>&1 || { echo "mutants: no setsid on PATH (each check runs in a session of its own)" >&2; exit 2; }
fi

tab=$(printf '\t')
us=$(printf '\037')
if [ -n "${MUTANTS_WORK:-}" ]; then
	tmp=$(mktemp -d "$MUTANTS_WORK/mutants.XXXXXX") || exit 2
else
	tmp=$(mktemp -d) || exit 2
fi
tmp=$(cd "$tmp" && pwd) || exit 2
# stop: on the way out, the workers and the checks still running go
# (each check and each watcher is a process group of its own, which run
# records as pgid.<ID> while it runs; the process itself goes first, as
# one that has not made its session yet has no group).
pids=
# shellcheck disable=SC2329  # called from the EXIT trap
stop() {
	set +f
	# shellcheck disable=SC2086  # the workers' process IDs
	[ -z "$pids" ] || kill $pids 2> /dev/null
	for _f in "$tmp"/pgid.*; do
		[ -f "$_f" ] || continue
		kill -KILL "${_f##*.}" 2> /dev/null
		kill -KILL "-${_f##*.}" 2> /dev/null
	done
	return 0
}
if [ -n "${MUTANTS_KEEP:-}" ]; then
	trap 'stop; echo "mutants: the copies are in $tmp" >&2' EXIT
else
	trap 'stop; rm -rf "$tmp"' EXIT
fi
trap 'exit 2' HUP INT TERM
# run takes the check's process ID for its process group, which holds
# only when setsid runs the check in place: it forks when its caller
# leads a process group (a shell with job control), and its parent
# then ends at once.
if [ -z "$check" ]; then
	(exec setsid sh -c 'echo $$') > "$tmp/setsid.pid" 2> /dev/null &
	p=$!
	wait "$p"
	[ "$(cat "$tmp/setsid.pid")" = "$p" ] ||
		{ echo "mutants: setsid does not run the check in place here (a shell with job control?)" >&2; exit 2; }
fi

# --- which lists ------------------------------------------------------------
: > "$tmp/lists"
if [ $# -gt 0 ]; then
	for l in "$@"; do
		[ -f "$l" ] && [ -r "$l" ] || { echo "mutants: cannot read $l" >&2; exit 2; }
		printf '%s\n' "$l" >> "$tmp/lists"
	done
else
	for l in "$dir"/*.tsv; do
		[ -f "$l" ] && printf '%s\n' "$l" >> "$tmp/lists"
	done
fi
if [ -n "$base" ]; then
	git rev-parse -q --verify "$base^{commit}" >/dev/null || { echo "mutants: cannot resolve $base" >&2; exit 2; }
	# -z: the names as they are, not quoted as core.quotePath would.
	# --no-renames: a rename is its old name and its new one, whatever
	# diff.renames says, so a list whose FILE moved away runs.
	git diff -z --name-only --no-renames "$base...HEAD" > "$tmp/changed.z" || { echo "mutants: git diff $base...HEAD fails" >&2; exit 2; }
	tr '\000' '\n' < "$tmp/changed.z" > "$tmp/changed"
	: > "$tmp/picked"
	while IFS= read -r l; do
		id=$(basename "$l" .tsv)
		# FILE fields, with any #N/M taken off, beside the list and its
		# theorem: one of them changed, the list runs.
		{
			printf '%s\n' "$l"
			[ -z "$thm" ] || printf '%s\n' "$thm/$id.md"
			awk -F '\t' '!/^#/ && NF >= 2 { f = $2; sub(/#.*/, "", f); print f }' "$l"
		} | norm | LC_ALL=C sort -u > "$tmp/names"
		# One order for sort and comm: BusyBox's sort follows the locale,
		# its comm compares bytes.
		if [ -n "$(LC_ALL=C sort -u "$tmp/changed" | LC_ALL=C comm -12 - "$tmp/names")" ]; then
			printf '%s\n' "$l" >> "$tmp/picked"
		fi
	done < "$tmp/lists"
	mv "$tmp/picked" "$tmp/lists"
fi
nlists=$(wc -l < "$tmp/lists" | tr -d ' ')
commit=$(git rev-parse HEAD) || exit 2
if [ "$nlists" -eq 0 ]; then
	if [ -n "$base" ]; then
		echo "mutants: at $commit: no list in $dir changed since $base, nor its theorem or its files: nothing to run"
	else
		echo "mutants: at $commit: no list in $dir: nothing to run"
	fi
	exit 0
fi

# --- parse ------------------------------------------------------------------
# parse LIST: OK and BAD records, fields split by \037. An OK record is
# one edit (WHERE MUTANT FILE N M FROM TO KILL PASS); the edits of a
# mutant come together, and a mutant with a bad line yields BAD records
# only. KILL and PASS are the first line's.
parse() {
	awk -F '\t' -v list="$1" -v us="$us" '
	function flush(   i) {
		if (!started) return
		if (curbad != "") printf "%s", curbad
		else for (i = 1; i <= nbuf; i++) print buf[i]
		cur = ""; curbad = ""; nbuf = 0
	}
	function bad(msg) { curbad = curbad "BAD" us list ":" NR us id us msg "\n" }
	/^#/ || /^[ \t]*$/ { next }
	{
		id = $1
		if (!started || id != cur) {
			flush()
			started = 1
			cur = id
			if (id in seen) bad("the lines of a mutant come together: " id " began before")
			seen[id] = 1
			first = 1
		} else first = 0
		if (index($0, us)) { bad("a line holds a \\037 byte"); next }
		if (NF < 5 || NF > 6) { bad("want MUTANT<TAB>FILE<TAB>FROM<TAB>TO<TAB>KILL[<TAB>PASS], got " NF " fields"); next }
		file = $2; from = $3; to = $4; kill = $5; pass = (NF == 6 ? $6 : "")
		if (id !~ /^[A-Za-z0-9_.-]+$/) { bad("MUTANT is letters, digits, _, . and -: " id); next }
		if (first) {
			if (kill == "") { bad("the first line of a mutant names its KILL"); next }
			mkill = kill; mpass = pass
		} else if (kill != "" || pass != "") {
			bad("a later line of mutant " id " leaves KILL and PASS empty"); next
		}
		occ = 1; occs = 1; path = file
		if (index(file, "#")) {
			path = substr(file, 1, index(file, "#") - 1)
			nm = substr(file, index(file, "#") + 1)
			n = nm; m = ""
			if (index(nm, "/")) { n = substr(nm, 1, index(nm, "/") - 1); m = substr(nm, index(nm, "/") + 1) }
			if (n !~ /^[1-9][0-9]*$/ || m !~ /^[1-9][0-9]*$/ || length(n) > 9 || length(m) > 9 || n + 0 > m + 0 || m + 0 < 2) {
				bad("want FILE#N/M, the Nth of M occurrences (1 <= N <= M, M >= 2; a FROM that occurs once takes FILE alone): " file); next
			}
			occ = n; occs = m
			if (mkill ~ /^equivalent:/) { bad("a mutant marked equivalent names one place: widen FROM until it occurs once and write FILE alone: " file); next }
		}
		# As git prints it: the run compares FILE with the names in the
		# lists of git ls-files and git diff, which hold no src//a.rs.
		if (path == "" || path ~ /^\// || path ~ /\/$/ || path ~ /\/\// || path ~ /(^|\/)\.\.?(\/|$)/) { bad("FILE is a path from the root as git prints it, with no . or .. part, no // and no / at either end: " file); next }
		if (from == "") { bad("FROM is empty"); next }
		if (mkill ~ /^equivalent:/ && mkill !~ /^equivalent: ./) {
			bad("a mutant marked equivalent gives the reason: `equivalent: REASON`"); next
		}
		buf[++nbuf] = "OK" us list ":" NR us id us path us occ us occs us from us to us mkill us mpass
	}
	END { flush() }' "$1"
}

# words FILE: the words of FILE's "## Mutants" section, one a line, with
# the dot that ends a sentence taken off (`M2.` is M2).
words() {
	awk '/^## / { on = ($0 ~ /^## Mutants[ \t]*$/); next }
		on { n = split($0, w, /[^A-Za-z0-9_.-]+/); for (i = 1; i <= n; i++) { print w[i]; sub(/\.+$/, "", w[i]); if (w[i] != "") print w[i] } }' "$1" | grep -v '^$'
}

# spec CHECK: CHECK is one of the KILL forms (not equivalent).
spec() {
	set -f
	# shellcheck disable=SC2086
	set -- $1
	set +f
	for w in "$@"; do
		case $w in *[!A-Za-z0-9_:./-]*) return 1 ;; esac
	done
	case ${1-} in
	kani) [ $# -eq 3 ] ;;
	verus | test) [ $# -eq 2 ] || [ $# -eq 3 ] ;;
	build | make) [ $# -eq 2 ] ;;
	*) return 1 ;;
	esac
}

# why CHECK: why CHECK cannot run, empty when it can: not one of the
# KILL forms, or a verus check of a crate VERUS_CRATES leaves out.
why() {
	spec "$1" || { echo unknown; return; }
	# The words as run splits them, whatever blanks stand between.
	set -f
	# shellcheck disable=SC2086
	set -- $1
	set +f
	case $1 in
	verus)
		[ -n "${VERUS_CRATES:-}" ] || return 0
		_crate=$2
		_crates=$(printf '%s\n' "$VERUS_CRATES" | tr -s ' \t' '  ' | sed 's/^ //; s/ $//')
		case " $_crates " in
		*" $_crate "*) ;;
		*) echo "$_crate is not in VERUS_CRATES ($_crates), which make verus checks" ;;
		esac
		;;
	esac
}

# passes PASS: PASS's checks, one a line, trimmed.
passes() {
	printf '%s\n' "$1" | tr ';' '\n' | sed 's/^[ 	]*//; s/[ 	]*$//' | grep -v '^$'
}

# Every list's records, then the mutants: plan holds the edits as
# K WHERE FILE N M FROM TO, index the mutants as K ID MUTANT WHERE KILL
# PASS FROM, bad the BAD lines. K counts the mutants of all lists in
# order. FROM says where PASS came from: `line`, or `list` for an
# equivalent mutant with no PASS, which takes its list's KILL checks.
# What git tracks, the files the run copies.
git ls-files -z > "$tmp/tracked.z" 2> "$tmp/ls.err" ||
	{ echo "mutants: git ls-files fails, so the files git tracks are not known: $(head -n 1 "$tmp/ls.err")" >&2; exit 2; }
tr '\000' '\n' < "$tmp/tracked.z" > "$tmp/tracked"
: > "$tmp/plan"
: > "$tmp/index"
: > "$tmp/bad"
k=0
while IFS= read -r l; do
	id=$(basename "$l" .tsv)
	: > "$tmp/words"
	if [ -n "$thm" ]; then
		if [ -f "$thm/$id.md" ]; then
			words "$thm/$id.md" | sort -u > "$tmp/words"
		else
			echo "BAD $l:1 $id: no theorem file $thm/$id.md for the list" >> "$tmp/bad"
			continue
		fi
	fi
	n=0
	parse "$l" > "$tmp/recs"
	: > "$tmp/lindex"
	prev=
	while IFS="$us" read -r what where mut path occ occs from to kill pass; do
		if [ "$what" = BAD ]; then
			echo "BAD $where $id/$mut: $path" >> "$tmp/bad"
			continue
		fi
		if [ "$mut" != "$prev" ]; then
			k=$((k + 1))
			n=$((n + 1))
			prev=$mut
			why=
			if [ -n "$thm" ] && ! grep -qxF -- "$mut" "$tmp/words"; then
				why="$mut is not in $thm/$id.md's \"Mutants\" section"
			fi
			case $kill in
			equivalent:*) ;;
			*)
				w=$(why "$kill")
				case $w in
				'') ;;
				unknown) why="unknown KILL: $kill" ;;
				*) why="KILL $kill: $w" ;;
				esac
				;;
			esac
			if [ -n "$pass" ]; then
				passes "$pass" > "$tmp/passes"
				[ -s "$tmp/passes" ] || why="PASS \"$pass\" names no check"
				while IFS= read -r p; do
					w=$(why "$p")
					case $w in
					'') ;;
					unknown) why="unknown PASS check: $p" ;;
					*) why="PASS check $p: $w" ;;
					esac
				done < "$tmp/passes"
			fi
			if [ -n "$why" ]; then
				echo "BAD $where $id/$mut: $why" >> "$tmp/bad"
				printf '%s\n' "$k" >> "$tmp/dropped"
			fi
			printf '%s%s%s%s%s%s%s%s%s%s%s\n' "$k" "$us" "$id" "$us" "$mut" "$us" "$where" "$us" "$kill" "$us" "$pass" >> "$tmp/lindex"
		fi
		fwhy=
		if [ -L "$path" ]; then
			fwhy="FILE is a symbolic link, which an edit would follow out of the copy: $path"
		elif [ ! -e "$path" ]; then
			fwhy="no file $path"
		elif ! grep -qxF -- "$path" "$tmp/tracked"; then
			fwhy="FILE is not a file git tracks, which the run does not copy: $path"
		elif [ ! -f "$path" ]; then
			fwhy="FILE is not a regular file: $path"
		fi
		if [ -n "$fwhy" ]; then
			echo "BAD $where $id/$mut: $fwhy" >> "$tmp/bad"
			printf '%s\n' "$k" >> "$tmp/dropped"
		fi
		printf '%s%s%s%s%s%s%s%s%s%s%s%s%s\n' "$k" "$us" "$where" "$us" "$path" "$us" "$occ" "$us" "$occs" "$us" "$from" "$us" "$to" >> "$tmp/plan"
	done < "$tmp/recs"
	[ "$n" -gt 0 ] || grep -q "^BAD $l:" "$tmp/bad" || echo "BAD $l:1 $id: no mutant in the list" >> "$tmp/bad"
	# The list's distinct KILL checks that can run, for its equivalent
	# mutants with no PASS.
	kills=$(cut -d "$us" -f 5 "$tmp/lindex" | awk '!/^equivalent:/ && !seen[$0]++' | while IFS= read -r c; do
		[ -n "$(why "$c")" ] || printf '%s; ' "$c"
	done)
	kills=${kills%; }
	# One with no PASS in a list with no such check has nothing to pass:
	# BAD, since nothing would show that it builds and is equivalent.
	awk -F "$us" -v OFS="$us" -v kills="$kills" '
		$5 ~ /^equivalent:/ && $6 == "" { $6 = kills; print $0, (kills == "" ? "none" : "list"); next }
		{ print $0, "line" }' "$tmp/lindex" > "$tmp/lindex.src"
	cat "$tmp/lindex.src" >> "$tmp/index"
	awk -F "$us" '$7 == "none" { print $1 "\t" $4 "\t" $3 }' "$tmp/lindex.src" | while IFS='	' read -r _k _w _m; do
		grep -qx "$_k" "$tmp/dropped" 2>/dev/null && continue
		echo "BAD $_w $id/$_m: marked equivalent with no PASS, and its list has no KILL check to pass" >> "$tmp/bad"
		printf '%s\n' "$_k" >> "$tmp/dropped"
	done
done < "$tmp/lists"
# A dropped mutant (a BAD line) leaves the index.
if [ -s "$tmp/dropped" ]; then
	sort -u "$tmp/dropped" > "$tmp/drop"
	awk -F "$us" 'NR == FNR { d[$1] = 1; next } !($1 in d)' "$tmp/drop" "$tmp/index" > "$tmp/index.new"
	mv "$tmp/index.new" "$tmp/index"
fi

# --- applying edits ---------------------------------------------------------
# The awk program that applies one edit: FROM, TO (escaped), N, M from
# the environment; it prints how often FROM occurs in the file and, when
# that is M, writes the file with the Nth occurrence replaced to OUT.
# NONL non-empty says the file does not end in a newline: awk reads its
# last line as if it did, so the program takes that newline off again.
# shellcheck disable=SC2016  # awk's program, not the shell's
apply='function dec(s,   o, i, c, d) {
	o = ""
	for (i = 1; i <= length(s); i++) {
		c = substr(s, i, 1)
		if (c == "\\" && i < length(s)) {
			d = substr(s, i + 1, 1)
			if (d == "n") { o = o "\n"; i++; continue }
			if (d == "t") { o = o "\t"; i++; continue }
			if (d == "\\") { o = o "\\"; i++; continue }
		}
		o = o c
	}
	return o
}
BEGIN { f = dec(ENVIRON["FROM"]); t = dec(ENVIRON["TO"]); n = ENVIRON["N"] + 0; m = ENVIRON["M"] + 0 }
{ s = s $0 "\n" }
END {
	if (ENVIRON["NONL"] != "" && s != "") s = substr(s, 1, length(s) - 1)
	c = 0; out = ""; r = s
	while ((i = index(r, f)) > 0) { c++; out = out substr(r, 1, i - 1) (c == n ? t : f); r = substr(r, i + length(f)) }
	print c
	if (c == m) printf "%s", out r > ENVIRON["OUT"]
}'

# mutate DIR K STATE: applies mutant K's edits in DIR, saving each file
# first under STATE/orig. Prints the reason and fails when an edit does
# not apply or changes nothing.
mutate() {
	_d=$1 _k=$2 _s=$3 _first=
	rm -rf "$_s/orig"
	mkdir -p "$_s/orig"
	: > "$_s/touched"
	awk -F "$us" -v k="$_k" '$1 == k' "$tmp/plan" > "$_s/edits"
	while IFS="$us" read -r _ _where _path _occ _occs _from _to; do
		[ ! -L "$_d/$_path" ] || { echo "($_where) $_path is a symbolic link"; return 1; }
		if [ ! -f "$_s/orig/$_path" ]; then
			mkdir -p "$(dirname "$_s/orig/$_path")"
			cp "$_d/$_path" "$_s/orig/$_path" || { echo "cannot read $_path"; return 1; }
			printf '%s\n' "$_path" >> "$_s/touched"
		fi
		rm -f "$_s/new"
		_nonl=
		[ ! -s "$_d/$_path" ] || [ -z "$(tail -c 1 "$_d/$_path")" ] || _nonl=1
		_c=$(FROM=$_from TO=$_to N=$_occ M=$_occs NONL=$_nonl OUT="$_s/new" awk "$apply" "$_d/$_path") || { echo "cannot read $_path"; return 1; }
		if [ "$_c" != "$_occs" ]; then
			if [ "$_occs" = 1 ]; then
				echo "($_where) FROM occurs $_c times in $_path, want once: $_from"
			else
				echo "($_where) FROM occurs $_c times in $_path, want $_occs: $_from"
			fi
			return 1
		fi
		if cmp -s "$_s/new" "$_d/$_path"; then
			echo "($_where) the edit changes nothing in $_path: $_from -> $_to"
			return 1
		fi
		cat "$_s/new" > "$_d/$_path" || { echo "cannot write $_path"; return 1; }
		[ -n "$_first" ] || _first=$_where
	done < "$_s/edits"
	# Edits that undo each other make no mutant.
	while IFS= read -r _path; do
		cmp -s "$_s/orig/$_path" "$_d/$_path" || return 0
	done < "$_s/touched"
	echo "($_first) the mutant's edits together leave $(tr '\n' ' ' < "$_s/touched" | sed 's/ $//') as it was"
	return 1
}

# restore DIR STATE: puts back the files mutate saved, and checks them.
restore() {
	while IFS= read -r _path; do
		cat "$2/orig/$_path" > "$1/$_path" && cmp -s "$2/orig/$_path" "$1/$_path" || return 1
	done < "$2/touched"
}

# --- --check ----------------------------------------------------------------
if [ -n "$check" ]; then
	s=$tmp/check
	mkdir -p "$s/tree"
	cut -d "$us" -f 3 "$tmp/plan" | sort -u | while IFS= read -r path; do
		[ -f "$path" ] || continue
		mkdir -p "$(dirname "$s/tree/$path")" && cp "$path" "$s/tree/$path"
	done
	nmut=0
	while IFS="$us" read -r k id mut where kill pass src; do
		nmut=$((nmut + 1))
		if ! msg=$(mutate "$s/tree" "$k" "$s"); then
			echo "BAD $where $id/$mut: $msg" >> "$tmp/bad"
		fi
		restore "$s/tree" "$s" || { echo "mutants: cannot restore the scratch copy" >&2; exit 2; }
	done < "$tmp/index"
	nbad=$(wc -l < "$tmp/bad" | tr -d ' ')
	cat "$tmp/bad"
	echo "mutants --check: $nmut mutants in $nlists lists, $nbad bad"
	[ "$nbad" -eq 0 ] || exit 1
	exit 0
fi

# --- shards -----------------------------------------------------------------
if [ -n "$shards" ]; then
	if [ "$shard" -eq 0 ]; then
		awk -F "$us" -v s="$shards" '{ i++; printf "shard %d: %s/%s\n", (i - 1) % s + 1, $2, $3 }' "$tmp/index"
		exit 0
	fi
	awk -F "$us" -v s="$shards" -v n="$shard" '{ i++ } (i - 1) % s + 1 == n' "$tmp/index" > "$tmp/index.new"
	mv "$tmp/index.new" "$tmp/index"
	# The BAD lines go to shard 1 alone, so each is counted once.
	[ "$shard" -eq 1 ] || : > "$tmp/bad"
fi

# --- checks -----------------------------------------------------------------
# run DIR CHECK LOG: runs CHECK in DIR, its output to LOG, its stdin
# /dev/null (a check that reads stdin would eat the loop's list). 0 it
# passed, 1 it refused in its kind's way, 3 it failed otherwise, 4 it
# timed out, 5 a test check passed with no test run (cargo's filter
# matched none: no test checked anything), 6 a signal that was not the
# limit's ended it (the out-of-memory killer's, say), which is no
# refusal of any kind and no sign that the tree does not build, 7 a
# kani check's answer is not its harness's alone: Kani checked another
# harness too, or printed no line that it checked that one (run_err
# says which). The check runs in a session of its own
# (setsid), so its process group is its process ID, and after it ends
# whatever of the group is left gets KILL. With a limit (_tmo seconds),
# a watcher in a session of its own sleeps that long, writes the marker
# late.<pid>, then sends the group TERM, and KILL 5 seconds on. The
# check timed out when the marker is there as it ends, whatever its
# status (a check that catches TERM chooses it): the watcher writes it
# only once the limit has passed, so a check that ends before it, by
# any clock, is no timeout. The watcher is killed then. A timeout sets
# run_late to what the line says, "no answer in N s" or Kani's own.
run() {
	_d=$1 _log=$3
	set -f
	# shellcheck disable=SC2086
	set -- $2
	_kind=$1
	shift
	case $_kind in
	verus)
		# shellcheck disable=SC2086
		(cd "$_d" && exec setsid cargo verus focus --locked -p "$1" ${VERUS_CARGO_FLAGS:-} -- ${2:+--verify-only-module "$2"} ${VERUS_THREADS:+--num-threads "$VERUS_THREADS"} ${VERUS_FLAGS:-}) < /dev/null > "$_log" 2>&1 &
		;;
	kani)
		# shellcheck disable=SC2086
		(cd "$_d" && KANI_CRATES=$1 KANI_HARNESS=$2 KANI_EXACT=yes KANI_ONLY='' KANI_EXCLUDE='' KANI_SHARD='' KANI_SHARDS='' KANI_NONE='' KANI_JOBS='' exec setsid sh "$here/kani.sh" ${KANI_ARGS:-}) < /dev/null > "$_log" 2>&1 &
		;;
	test)
		# shellcheck disable=SC2086
		(cd "$_d" && exec setsid cargo test --locked -p "$1" ${MUTANTS_CARGO_FLAGS:-} -- ${2:+"$2"}) < /dev/null > "$_log" 2>&1 &
		;;
	build)
		# shellcheck disable=SC2086
		(cd "$_d" && exec setsid cargo check --locked -p "$1" --all-targets ${MUTANTS_CARGO_FLAGS:-}) < /dev/null > "$_log" 2>&1 &
		;;
	make)
		# shellcheck disable=SC2086
		(cd "$_d" && exec setsid make "$1") < /dev/null > "$_log" 2>&1 &
		;;
	*)
		set +f
		return 3
		;;
	esac
	_p=$!
	: > "$tmp/pgid.$_p"
	_w=
	if [ "${_tmo:-0}" -gt 0 ]; then
		# shellcheck disable=SC2016  # the watcher's own script
		(exec setsid sh -c 'sleep "$1"; : > "$2"; kill -TERM "-$3" 2> /dev/null; sleep 5; kill -KILL "-$3" 2> /dev/null' sh "$_tmo" "$tmp/late.$_p" "$_p") < /dev/null > /dev/null 2>&1 &
		_w=$!
		: > "$tmp/pgid.$_w"
	fi
	# The shell reports a child that a signal ended with a line such as
	# "Terminated" on its stderr: not in the output.
	wait "$_p" 2> /dev/null
	_rc=$?
	_late=
	[ ! -e "$tmp/late.$_p" ] || _late=1
	kill -KILL "-$_p" 2> /dev/null
	if [ -n "$_w" ]; then
		# The watcher itself first: until it has made its session it has
		# no group, and wait would wait out its limit. Once it is gone it
		# starts nothing more, and its group's KILL takes what it started.
		kill -KILL "$_w" 2> /dev/null
		kill -KILL "-$_w" 2> /dev/null
		wait "$_w" 2> /dev/null
		rm -f "$tmp/pgid.$_w" "$tmp/late.$_p"
	fi
	rm -f "$tmp/pgid.$_p"
	set +f
	if [ -n "$_late" ]; then
		run_late="no answer in $_tmo s"
		return 4
	fi
	# A kani check answers for its harness only when Kani says that it
	# checked that harness, once, and no other: a `Checking harness
	# NAME...` line for each (Kani 0.68.0's harness_runner.rs, at the
	# start of a line or after `Thread N: `; `Autoharness: Checking
	# function ...` for a harness Kani made). A filter in a Cargo.toml's
	# kani flags (`harness = "..."`), which Kani puts before the command
	# line's, adds another harness that kani.sh cannot see, and its
	# failure would read as a kill; so does a package selection there
	# (the run stops before any check on one in KANI_FLAGS, KANI_ARGS or
	# the manifest Kani reads, so this count is a second guard), which
	# checks the harness of that name in another crate too, under the
	# same line; --quiet or
	# --log-file in KANI_ARGS print no such line, and a pass would then
	# say nothing of the harness.
	if [ "$_kind" = kani ] && [ "$_rc" -le 128 ]; then
		_oth=$(awk -v h="Checking harness $2..." '{ sub(/^Thread [0-9]+: /, "") } /^(Autoharness: )?Checking / && $0 != h { print; exit }' "$_log")
		if [ -n "$_oth" ]; then
			run_err="checked another harness too, \`$_oth\` (a filter in a Cargo.toml's kani flags?), so its answer is not $2's alone"
			return 7
		fi
		_n=$(awk -v h="Checking harness $2..." '{ sub(/^Thread [0-9]+: /, "") } $0 == h { n++ } END { print n + 0 }' "$_log")
		if [ "$_n" -gt 1 ]; then
			run_err="checked $2 $_n times (a package selection in a Cargo.toml's kani flags?), so its answer is not one crate's $2 alone"
			return 7
		fi
		if [ "$_n" -eq 0 ] &&
			{ [ "$_rc" -eq 0 ] || grep -q '^VERIFICATION:- FAILED' "$_log"; }; then
			run_err="printed no \`Checking harness $2...\` line (--quiet or --log-file in KANI_ARGS?), so nothing says that it checked $2"
			return 7
		fi
	fi
	if [ "$_rc" -eq 0 ]; then
		[ "$_kind" != test ] || grep -Eq '^test result: ok\. [1-9][0-9]* passed' "$_log" || return 5
		return 0
	fi
	# A signal that was not the limit's (the out-of-memory killer's, say)
	# ended it: no refusal, whatever the kind, and the reason goes last
	# in its log, where first finds it.
	if [ "$_rc" -gt 128 ]; then
		echo "error: mutants: a signal ended the check (status $_rc), not its limit" >> "$_log"
		return 6
	fi
	# Kani prints VERIFICATION:- FAILED for ends that are no verdict on
	# the harness (Kani 0.68.0's call_cbmc.rs, each line at the start of
	# a line): its own harness timeout (--harness-timeout) ran out, a
	# timeout like the runner's; CBMC ran out of memory or failed, which
	# says no more than a signal would.
	if [ "$_kind" = kani ]; then
		if grep -q '^CBMC timed out\.' "$_log"; then
			run_late="no answer within Kani's own harness timeout (CBMC timed out)"
			return 4
		fi
		_cb=$(awk '/^CBMC (appears to have run out of memory|failed with status)/ { print; exit }' "$_log")
		if [ -n "$_cb" ]; then
			case $_cb in *memory*) _cb="CBMC ran out of memory" ;; esac
			echo "error: mutants: $_cb, as Kani reports: no verdict" >> "$_log"
			return 6
		fi
	fi
	# The kind's own line, at the start of a line: a compiler error that
	# quotes it (compile_error!) is no kill.
	case $_kind in
	verus) grep -Eq '^verification results:: [0-9]+ verified, [1-9][0-9]* errors?' "$_log" && return 1 ;;
	kani) grep -q '^VERIFICATION:- FAILED' "$_log" && return 1 ;;
	test) grep -q '^test result: FAILED' "$_log" && ! grep -q '^error: could not compile' "$_log" && return 1 ;;
	build) grep -q '^error: could not compile' "$_log" && return 1 ;;
	make) return 1 ;;
	esac
	return 3
}

# first LOG CHECK: the line of LOG that says why: the runner's own
# (`error: mutants:`, which run adds) when there is one; for a test or
# kani check the first panic or failed check, unless cargo could not
# compile, a failed check with the file:line Kani puts under it (Kani
# 0.68.0's cbmc_property_renderer.rs: ` File: "F", line N, in FN`), and
# the verdict (`VERIFICATION:- FAILED`, `test result: FAILED`) only when
# neither comes, wherever it stands (kani.sh under KANI_FAIL_PATTERN
# prints it before the tail that holds the failed check);
# else the first error line with the file:line rustc puts under it. The
# line, its blanks squeezed, is cut to 240 characters before the
# file:line goes after it, so that a long one keeps its place.
first() {
	awk -v kind="${2%% *}" '
		m == "" && /^error: mutants: / { m = $0 }
		/^error: could not compile/ { cc = 1 }
		e == "" && /^error/ { e = $0; next }
		e != "" && l == "" && /^ *--> / { l = $0; sub(/^ *--> /, "", l) }
		fl && NR == fl + 1 && /^ *File: "[^"]*", line [0-9]+/ {
			kl = $0; sub(/^ *File: "/, "", kl)
			ln = kl; sub(/", line [0-9]+.*/, "", kl); sub(/^.*", line /, "", ln); sub(/[^0-9].*/, "", ln)
			kl = kl ":" ln
		}
		k == "" && (/panicked at/ || /Failed Checks:/) { k = $0; if (/Failed Checks:/) fl = NR }
		v == "" && (/VERIFICATION:- FAILED/ || /test result: FAILED/) { v = $0 }
		END {
			if (k == "") k = v
			if (e != "") { s = e; x = l }
			if (k != "" && (e == "" || ((kind == "test" || kind == "kani") && !cc))) { s = k; x = kl }
			if (m != "") { s = m; x = "" }
			if (s == "") { s = "(no error line)"; x = "" }
			gsub(/[ \t]+/, " ", s)
			s = substr(s, 1, 240)
			if (x != "") s = s " (" x ")"
			print s
		}' "$1"
}

# --- the run ----------------------------------------------------------------
# sums DIR: a line for each file under DIR, `CRC SIZE ./PATH`, sorted;
# others DIR: every other path (directories, links), `l ./PATH<US>TARGET`
# for each link, and `m MODE ./PATH` for each path but links, sorted.
sums() { (cd "$1" && find . -type f -exec cksum {} +) | LC_ALL=C sort; }
others() {
	# shellcheck disable=SC2016  # the inner shell's program
	(cd "$1" && {
		find . ! -type f
		find . -type l -exec sh -c 'for p; do printf "l %s\037%s\n" "$p" "$(readlink "$p")"; done' sh {} +
		find . ! -type l -exec stat -c 'm %a %n' {} +
	}) | LC_ALL=C sort
}

# linked TREE PATH: whether a directory above PATH (./A/B) in TREE is a
# link.
linked() {
	_up=$(dirname "$2")
	while [ "$_up" != . ] && [ "$_up" != / ]; do
		[ ! -L "$1/$_up" ] || return 0
		_up=$(dirname "$_up")
	done
	return 1
}

# clean TREE STATE: puts TREE back as the unmutated tree has it, after a
# mutant and its checks: a file with another name and a link that tree
# lacks or that points elsewhere go first, a path a check created goes, a
# file the mutant or a check changed or deleted comes back from the
# pristine copy (with cat, so its time is new and cargo builds it again),
# and TREE is then checked against that copy.
clean() {
	_t=$1 _st=$2
	# A file with more than one name is a hard link a check made, maybe
	# to a file out of TREE (the copies have none: tar writes each file
	# alone): it goes before anything is written, so that neither a
	# restore below nor the next mutant writes through it, and the
	# unmutated tree's file comes back below. That takes an untracked
	# one too (a build's output that cargo links into deps/ when its
	# target directory is in TREE), which would go below anyway, as a
	# path a check created.
	(cd "$_t" && find . -type f -links +1) > "$_st/hard" || return 1
	while IFS= read -r _p; do
		rm -f "${_t:?}/$_p" || return 1
	done < "$_st/hard"
	others "$_t" > "$_st/others" || return 1
	# The links first, before anything is written: a link the unmutated
	# tree lacks, or one that points elsewhere, goes, and what that tree
	# has at its path comes back from the pristine copy (a directory with
	# its files), so that no write below goes through a link out of
	# TREE. Parents sort before their paths (US sorts before /), so a
	# directory comes back before a link in it; one whose parent is gone
	# comes back with it, below. A path below a link that came back is
	# left alone: it is the link's target, which may be out of TREE, and
	# not a path of TREE.
	grep '^l ' "$_st/others" > "$_st/links"
	LC_ALL=C comm -3 "$tmp/pristine.links" "$_st/links" | sed "s/^$tab//" | cut -c 3- | cut -d "$us" -f 1 | awk '!seen[$0]++' > "$_st/relink"
	if [ -s "$_st/relink" ]; then
		while IFS= read -r _p; do
			! linked "$_t" "$_p" || continue
			rm -rf "${_t:?}/$_p" || return 1
			[ -d "$_t/$(dirname "$_p")" ] || continue
			if [ -e "$tmp/pristine/$_p" ] || [ -L "$tmp/pristine/$_p" ]; then
				(cd "$tmp/pristine" && cp -RP "$_p" "$_t/$_p") || return 1
			fi
		done < "$_st/relink"
		others "$_t" > "$_st/others" || return 1
	fi
	LC_ALL=C comm -13 "$tmp/pristine.others" "$_st/others" | grep -v '^[lm] ' > "$_st/extra"
	sums "$_t" > "$_st/sums" || return 1
	LC_ALL=C comm -13 "$tmp/pristine.sums" "$_st/sums" | cut -d ' ' -f 3- > "$_st/changed"
	# A file the unmutated tree lacks goes; one it has is restored below.
	while IFS= read -r _p; do
		[ -f "$tmp/pristine/$_p" ] || [ -d "$tmp/pristine/$_p" ] || printf '%s\n' "$_p" >> "$_st/extra"
	done < "$_st/changed"
	while IFS= read -r _p; do
		rm -rf "${_t:?}/$_p" || return 1
	done < "$_st/extra"
	# What the unmutated tree has and TREE lacks or holds otherwise.
	(cd "$tmp/pristine" && LC_ALL=C comm -23 "$tmp/pristine.others" "$_st/others" | grep -v '^[lm] ' | while IFS= read -r _p; do
		[ -e "$_t/$_p" ] || [ -L "$_t/$_p" ] || cp -RP "$_p" "$_t/$_p" || exit 1
	done) || return 1
	LC_ALL=C comm -23 "$tmp/pristine.sums" "$_st/sums" | cut -d ' ' -f 3- | while IFS= read -r _p; do
		mkdir -p "$(dirname "$_t/$_p")" && cat "$tmp/pristine/$_p" > "$_t/$_p" || exit 1
	done || return 1
	# Each path's mode, as the unmutated tree has it.
	others "$_t" > "$_st/others" || return 1
	LC_ALL=C comm -23 "$tmp/pristine.others" "$_st/others" | grep '^m ' | cut -c 3- | while IFS= read -r _l; do
		chmod "${_l%% *}" "$_t/${_l#* }" || exit 1
	done || return 1
	sums "$_t" | cmp -s - "$tmp/pristine.sums" && others "$_t" | cmp -s - "$tmp/pristine.others"
}

nidx=$(wc -l < "$tmp/index" | tr -d ' ')
snap=
if [ "$nidx" -gt 0 ]; then
	# A copy of the tracked tree as the working tree has it.
	# An empty answer is a tree with no change; a stash that fails is no
	# copy, and HEAD would stand in for a working tree nobody checked.
	# The index is refreshed first, as git status would: git stash create
	# (git 2.56.1) takes a file whose time alone changed for a change,
	# then finds none in it and exits 1 with nothing said.
	git update-index -q --refresh > /dev/null 2>&1 || :
	snap=$(GIT_AUTHOR_NAME=mutants GIT_AUTHOR_EMAIL=mutants@localhost GIT_COMMITTER_NAME=mutants GIT_COMMITTER_EMAIL=mutants@localhost git stash create 2> "$tmp/stash.err") || {
		echo "mutants: git stash create fails, so the working tree cannot be copied: $(head -n 1 "$tmp/stash.err")" >&2
		exit 2
	}
	[ -n "$snap" ] || snap=HEAD
	# Checked out as a checkout would write it, not with git archive,
	# whose export-ignore and export-subst would drop or change files.
	mkdir -p "$tmp/pristine" || exit 2
	if ! GIT_INDEX_FILE=$tmp/index.git git read-tree "$snap" 2> "$tmp/copy.err" ||
		! GIT_INDEX_FILE=$tmp/index.git git checkout-index -a -f --prefix="$tmp/pristine/" 2> "$tmp/copy.err" ||
		! (cd "$tmp/pristine" && tar -cf "$tmp/tree.tar" .) 2> "$tmp/copy.err"; then
		echo "mutants: cannot copy the tree of $snap: $(head -n 1 "$tmp/copy.err")" >&2
		exit 2
	fi
	if ! { sums "$tmp/pristine" > "$tmp/pristine.sums" && others "$tmp/pristine" > "$tmp/pristine.others"; } ||
		! { grep '^l ' "$tmp/pristine.others" > "$tmp/pristine.links" || [ $? -eq 1 ]; }; then
		echo "mutants: cannot read the copy of the tree" >&2
		exit 2
	fi
fi
tree=$(git rev-parse "$commit^{tree}")
[ -z "$snap" ] || [ "$snap" = HEAD ] || tree=$(git rev-parse "$snap^{tree}")
head="$commit (tree $tree)"
[ -z "$snap" ] || [ "$snap" = HEAD ] || head="$commit with changes not committed (tree $tree)"

# --- what the checks take ---------------------------------------------------
# A check answers for the crate it names, and for the test, module or
# harness its line names, in its own copy, built in that copy's target
# directory (CARGO_TARGET_DIR, which each copy sets). A setting that
# would have it answer for another crate, test, module or harness too,
# read a tree outside its copy or build where the copies meet stops the
# run here, before any check, with exit 2; only the settings of the
# kinds of check that run in this run (or this shard: the index holds
# the shard's mutants alone by now) count.
#
# The tree first. Each copy holds the links the tree tracks, and no
# mutant edits one or anything below one (FILE is a tracked file, and
# git tracks nothing below a link). A link that leads into the tree
# leads, from a copy, into that copy; one that leads to the same place
# outside, such as an absolute path elsewhere, reads there what the
# port's own run reads, the same for each mutant. Two kinds cannot go
# to a copy. One that leads elsewhere from a copy than from the port (a
# target that climbs above the tree's top, a `..` part counted from the
# link's directory, or one that leaves the tree through other links,
# followed on the disk): its check would read in a copy what the port's
# run does not. And one that leads into the port's own tree (an
# absolute path there, also through links outside the tree): a check
# would read the port's files through it, and not the mutant, by a
# --manifest-path, a workspace member or a path dependency.
#
# In the cargo flags a check takes (MUTANTS_CARGO_FLAGS for test and
# build checks, VERUS_CARGO_FLAGS for verus checks, KANI_FLAGS and
# KANI_ARGS for kani checks): a package selection, which cargo adds to
# the -p of the named crate, so that a test of the same name in another
# crate, or its proof, would refuse the mutant in its place (clap reads
# short flags in a cluster, so also a p in a word such as -vp, before
# the first j, Z or F, after which the rest of the word is that flag's
# value); --target-dir, which beats CARGO_TARGET_DIR, so that copies
# would build in one directory (a target-dir in a --config word does
# not: cargo takes CARGO_TARGET_DIR before any configuration,
# GlobalContext::target_dir in cargo 0.99.0); a --manifest-path that is
# absolute or has a `..` part, which names a manifest outside the copy,
# so that the check would read the port's tree and not the mutant; a
# `--`, after which cargo hands the words to the program the check runs
# (the test binary its filter goes to, Verus after the module its line
# names), so that a test or a module the line does not name would run
# too. In MUTANTS_CARGO_FLAGS also a word that is neither an option nor
# the value of one: cargo test takes it as its test name, a second
# filter beside the line's (cargo check takes none, so the same holds
# there). The options whose value is the next word are cargo 0.99.0's
# for test and check: -F, -j and -Z, last in a cluster, and --bench,
# --bin, --color, --config, --example, --features, --jobs,
# --message-format, --profile, --target and --test (--package,
# --exclude, --target-dir and --manifest-path are dealt with above). A
# word that begins with - is read as an option even there.
#
# In the Verus flags of a verus check (VERUS_FLAGS, after the module its
# line names): --verify-root, --verify-module, --verify-only-module and
# --verify-function, which add to or narrow what Verus verifies
# (user_filter.rs at Verus 8bf68ee takes the modules of all of them
# together), so that another module's failure would read as the
# mutant's; --no-verify, with which nothing is verified and every
# mutant survives. Verus reads its options with getopts, which takes
# whole names alone, as clap does for cargo and Kani (neither infers a
# long name from its start), so the words compared are the whole ones.
#
# A kani check also takes no --harness in its flags (it runs the
# harness it names alone), no --manifest-path at all (KANI_MANIFEST
# names the manifest, and kani.sh passes it), no KANI_MANIFEST outside
# the copy, and none of the keys package, workspace, exclude, target-dir
# and manifest-path in the kani flags of the manifest Kani reads:
# KANI_MANIFEST, else the Cargo.toml where the check runs. Kani 0.68.0
# reads the tables workspace.metadata.kani.flags,
# package.metadata.kani.flags and kani.flags of that manifest alone
# (args_toml.rs), and turns each key K into the word --K (with its
# value after it, or after `=` in the key itself, as clap reads
# `--package=x`), before the command line's: a package there adds a
# crate to kani.sh's -p, a workspace or an exclude there selects
# packages too (clap refuses both beside that -p, so the check would
# fail on the unmutated copy), and a target-dir and a manifest-path
# there beat the copy's. A manifest that cannot be read as TOML stops
# the run too, since nothing then says what its kani flags hold. A
# mutant may edit that manifest, so each mutant's copy is read again,
# before any of its kani checks runs (kanimut).

# outside PATH: PATH is absolute or has a `..` part, so it may name a
# file outside the copy.
outside() {
	case $1 in /*) return 0 ;; esac
	case /$1/ in */../*) return 0 ;; esac
	return 1
}

# flagwhy NAME WORDS [MODE]: why the cargo flags WORDS, NAME's value,
# cannot go to a check, empty when they can; MODE kani: those of a kani
# check; test: those of a test or build check, where a word that is
# neither an option nor an option's value is cargo test's test name.
# The words as run splits them.
flagwhy() {
	_n=$1 _k=${3:-} _mp='' _v=''
	set -f
	# shellcheck disable=SC2086
	set -- $2
	set +f
	for _w in "$@"; do
		if [ -n "$_mp" ]; then
			_mp=
			outside "$_w" || continue
			echo "$_n gives --manifest-path $_w, a manifest outside the copy: the check would read the port's tree, not the mutant"
			return
		fi
		if [ -n "$_v" ]; then
			_v=
			case $_w in -*) ;; *) continue ;; esac
		fi
		case $_w in
		--)
			echo "$_n gives --, after which cargo hands the words to the program the check runs: a check runs the test or the module its line names alone, and another's refusal would read as the mutant's"
			return
			;;
		--package | --package=* | --workspace | --all | --exclude | --exclude=*)
			echo "$_n selects packages ($_w): a check runs the crate it names alone, and another crate's refusal would read as the mutant's"
			return
			;;
		--target-dir | --target-dir=*)
			echo "$_n sets the target directory ($_w): each copy builds in its own, and copies that share one read each other's builds"
			return
			;;
		--harness | --harness=*)
			[ "$_k" = kani ] || continue
			echo "$_n names a harness ($_w): a kani check runs the harness it names alone"
			return
			;;
		--manifest-path | --manifest-path=*)
			if [ "$_k" = kani ]; then
				echo "$_n gives a manifest ($_w): KANI_MANIFEST names the manifest of a kani check"
				return
			fi
			case $_w in
			*=*)
				outside "${_w#*=}" || continue
				echo "$_n gives $_w, a manifest outside the copy: the check would read the port's tree, not the mutant"
				return
				;;
			*) _mp=1 ;;
			esac
			;;
		--bench | --bin | --color | --config | --example | --features | --jobs | --message-format | --profile | --target | --test)
			_v=1
			;;
		--*) ;;
		-?*)
			# The short flags up to the first one that takes a value.
			_c=${_w#-}
			_c=${_c#"${_c%%[jZFp]*}"}
			case $_c in
			p*)
				echo "$_n selects packages ($_w): a check runs the crate it names alone, and another crate's refusal would read as the mutant's"
				return
				;;
			[jZF]) _v=1 ;;
			esac
			;;
		*)
			[ "$_k" = test ] || continue
			echo "$_n gives $_w, a word that is neither an option nor an option's value, which cargo test takes as a test name: a test check runs the tests its line names alone, and another test's refusal would read as the mutant's"
			return
			;;
		esac
	done
}

# verusflagwhy WORDS: why the Verus flags WORDS (VERUS_FLAGS) cannot go
# to a verus check, empty when they can. The words as run splits them.
verusflagwhy() {
	set -f
	# shellcheck disable=SC2086
	set -- $1
	set +f
	for _w in "$@"; do
		case $_w in
		--verify-root | --verify-module | --verify-module=* | --verify-only-module | --verify-only-module=* | --verify-function | --verify-function=*)
			echo "VERUS_FLAGS selects what Verus verifies (${_w%%=*}): a verus check verifies the module its line names, and another module's failure would read as the mutant's"
			return
			;;
		--no-verify)
			echo "VERUS_FLAGS gives --no-verify: a verus check would verify nothing, and every mutant would survive it"
			return
			;;
		esac
	done
}

# resolved LINK TARGET: where LINK, a link to TARGET, ends on the disk,
# followed through every link (readlink -f); for one whose end is not
# there, the directory its target names, followed; fails when that is
# not there either.
resolved() {
	readlink -f "$1" 2> /dev/null && return
	case $2 in
	/*) _rd=$(dirname "$2") ;;
	*) _rd=$(dirname "$1")/$(dirname "$2") ;;
	esac
	(cd -P "$_rd" 2> /dev/null && pwd -P)
}

# linkwhy: why the links the tree tracks cannot go to a copy, empty when
# they can (`--- what the checks take ---` above): the first one whose
# target climbs above the tree's top (counted from its directory), that
# ends, followed from the unmutated copy, outside that copy and
# elsewhere than from the port, or that ends in the port's own tree. A
# link that ends nowhere from the copy reads nothing there, and nothing
# is written through it. The links as others lists them for the
# unmutated copy (`l ./PATH<US>TARGET`, sorted).
linkwhy() {
	_lw="a check would read in a copy what the port's own run does not"
	_far=$(LC_ALL=C awk -F "$us" '
		$2 !~ /^\// {
			p = substr($1, 5)
			d = split(p, a, "/") - 1
			n = split($2, b, "/")
			for (i = 1; i <= n; i++) {
				if (b[i] == "..") {
					if (--d < 0) { print p " -> " $2; exit }
				} else if (b[i] != "." && b[i] != "") d++
			}
		}' "$tmp/pristine.links")
	if [ -n "$_far" ]; then
		echo "the tree tracks a link that leads elsewhere from a copy than from the port ($_far): $_lw"
		return
	fi
	_top=$(cd -P "$tmp/pristine" && pwd -P) || return
	_port=$(pwd -P)
	while IFS="$us" read -r _p _t; do
		_p=${_p#l ./}
		_r=$(resolved "$tmp/pristine/$_p" "$_t") || continue
		case $_r/ in
		"$_top"/*) continue ;;
		"$_port"/*)
			echo "the tree tracks a link into the port's own tree ($_p -> $_t): a check that reads through it reads the port's files, not the mutant"
			return
			;;
		esac
		if [ "$_r" != "$(resolved "$_port/$_p" "$_t")" ]; then
			echo "the tree tracks a link that leads elsewhere from a copy than from the port ($_p -> $_t): $_lw"
			return
		fi
	done < "$tmp/pristine.links"
}

# kaniflags MANIFEST: exit 1, printing `line N sets KEY`, when MANIFEST
# sets package, workspace, exclude, target-dir or manifest-path in a
# table of kani flags Kani reads, in any form TOML has (a table header,
# dotted or quoted keys, an inline table, a key that carries its value
# after `=`, as `"package=x"`, which Kani makes the word --package=x);
# exit 2, printing `line N: WHAT`, when it cannot
# be read as TOML; 0 otherwise. A reader of TOML's syntax and no more:
# headers, keys, strings of each kind (a key's escapes decoded),
# arrays, inline tables, comments, other values up to their end. A quoted
# key's dot is no separator, so it stands as \001 in the paths.
kaniflags() {
	LC_ALL=C awk -v q="'" -v bq='`' '
	function fail(m) { printf "line %d: %s\n", ln, m; exit 2 }
	function chk(k) {
		if (k ~ /^(workspace\.metadata\.kani|package\.metadata\.kani|kani)\.flags\.(package|workspace|exclude|target-dir|manifest-path)(\.|\[|=|$)/) {
			printf "line %d sets %s\n", ln, k
			exit 1
		}
	}
	function sp(   c) {
		for (;;) { c = substr(S, P, 1); if (c != " " && c != "\t") return; P++ }
	}
	function comment() { while (P <= N && substr(S, P, 1) != "\n") P++ }
	function blank(   c) {
		for (;;) {
			c = substr(S, P, 1)
			if (c == " " || c == "\t" || c == "\r") P++
			else if (c == "\n") { P++; ln++ }
			else if (c == "#") comment()
			else return
		}
	}
	function eol(   c) {
		sp()
		if (substr(S, P, 1) == "#") comment()
		c = substr(S, P, 1)
		if (c == "\r" && substr(S, P + 1, 1) == "\n") { P++; c = "\n" }
		if (c == "\n") { P++; ln++; return }
		if (P <= N) fail("more on the line after a value or a table header")
	}
	function hex(s,   i, d, v) {
		v = 0
		for (i = 1; i <= length(s); i++) {
			d = index("0123456789abcdef", tolower(substr(s, i, 1)))
			if (d == 0) fail("an escape that is not hex")
			v = v * 16 + d - 1
		}
		return v
	}
	function bstr(   s, c, e, n, v) {
		P++
		s = ""
		for (;;) {
			if (P > N) fail("a string with no end")
			c = substr(S, P, 1)
			if (c == "\n") fail("a line break in a one-line string")
			if (c == "\"") { P++; return s }
			if (c != "\\") { s = s c; P++; continue }
			e = substr(S, P + 1, 1)
			n = 0
			if (e == "x") n = 2
			else if (e == "u") n = 4
			else if (e == "U") n = 8
			if (n) {
				if (length(substr(S, P + 2, n)) != n) fail("a string with no end")
				v = hex(substr(S, P + 2, n))
				if (v >= 32 && v < 127) s = s substr(ASC, v - 31, 1)
				else s = s "\002"
				P += 2 + n
			} else {
				if (e == "\"" || e == "\\") s = s e
				else s = s "\002"
				P += 2
			}
		}
	}
	function lstr(   j, s) {
		P++
		j = index(substr(S, P), q)
		if (j == 0) fail("a string with no end")
		s = substr(S, P, j - 1)
		if (index(s, "\n")) fail("a line break in a one-line string")
		P += j
		return s
	}
	function mlb(   c) {
		P += 3
		for (;;) {
			if (P > N) fail("a string with no end")
			if (substr(S, P, 3) == "\"\"\"") {
				P += 3
				if (substr(S, P, 1) == "\"") P++
				if (substr(S, P, 1) == "\"") P++
				return
			}
			c = substr(S, P, 1)
			if (c == "\\") { P++; c = substr(S, P, 1) }
			if (c == "\n") ln++
			P++
		}
	}
	function mll(   j, s) {
		P += 3
		j = index(substr(S, P), q q q)
		if (j == 0) fail("a string with no end")
		s = substr(S, P, j - 1)
		ln += gsub(/\n/, "", s)
		P += j + 2
		if (substr(S, P, 1) == q) P++
		if (substr(S, P, 1) == q) P++
	}
	function key(   s, g, c, n) {
		s = ""
		n = 0
		for (;;) {
			sp()
			c = substr(S, P, 1)
			if (c == "\"") g = bstr()
			else if (c == q) g = lstr()
			else {
				g = ""
				while (substr(S, P, 1) ~ /^[A-Za-z0-9_-]$/) { g = g substr(S, P, 1); P++ }
				if (g == "") fail("no key where one belongs")
			}
			gsub(/\./, "\001", g)
			if (n++) s = s "." g
			else s = g
			sp()
			if (substr(S, P, 1) != ".") return s
			P++
		}
	}
	function val(k,   c, j, t) {
		chk(k)
		sp()
		c = substr(S, P, 1)
		if (substr(S, P, 3) == "\"\"\"") { mlb(); return }
		if (substr(S, P, 3) == q q q) { mll(); return }
		if (c == "\"") { bstr(); return }
		if (c == q) { lstr(); return }
		if (c == "{") {
			P++
			for (;;) {
				blank()
				if (substr(S, P, 1) == "}") { P++; return }
				j = key()
				sp()
				if (substr(S, P, 1) != "=") fail("no = after the key " j)
				P++
				val(k "." j)
				blank()
				c = substr(S, P, 1)
				P++
				if (c == "}") return
				if (c != ",") fail("no , or } after a value in an inline table")
			}
		}
		if (c == "[") {
			P++
			for (;;) {
				blank()
				if (substr(S, P, 1) == "]") { P++; return }
				val(k "[]")
				blank()
				c = substr(S, P, 1)
				P++
				if (c == "]") return
				if (c != ",") fail("no , or ] after a value in an array")
			}
		}
		t = P
		while (P <= N && index(" \t\r\n,]}#", substr(S, P, 1)) == 0) P++
		if (P == t) fail("no value after =")
		# A date, then its time after one space.
		if (substr(S, t, P - t) ~ /^[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]$/ && substr(S, P, 1) == " " && substr(S, P + 1, 1) ~ /^[0-9]$/) {
			P++
			while (P <= N && index(" \t\r\n,]}#", substr(S, P, 1)) == 0) P++
		}
	}
	BEGIN { ASC = " !\"#$%&" q "()*+,-./0123456789:;<=>?@ABCDEFGHIJKLMNOPQRSTUVWXYZ[\\]^_" bq "abcdefghijklmnopqrstuvwxyz{|}~" }
	{ S = S $0 "\n" }
	END {
		N = length(S)
		P = 1
		ln = 1
		h = ""
		for (;;) {
			blank()
			if (P > N) exit 0
			if (substr(S, P, 1) == "[") {
				a = (substr(S, P + 1, 1) == "[") ? 1 : 0
				P += 1 + a
				h = key()
				sp()
				if (substr(S, P, 1 + a) != (a ? "]]" : "]")) fail("a table header with no ]")
				P += 1 + a
				chk(h)
				if (a) h = h "[]"
				eol()
				continue
			}
			k = key()
			sp()
			if (substr(S, P, 1) != "=") fail("no = after the key " k)
			P++
			if (h == "") val(k)
			else val(h "." k)
			eol()
		}
	}' "$1"
}

# takes KIND: a check of KIND runs.
takes() {
	case " $kinds " in *" $1 "*) return 0 ;; esac
	return 1
}

# km: the manifest Kani reads, where a kani check runs.
km=${KANI_MANIFEST:-Cargo.toml}
kmwhy="among the kani flags Kani puts before kani.sh's: a kani check takes no package selection (package, workspace, exclude: it runs the harness of the crate it names alone), target-dir or manifest-path (it runs in its copy, built in that copy's directory) from them"
kinds=
if [ "$nidx" -gt 0 ]; then
	kinds=$(while IFS="$us" read -r _ _ _ _ ckill cpass _; do
		case $ckill in equivalent:*) ;; *) printf '%s\n' "$ckill" ;; esac
		[ -z "$cpass" ] || passes "$cpass"
	done < "$tmp/index" | awk '{ print $1 }' | sort -u | tr '\n' ' ')
	w=$(linkwhy)
	if [ -z "$w" ] && { takes test || takes build; }; then
		w=$(flagwhy MUTANTS_CARGO_FLAGS "${MUTANTS_CARGO_FLAGS:-}" test)
	fi
	if [ -z "$w" ] && takes verus; then
		w=$(flagwhy VERUS_CARGO_FLAGS "${VERUS_CARGO_FLAGS:-}")
		[ -n "$w" ] || w=$(verusflagwhy "${VERUS_FLAGS:-}")
	fi
	if [ -z "$w" ] && takes kani; then
		w=$(flagwhy KANI_FLAGS "${KANI_FLAGS:-}" kani)
		[ -n "$w" ] || w=$(flagwhy KANI_ARGS "${KANI_ARGS:-}" kani)
		if [ -z "$w" ] && outside "${KANI_MANIFEST:-}"; then
			w="KANI_MANIFEST names a manifest outside the copy ($KANI_MANIFEST): a kani check would read the port's tree, not the mutant"
		fi
		if [ -z "$w" ] && [ -f "$tmp/pristine/$km" ]; then
			hit=$(kaniflags "$tmp/pristine/$km")
			case $? in
			0) ;;
			1) w="$km, $hit, $kmwhy" ;;
			*) w="cannot read $km as TOML, so what its kani flags select is not known: $hit" ;;
			esac
		fi
	fi
	[ -z "$w" ] || { echo "mutants: $w" >&2; exit 2; }
fi

# kanimut TREE KILL PASS: why the kani checks of a mutant, its KILL check
# and its PASS checks, cannot run on it in TREE, empty when they can (or
# when it has none): the manifest Kani reads, as the mutant left it, sets
# a key a kani check cannot take among its kani flags, or cannot be read
# as TOML (`--- what the checks take ---` above).
kanimut() {
	{
		printf '%s\n' "$2"
		[ -z "$3" ] || passes "$3"
	} | grep -q '^kani ' || return 0
	[ -f "$1/$km" ] || return 0
	_h=$(kaniflags "$1/$km")
	case $? in
	0) ;;
	1) echo "$km, as the mutant leaves it, $_h, $kmwhy" ;;
	*) echo "cannot read $km as TOML as the mutant leaves it, so what its kani flags select is not known: $_h" ;;
	esac
}

# copy J: the Jth copy's directory, made on first use.
copy() {
	_c=$tmp/copy$1
	if [ ! -d "$_c/tree" ]; then
		mkdir -p "$_c/tree" "$_c/state" && tar -xf "$tmp/tree.tar" -C "$_c/tree" || return 1
	fi
	printf '%s\n' "$_c"
}

# control J: on copy J, which worker J goes on with, each distinct check
# of the mutants of index.J once, with no limit (the first build is the
# long one, and the check's own timeout holds), then each once more, in
# the same order, after all of them ran; each must pass both times, else
# exit 2. Each copy runs its own, in its own CARGO_TARGET_DIR: a check
# whose answer turns on what an earlier passing run left outside the
# copy (there, or elsewhere) would refuse a mutant it never read, and
# its confirmation right after, in the state that refusal left, could
# pass. Such a check fails here, before any mutant of its copy, also in
# a copy whose worker never ran another's check.
control() {
	_j=$1
	_on="the unmutated copy"
	[ "$jobs" -eq 1 ] || _on="the unmutated copy of job $_j"
	_c=$(copy "$_j") || { echo "mutants: cannot copy the tree" >&2; exit 2; }
	# A build directory of the copy's own, where the environment names
	# one: cargo would put every copy's intermediate files there, under
	# one lock (CARGO_BUILD_BUILD_DIR, build.build-dir in cargo 0.99.0).
	[ -z "${CARGO_BUILD_BUILD_DIR:-}" ] || export CARGO_BUILD_BUILD_DIR="$_c/build"
	while IFS="$us" read -r _ _ _ _ ckill cpass _; do
		case $ckill in equivalent:*) ;; *) printf '%s\n' "$ckill" ;; esac
		[ -z "$cpass" ] || passes "$cpass"
	done < "$tmp/index.$_j" | awk '!seen[$0]++' > "$tmp/checks.$_j"
	for round in 1 2; do
		while IFS= read -r ch; do
			CARGO_TARGET_DIR=$_c/target _tmo=0 run "$_c/tree" "$ch" "$tmp/control.log.$_j"
			rc=$?
			if [ "$round" -eq 2 ] && [ "$rc" -ne 0 ]; then
				if [ "$rc" -eq 5 ]; then
					why="runs no test"
				elif [ "$rc" -eq 4 ]; then
					why="gives $run_late"
				elif [ "$rc" -eq 7 ]; then
					why=$run_err
				else
					why="fails: $(first "$tmp/control.log.$_j" "$ch")"
				fi
				echo "mutants: $ch passes on $_on, but run there again, after each check ran once, it $why: a check gives one answer on one tree, else a kill it confirms may not be the mutant's (state it or another check keeps outside the copy?)" >&2
				tail -n 40 "$tmp/control.log.$_j" >&2
				exit 2
			fi
			if [ "$rc" -eq 5 ]; then
				echo "mutants: $ch runs no test on $_on (its filter matches none?)" >&2
				exit 2
			fi
			if [ "$rc" -eq 4 ]; then
				echo "mutants: $ch gives $run_late on $_on" >&2
				tail -n 40 "$tmp/control.log.$_j" >&2
				exit 2
			fi
			if [ "$rc" -eq 7 ]; then
				echo "mutants: $ch, on $_on, $run_err" >&2
				tail -n 40 "$tmp/control.log.$_j" >&2
				exit 2
			fi
			if [ "$rc" -ne 0 ]; then
				echo "mutants: $ch fails on $_on: $(first "$tmp/control.log.$_j" "$ch")" >&2
				tail -n 40 "$tmp/control.log.$_j" >&2
				exit 2
			fi
			[ "$round" -eq 2 ] || echo "control: $ch passes"
			# What a check wrote into the tree goes before the next one.
			clean "$_c/tree" "$_c/state" || { echo "mutants: cannot put the copy back after the control run of $ch" >&2; exit 2; }
		done < "$tmp/checks.$_j"
	done
}

if [ "$nidx" -gt 0 ]; then
	echo "mutants: at $head: $nidx mutants of $nlists lists"
	awk -F "$us" -v j="$jobs" -v t="$tmp" '{ i++; print > (t "/index." ((i - 1) % j + 1)) }' "$tmp/index"
	if [ "$jobs" -eq 1 ]; then
		control 1
	else
		# One control a copy, side by side as the workers run; each
		# copy's lines wait until all have ended, a line that several
		# print comes once, and a failure in any copy stops the run
		# once every copy's control has ended (the others run on to
		# their end, and their lines come first).
		w=1
		while [ "$w" -le "$jobs" ]; do
			if [ -s "$tmp/index.$w" ]; then
				control "$w" > "$tmp/control.out.$w" 2> "$tmp/control.err.$w" &
				pids="$pids $!"
			fi
			w=$((w + 1))
		done
		failed=
		for p in $pids; do wait "$p" || failed=1; done
		# Ended: none of these IDs is a control any more.
		pids=
		w=1
		while [ "$w" -le "$jobs" ]; do
			[ ! -f "$tmp/control.out.$w" ] || cat "$tmp/control.out.$w"
			w=$((w + 1))
		done | awk '!seen[$0]++'
		if [ -n "$failed" ]; then
			w=1
			while [ "$w" -le "$jobs" ]; do
				[ ! -s "$tmp/control.err.$w" ] || cat "$tmp/control.err.$w" >&2
				w=$((w + 1))
			done
			exit 2
		fi
	fi
	[ -z "$(cat "$tmp"/checks.*)" ] || echo "control: each check passes again, run after all of them"
fi

# fresh: in worker, before each check of a mutant but its first, the
# copy made again (put back, then mutated), so that no check sees what
# an earlier one wrote. mutate runs in a subshell, as in worker: it
# sets _c, which names the copy here.
fresh() {
	_n=$((_n + 1))
	[ "$_n" -gt 1 ] || return 0
	if ! clean "$_c/tree" "$_c/state" || ! (mutate "$_c/tree" "$k" "$_c/state" > /dev/null); then
		echo "FATAL${tab}cannot make $id/$mut again in copy $_j" >> "$tmp/results.$_j"
		return 1
	fi
}

# worker J: the mutants of index.J in copy J, one result line each to
# results.J as `K<TAB>OUTCOME<TAB>LINE`, echoed as it comes.
worker() {
	_j=$1
	_c=$(copy "$_j") || { echo "FATAL${tab}cannot copy the tree" >> "$tmp/results.$_j"; return; }
	export CARGO_TARGET_DIR="$_c/target"
	[ -z "${CARGO_BUILD_BUILD_DIR:-}" ] || export CARGO_BUILD_BUILD_DIR="$_c/build"
	while IFS="$us" read -r k id mut where kill pass src; do
		out='' _n=0
		if ! msg=$(mutate "$_c/tree" "$k" "$_c/state"); then
			out="BAD${tab}BAD $where $id/$mut: $msg"
		else
			msg=$(kanimut "$_c/tree" "$kill" "$pass")
			[ -z "$msg" ] || out="BAD${tab}BAD $where $id/$mut: $msg"
			if [ -z "$out" ] && [ -n "$pass" ]; then
				passes "$pass" > "$_c/state/passes"
				while IFS= read -r p; do
					fresh || return
					_tmo=$tmo run "$_c/tree" "$p" "$_c/state/log"
					case $? in
					0) ;;
					5) out="BAD${tab}BAD $where $id/$mut: $p runs no test (its filter matches none?)" ;;
					1)
						if [ "$src" = list ]; then
							out="BAD${tab}BAD $where $id/$mut: marked equivalent, but refused by $p, a KILL check of its list: $(first "$_c/state/log" "$p")"
						else
							out="BAD${tab}BAD $where $id/$mut: refused by $p, which the line says it passes: $(first "$_c/state/log" "$p")"
						fi
						;;
					3) out="BAD${tab}BAD $where $id/$mut: $p fails before it checks anything (the mutant does not build?): $(first "$_c/state/log" "$p")" ;;
					4) out="TIMEOUT${tab}TIMEOUT $id/$mut by $p: $run_late" ;;
					6) out="BAD${tab}BAD $where $id/$mut: $p did not finish: $(first "$_c/state/log" "$p")" ;;
					7) out="BAD${tab}BAD $where $id/$mut: $p $run_err" ;;
					esac
					[ -z "$out" ] || break
				done < "$_c/state/passes"
			fi
			if [ -z "$out" ]; then
				case $kill in
				equivalent:*) out="EQUIVALENT${tab}EQUIVALENT $id/$mut: ${kill#equivalent: }" ;;
				*)
					fresh || return
					_tmo=$tmo run "$_c/tree" "$kill" "$_c/state/log"
					case $? in
					0) out="SURVIVED${tab}SURVIVED $id/$mut by $kill: it passed" ;;
					5) out="BAD${tab}BAD $where $id/$mut: $kill runs no test (its filter matches none?)" ;;
					1)
						# Confirmed on the unmutated copy, at once, as
						# the mutant ran: its PASS checks again, in
						# their order, then the KILL check. A KILL check
						# that refuses that copy too refused what a
						# check left outside the copy (in
						# CARGO_TARGET_DIR, say), not the mutant; one
						# that passes there only because the refusal
						# used up such state is caught by the PASS
						# checks' run before it.
						_why=$(first "$_c/state/log" "$kill")
						if [ -n "$pass" ]; then
							while IFS= read -r p; do
								if ! clean "$_c/tree" "$_c/state"; then
									echo "FATAL${tab}cannot put back copy $_j to confirm the kill of $id/$mut" >> "$tmp/results.$_j"
									return
								fi
								_tmo=$tmo run "$_c/tree" "$p" "$_c/state/log2"
								case $? in
								0) ;;
								4) out="BAD${tab}BAD $where $id/$mut: $kill refused the mutant; run again before it on the unmutated copy, $p gave $run_late: the kill is not confirmed" ;;
								5) out="BAD${tab}BAD $where $id/$mut: $kill refused the mutant; run again before it on the unmutated copy, $p ran no test: the kill is not confirmed" ;;
								6) out="BAD${tab}BAD $where $id/$mut: $kill refused the mutant; run again before it on the unmutated copy, $p did not finish ($(first "$_c/state/log2" "$p")): the kill is not confirmed" ;;
								7) out="BAD${tab}BAD $where $id/$mut: $kill refused the mutant; run again before it on the unmutated copy, $p $run_err: the kill is not confirmed" ;;
								*) out="BAD${tab}BAD $where $id/$mut: $kill refused the mutant, but $p, run again before it, refuses the unmutated copy (state a check keeps outside the copy?): $(first "$_c/state/log2" "$p")" ;;
								esac
								[ -z "$out" ] || break
							done < "$_c/state/passes"
						fi
						if [ -z "$out" ]; then
							if ! clean "$_c/tree" "$_c/state"; then
								echo "FATAL${tab}cannot put back copy $_j to confirm the kill of $id/$mut" >> "$tmp/results.$_j"
								return
							fi
							_tmo=$tmo run "$_c/tree" "$kill" "$_c/state/log2"
							case $? in
							0) out="KILLED${tab}KILLED $id/$mut by $kill: $_why" ;;
							4) out="BAD${tab}BAD $where $id/$mut: $kill refused the mutant, then gave $run_late on the unmutated copy: the kill is not confirmed" ;;
							5) out="BAD${tab}BAD $where $id/$mut: $kill refused the mutant, then ran no test on the unmutated copy: the kill is not confirmed" ;;
							6) out="BAD${tab}BAD $where $id/$mut: $kill refused the mutant, then did not finish on the unmutated copy ($(first "$_c/state/log2" "$kill")): the kill is not confirmed" ;;
							7) out="BAD${tab}BAD $where $id/$mut: $kill refused the mutant, then, on the unmutated copy, $run_err: the kill is not confirmed" ;;
							*) out="BAD${tab}BAD $where $id/$mut: $kill refused the mutant, and refuses the unmutated copy too, run again as the mutant ran (state it keeps outside the copy?): $(first "$_c/state/log2" "$kill")" ;;
							esac
						fi
						;;
					3)
						case $kill in
						build\ *) out="BAD${tab}BAD $where $id/$mut: $kill fails with no \`error: could not compile\` line (cargo stopped before the compiler?): $(first "$_c/state/log" "$kill")" ;;
						*) out="BAD${tab}BAD $where $id/$mut: $kill fails before it checks anything (the mutant does not build? the kind build counts that): $(first "$_c/state/log" "$kill")" ;;
						esac
						;;
					4) out="TIMEOUT${tab}TIMEOUT $id/$mut by $kill: $run_late" ;;
					6) out="BAD${tab}BAD $where $id/$mut: $kill did not finish: $(first "$_c/state/log" "$kill")" ;;
					7) out="BAD${tab}BAD $where $id/$mut: $kill $run_err" ;;
					esac
					;;
				esac
			fi
		fi
		if ! clean "$_c/tree" "$_c/state"; then
			echo "FATAL${tab}cannot restore the files of $id/$mut in copy $_j" >> "$tmp/results.$_j"
			return
		fi
		printf '%s\t%s\n' "$k" "$out" >> "$tmp/results.$_j"
		printf '%s\n' "${out#*"$tab"}"
	done < "$tmp/index.$_j"
}

if [ "$nidx" -gt 0 ]; then
	pids=
	w=1
	while [ "$w" -le "$jobs" ]; do
		if [ -s "$tmp/index.$w" ]; then
			: > "$tmp/results.$w"
			if [ "$jobs" -eq 1 ]; then
				worker "$w"
			else
				worker "$w" &
				pids="$pids $!"
			fi
		fi
		w=$((w + 1))
	done
	for p in $pids; do wait "$p"; done
	# Ended: none of these IDs is a worker any more.
	pids=
fi

# --- the summary ------------------------------------------------------------
cat "$tmp/bad"
cat "$tmp"/results.* 2>/dev/null | grep "^FATAL$tab" | cut -f 2 | sed 's/^/mutants: /' >&2
cat "$tmp"/results.* 2>/dev/null | grep -q "^FATAL$tab" && exit 2
cat "$tmp"/results.* 2>/dev/null | sort -n -k 1,1 > "$tmp/results"
killed=0 equiv=0 survived=0 timeouts=0
echo "mutants: the table (theorem, mutant, outcome):"
while IFS="$us" read -r k id mut where kill pass src; do
	o=$(awk -F '\t' -v k="$k" '$1 == k { print $2; exit }' "$tmp/results")
	echo "$id $mut ${o:-NOT-RUN}"
	case $o in
	KILLED) killed=$((killed + 1)) ;;
	EQUIVALENT) equiv=$((equiv + 1)) ;;
	SURVIVED) survived=$((survived + 1)) ;;
	TIMEOUT) timeouts=$((timeouts + 1)) ;;
	BAD) echo "BAD $where $id/$mut" >> "$tmp/bad" ;;
	*) echo "BAD $where $id/$mut: not run" >> "$tmp/bad" ;;
	esac
done < "$tmp/index"
nbad=$(wc -l < "$tmp/bad" | tr -d ' ')
echo "mutants: at $head: $killed killed, $equiv equivalent, $survived survived, $timeouts timeouts, $nbad bad, in $nlists lists"
[ "$survived" -eq 0 ] && [ "$timeouts" -eq 0 ] && [ "$nbad" -eq 0 ] || exit 1
exit 0
