#!/bin/sh
# kit/make-test.sh: tests of kit/make (the make-template check). A
# scratch PROVED_PORT_HOME holds this tree's kit/make and kit/templates
# laid out as the theseus-proved-port package installs them (make/,
# templates/ and a KIT with the commit and tag), and a stub verus-count
# on PATH prints KIT's release as its --version. A scratch port's
# Makefile pins that release and includes
# $(PROVED_PORT_HOME)/make/proved-port.mk. Then:
#   - `make -n` shows the commands each target runs, for the defaults
#     and for the settings the PCRE2, Expat and zlib ports and challoc
#     need, and
#     that nothing builds the counter, even for a port that still has a
#     verus/count or includes a verus/make copy of proved-port.mk, and
#     that verify runs VERIFY_TARGETS in order and stops at a failure;
#   - with a stub cargo, the clean runs before cargo verus, and `make
#     verus` stops when the proofs fail, with no counter run;
#   - the PROVED_PORT_VERSION and counter-version guards fail a target
#     before it runs anything;
#   - kani.sh runs with a stub cargo: crate selection, one harness
#     (with no other harness or package beside it under KANI_EXACT),
#     shards, jobs, a failure, the fail pattern (each harness's line
#     once, after `Thread N: ` too), the version check, a selection
#     with no harnesses with and without KANI_NONE, one name in several
#     files, a flag word that is a file pattern;
#   - headers.sh holds the kit's Verus files (kit/make/VERUS-FILES) and
#     no other to the installed templates: it passes them as the port
#     fills them, with or without a `# kit:` line, fails on drift, reads
#     no verus/make/templates a port still has, takes only the `- The
#     kit` item as the review prompt's kit rule, and gives the same
#     result with --installed as with its defaults;
#   - verus-mutants, verus-mutants-all and verus-mutants-check pass the
#     port's settings to mutants.sh (kit/mutants-test.sh tests the
#     script), and fail a MUTANTS_BASE, MUTANTS_ARGS, MUTANTS_SHARD or
#     MUTANTS_SHARDS that a makefile sets, even to nothing, and pass
#     one that the command line or the environment gives to the recipe;
#   - lint-unsafe passes the port's settings to lint-unsafe.sh, whose
#     self-test passes with these tools (kit/lint-unsafe-test.sh runs
#     the rest of it with cargo);
#   - noalias passes the port's settings and builds to noalias.sh, whose
#     self-test passes with these tools and which refuses a missing or
#     malformed setting (kit/noalias-test.sh runs it with cargo);
#   - no template carries a `kit: proved-port` line.
# No Verus or Kani runs. Run it from the repository root.
set -eu

tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

fail() {
  echo "FAIL: $*" >&2
  exit 1
}

# --- the scratch install and port ------------------------------------------
version=0.0.$$-make-test
home=$tmp/home
mkdir -p "$home/make" "$home/templates"
install -m644 kit/make/* "$home/make/"
cp -a kit/templates/. "$home/templates/"
printf '# kit: the proved-port kit, as make-test.sh installs it.\ncommit 0123456789abcdef0123456789abcdef01234567\ntag v%s\n' \
  "$version" > "$home/KIT"
countbin=$tmp/countbin
mkdir "$countbin"
# The stub answers --version only: the tests here show commands with
# `make -n` and never run the counter.
cat > "$countbin/verus-count" <<EOF
#!/bin/sh
[ "\${1-}" = --version ] || exit 1
echo "verus-count $version"
EOF
chmod +x "$countbin/verus-count"
PATH=$countbin:$PATH
export PATH

port=$tmp/port
mkdir "$port"
# pin: the lines of a port's Makefile that pin the release and include
# the installed proved-port.mk.
pin="PROVED_PORT_VERSION = $version
PROVED_PORT_HOME ?= $home
include \$(PROVED_PORT_HOME)/make/proved-port.mk"
printf '%s\n' 'VERUS_CRATES = alpha beta' "$pin" > "$port/Makefile"

# shows TARGET [VAR=VALUE...]: `make -n TARGET` in the port, each run of
# spaces one space. CARGO_TARGET_DIR= keeps a target directory the
# caller's shell sets out of the commands shown; a later
# CARGO_TARGET_DIR=DIR among the arguments sets one.
shows() {
  make -s -n -C "$port" CARGO_TARGET_DIR= "$@" | tr -s ' ' | sed 's/ $//'
}

# tag DIR: the step that gives VERUS_TARGET_DIR cargo's CACHEDIR.TAG
# when the recipe, not cargo, creates it.
tag() {
  printf '%s' "[ -f $1/CACHEDIR.TAG ] || { mkdir -p $1 && printf '%s\\n' 'Signature: 8a477f597d28d172789f06886806bc55' '# This file is a cache directory tag created by cargo.' '# For information about cache directory tags see https://bford.info/cachedir/' > $1/CACHEDIR.TAG; }"
}

# expect WHAT GOT WANT: GOT and WANT are the same lines.
expect() {
  if [ "$2" != "$3" ]; then
    printf 'got:\n%s\nwant:\n%s\n' "$2" "$3" >&2
    fail "$1"
  fi
  echo "ok $1"
}

# --- make -n ----------------------------------------------------------------
expect "make -n verus, the template's verus check" \
  "$(shows verus VERUS_THREADS=16 VERUS_BASE=abc123)" \
  "$(tag target)
mkdir -p target/
cargo clean --locked -p alpha -p beta --target-dir target/verus-partial
cargo verus focus --locked -p alpha -p beta -j 1 -- --time-expanded --output-json --num-threads 16 > target/verus-stats.json
verus-count --floor verus/FLOOR --rlimit target/verus-stats.json --summary --base-rev abc123 ."

# No base fails verus and verus-count before any command, with no SKIP:
# a check that loses its base must not pass.
for target in verus verus-count; do
  for base in '' 'VERUS_BASE='; do
    what="make -n $target${base:+ $base}"
    if make -s -n -C "$port" "$target" ${base:+"$base"} > "$tmp/nobase.out" 2> "$tmp/nobase.err"; then
      fail "$what: got = success, want = failure"
    fi
    grep -q 'no VERUS_BASE to compare verus/FLOOR with: give the revision' "$tmp/nobase.err" \
      || fail "$what: got = $(cat "$tmp/nobase.err"), want = the no-VERUS_BASE message"
    grep -q 'VERUS_BASE=none' "$tmp/nobase.err" \
      || fail "$what: the message does not name VERUS_BASE=none"
    [ ! -s "$tmp/nobase.out" ] \
      || fail "$what: got = $(cat "$tmp/nobase.out"), want = no command"
    echo "ok $what fails with no base"
  done
done
expect "make -n verus-proofs needs no base" \
  "$(shows verus-proofs)" \
  "$(tag target)
mkdir -p target/
cargo clean --locked -p alpha -p beta --target-dir target/verus-partial
cargo verus focus --locked -p alpha -p beta -j 1 -- --time-expanded --output-json > target/verus-stats.json"

# VERUS_JOBS is cargo's -j, 1 by default so that crates' --output-json
# documents do not interleave; empty leaves cargo's default.
expect "make -n verus-proofs, VERUS_JOBS empty (one verified crate)" \
  "$(shows verus-proofs VERUS_JOBS=)" \
  "$(tag target)
mkdir -p target/
cargo clean --locked -p alpha -p beta --target-dir target/verus-partial
cargo verus focus --locked -p alpha -p beta -- --time-expanded --output-json > target/verus-stats.json"
expect "make -n verus-proofs, VERUS_JOBS=4" \
  "$(shows verus-proofs VERUS_JOBS=4)" \
  "$(tag target)
mkdir -p target/
cargo clean --locked -p alpha -p beta --target-dir target/verus-partial
cargo verus focus --locked -p alpha -p beta -j 4 -- --time-expanded --output-json > target/verus-stats.json"

expect "make -n verus VERUS_BASE=none, a local run (--no-base)" \
  "$(shows verus VERUS_BASE=none)" \
  "$(tag target)
mkdir -p target/
cargo clean --locked -p alpha -p beta --target-dir target/verus-partial
cargo verus focus --locked -p alpha -p beta -j 1 -- --time-expanded --output-json > target/verus-stats.json
verus-count --floor verus/FLOOR --rlimit target/verus-stats.json --summary --no-base ."

expect "make -n verus, the Expat port (--features verus)" \
  "$(shows verus VERUS_CRATES=xmlport VERUS_CARGO_FLAGS='--features verus' VERUS_THREADS=4 VERUS_BASE=HEAD^)" \
  "$(tag target)
mkdir -p target/
cargo clean --locked -p xmlport --target-dir target/verus-partial
cargo verus focus --locked -p xmlport --features verus -j 1 -- --time-expanded --output-json --num-threads 4 > target/verus-stats.json
verus-count --floor verus/FLOOR --rlimit target/verus-stats.json --summary --base-rev HEAD^ ."

expect "make -n verus, another name (verus/SHARES)" \
  "$(shows verus VERUS_CRATES=zlib-core VERUS_FLOOR=verus/SHARES VERUS_BASE=main)" \
  "$(tag target)
mkdir -p target/
cargo clean --locked -p zlib-core --target-dir target/verus-partial
cargo verus focus --locked -p zlib-core -j 1 -- --time-expanded --output-json > target/verus-stats.json
verus-count --floor verus/SHARES --rlimit target/verus-stats.json --summary --base-rev main ."

# With VERUS_CRATES and VERUS_CLEAN empty, the clean takes the packages
# cargo selects with no -p, the workspace's default members, from cargo
# metadata (a virtual manifest has no root package for `cargo pkgid`),
# and fails before it cleans anything when it finds none.
# shellcheck disable=SC2016
members_clean='members=$(cargo metadata --locked --no-deps --format-version 1 | sed -n '\''s/.*"workspace_default_members":\[\([^]]*\)\].*/\1/p'\'' | tr -d '\''"'\'' | tr '\'','\'' '\'' '\'') && [ -n "$members" ] || { echo '\''verus-proofs: cargo metadata names no workspace default members to clean: set VERUS_CLEAN to the packages cargo verus checks'\'' >&2; exit 1; }; cargo clean --locked $(printf '\'' -p %s'\'' $members)'
expect "make -n verus, challoc (verify, no RLIMIT yet)" \
  "$(shows verus VERUS_MODE=verify VERUS_CRATES= VERUS_RLIMIT= VERUS_BASE=main)" \
  "$(tag target)
mkdir -p target/
$members_clean --target-dir target
cargo verus verify --locked -j 1 -- --time-expanded --output-json > target/verus-stats.json
verus-count --floor verus/FLOOR --summary --base-rev main ."

# VERUS_SUMMARY, non-empty by default, passes --summary (the figures as
# the check's summary); empty leaves it out, and the rest of the line as
# it was.
expect "make -n verus-count VERUS_SUMMARY= leaves --summary out" \
  "$(shows verus-count VERUS_BASE=abc123 VERUS_SUMMARY=)" \
  "verus-count --floor verus/FLOOR --rlimit target/verus-stats.json --base-rev abc123 ."

expect "make -n verus-proofs, challoc's second quantum" \
  "$(shows verus-proofs VERUS_MODE=verify VERUS_CRATES= VERUS_CARGO_FLAGS='--no-default-features --features quantum8' VERUS_STATS=target/q8/stats.json)" \
  "$(tag target)
mkdir -p target/q8/
$members_clean --target-dir target
cargo verus verify --locked --no-default-features --features quantum8 -j 1 -- --time-expanded --output-json > target/q8/stats.json"

expect "make -n verus-proofs, focus mode over a virtual workspace (the libxml2 port)" \
  "$(shows verus-proofs VERUS_CRATES=)" \
  "$(tag target)
mkdir -p target/
$members_clean --target-dir target/verus-partial
cargo verus focus --locked -j 1 -- --time-expanded --output-json > target/verus-stats.json"

# verus-proofs cleans the checked packages' earlier results first, where
# cargo verus keeps them, so a rerun with nothing changed still runs
# Verus and writes this run's statistics.
expect "make -n verus-proofs cleans VERUS_CLEAN when given, in CARGO_TARGET_DIR" \
  "$(shows verus-proofs CARGO_TARGET_DIR=/tmp/t VERUS_CLEAN='alpha gamma')" \
  "$(tag /tmp/t)
mkdir -p target/
cargo clean --locked -p alpha -p gamma --target-dir /tmp/t/verus-partial
cargo verus focus --locked -p alpha -p beta -j 1 -- --time-expanded --output-json > target/verus-stats.json"
# cargo clean -p removes one profile's artifacts, so it cleans the
# profile cargo verus builds with.
expect "make -n verus-proofs cleans the --release profile cargo verus builds" \
  "$(shows verus-proofs VERUS_CARGO_FLAGS='--features x --release')" \
  "$(tag target)
mkdir -p target/
cargo clean --locked -p alpha -p beta --release --target-dir target/verus-partial
cargo verus focus --locked -p alpha -p beta --features x --release -j 1 -- --time-expanded --output-json > target/verus-stats.json"
expect "make -n verus-proofs cleans a --profile=P profile" \
  "$(shows verus-proofs VERUS_CARGO_FLAGS='--profile=bench')" \
  "$(tag target)
mkdir -p target/
cargo clean --locked -p alpha -p beta --profile=bench --target-dir target/verus-partial
cargo verus focus --locked -p alpha -p beta --profile=bench -j 1 -- --time-expanded --output-json > target/verus-stats.json"
expect "make -n verus-proofs cleans a --profile P profile in verify mode" \
  "$(shows verus-proofs VERUS_MODE=verify VERUS_CARGO_FLAGS='--features x --profile ci --no-default-features')" \
  "$(tag target)
mkdir -p target/
cargo clean --locked -p alpha -p beta --profile ci --target-dir target
cargo verus verify --locked -p alpha -p beta --features x --profile ci --no-default-features -j 1 -- --time-expanded --output-json > target/verus-stats.json"
expect "make -n verus-proofs cleans the -r profile" \
  "$(shows verus-proofs VERUS_CARGO_FLAGS='-r')" \
  "$(tag target)
mkdir -p target/
cargo clean --locked -p alpha -p beta -r --target-dir target/verus-partial
cargo verus focus --locked -p alpha -p beta -r -j 1 -- --time-expanded --output-json > target/verus-stats.json"
# It cleans the layout of each --target too, which is not the host's.
expect "make -n verus-proofs cleans a --target T layout" \
  "$(shows verus-proofs VERUS_CARGO_FLAGS='--target x86_64-unknown-linux-gnu --features x')" \
  "$(tag target)
mkdir -p target/
cargo clean --locked -p alpha -p beta --target x86_64-unknown-linux-gnu --target-dir target/verus-partial
cargo verus focus --locked -p alpha -p beta --target x86_64-unknown-linux-gnu --features x -j 1 -- --time-expanded --output-json > target/verus-stats.json"
expect "make -n verus-proofs cleans --target=T layouts, two of them, with a profile" \
  "$(shows verus-proofs VERUS_CARGO_FLAGS='--target=aarch64-unknown-linux-gnu --release --target riscv64gc-unknown-linux-gnu')" \
  "$(tag target)
mkdir -p target/
cargo clean --locked -p alpha -p beta --target=aarch64-unknown-linux-gnu --release --target riscv64gc-unknown-linux-gnu --target-dir target/verus-partial
cargo verus focus --locked -p alpha -p beta --target=aarch64-unknown-linux-gnu --release --target riscv64gc-unknown-linux-gnu -j 1 -- --time-expanded --output-json > target/verus-stats.json"
expect "make -n verus-proofs, a port's own VERUS_TARGET_DIR in verify mode" \
  "$(shows verus-proofs VERUS_MODE=verify VERUS_TARGET_DIR=out)" \
  "$(tag out)
mkdir -p target/
cargo clean --locked -p alpha -p beta --target-dir out
cargo verus verify --locked -p alpha -p beta -j 1 -- --time-expanded --output-json > target/verus-stats.json"
# A workspace that is not the one make runs in (a port whose Cargo.toml
# is in a subdirectory): the clean reads the manifest cargo verus is
# given, in the target directory the port names for that workspace.
expect "make -n verus-proofs cleans in the workspace --manifest-path P names" \
  "$(shows verus-proofs VERUS_CARGO_FLAGS='--manifest-path w/Cargo.toml' VERUS_TARGET_DIR=w/target)" \
  "$(tag w/target)
mkdir -p target/
cargo clean --locked -p alpha -p beta --manifest-path w/Cargo.toml --target-dir w/target/verus-partial
cargo verus focus --locked -p alpha -p beta --manifest-path w/Cargo.toml -j 1 -- --time-expanded --output-json > target/verus-stats.json"
expect "make -n verus-proofs cleans in the workspace --manifest-path=P names, with a profile" \
  "$(shows verus-proofs VERUS_CARGO_FLAGS='--release --manifest-path=w/Cargo.toml')" \
  "$(tag target)
mkdir -p target/
cargo clean --locked -p alpha -p beta --manifest-path=w/Cargo.toml --release --target-dir target/verus-partial
cargo verus focus --locked -p alpha -p beta --release --manifest-path=w/Cargo.toml -j 1 -- --time-expanded --output-json > target/verus-stats.json"

# The clean runs, and stops the target when it fails, before cargo verus:
# a stub cargo logs its calls, and answers `cargo metadata` with
# CARGO_METADATA.
mkdir -p "$tmp/cargobin"
# shellcheck disable=SC2016
printf '#!/bin/sh\necho "cargo $*" >> "%s"\n[ "$1" != metadata ] || printf "%%s\\n" "${CARGO_METADATA-}"\n[ "$1 $2" != "clean --locked" ] || [ -z "${CARGO_CLEAN_FAILS-}" ] || exit 1\n' \
  "$tmp/cargo.log" > "$tmp/cargobin/cargo"
chmod +x "$tmp/cargobin/cargo"
: > "$tmp/cargo.log"
PATH="$tmp/cargobin:$PATH" make -s -C "$port" CARGO_TARGET_DIR= verus-proofs > /dev/null 2>&1 \
  || fail "make verus-proofs with a stub cargo: got = failure, want = success"
expect "make verus-proofs runs the clean, then cargo verus" "$(tr -s ' ' < "$tmp/cargo.log" | sed 's/ $//')" \
  "cargo clean --locked -p alpha -p beta --target-dir target/verus-partial
cargo verus focus --locked -p alpha -p beta -j 1 -- --time-expanded --output-json"
: > "$tmp/cargo.log"
if CARGO_CLEAN_FAILS=1 PATH="$tmp/cargobin:$PATH" make -s -C "$port" CARGO_TARGET_DIR= verus-proofs > /dev/null 2>&1; then
  fail "make verus-proofs with a failing clean: got = success, want = failure"
fi
expect "a failed clean stops verus-proofs before cargo verus" "$(tr -s ' ' < "$tmp/cargo.log" | sed 's/ $//')" \
  "cargo clean --locked -p alpha -p beta --target-dir target/verus-partial"
# With VERUS_CRATES empty, the clean names each default member by the
# package ID cargo metadata gives (cargo metadata prints one line).
: > "$tmp/cargo.log"
CARGO_METADATA='{"packages":[],"workspace_members":["path+file:///w/crates/a#0.1.0","path+file:///w/crates/b#0.1.0","path+file:///w/tools/c#0.1.0"],"workspace_default_members":["path+file:///w/crates/a#0.1.0","path+file:///w/crates/b#0.1.0"],"resolve":null,"version":1}' \
  PATH="$tmp/cargobin:$PATH" make -s -C "$port" CARGO_TARGET_DIR= VERUS_CRATES= verus-proofs > /dev/null 2>&1 \
  || fail "make verus-proofs VERUS_CRATES= with a stub cargo: got = failure, want = success"
expect "make verus-proofs VERUS_CRATES= cleans the workspace's default members" "$(tr -s ' ' < "$tmp/cargo.log" | sed 's/ $//')" \
  "cargo metadata --locked --no-deps --format-version 1
cargo clean --locked -p path+file:///w/crates/a#0.1.0 -p path+file:///w/crates/b#0.1.0 --target-dir target/verus-partial
cargo verus focus --locked -j 1 -- --time-expanded --output-json"
# cargo metadata reads the workspace --manifest-path names.
: > "$tmp/cargo.log"
CARGO_METADATA='{"packages":[],"workspace_default_members":["path+file:///w/crates/a#0.1.0"],"version":1}' \
  PATH="$tmp/cargobin:$PATH" make -s -C "$port" CARGO_TARGET_DIR= VERUS_CRATES= VERUS_CARGO_FLAGS='--manifest-path w/Cargo.toml' VERUS_TARGET_DIR=w/target verus-proofs > /dev/null 2>&1 \
  || fail "make verus-proofs VERUS_CRATES= --manifest-path with a stub cargo: got = failure, want = success"
expect "make verus-proofs VERUS_CRATES= reads the --manifest-path workspace's default members" "$(tr -s ' ' < "$tmp/cargo.log" | sed 's/ $//')" \
  "cargo metadata --locked --no-deps --format-version 1 --manifest-path w/Cargo.toml
cargo clean --locked -p path+file:///w/crates/a#0.1.0 --manifest-path w/Cargo.toml --target-dir w/target/verus-partial
cargo verus focus --locked --manifest-path w/Cargo.toml -j 1 -- --time-expanded --output-json"
# None (a cargo without the field, or a failed cargo metadata): the
# target fails with the message before any clean, since a cargo clean
# with no -p would remove the whole target directory.
for metadata in '{"packages":[],"workspace_default_members":[],"version":1}' '{"packages":[],"version":1}' ''; do
  : > "$tmp/cargo.log"
  if CARGO_METADATA=$metadata PATH="$tmp/cargobin:$PATH" make -s -C "$port" CARGO_TARGET_DIR= VERUS_CRATES= verus-proofs > /dev/null 2> "$tmp/err"; then
    fail "make verus-proofs VERUS_CRATES=, cargo metadata ${metadata:-empty}: got = success, want = failure"
  fi
  grep -q 'verus-proofs: cargo metadata names no workspace default members to clean: set VERUS_CLEAN' "$tmp/err" \
    || fail "make verus-proofs VERUS_CRATES=, cargo metadata ${metadata:-empty}: got = $(cat "$tmp/err"), want = the no-members message"
  expect "no default members (${metadata:-empty}) fails before any clean" "$(tr -s ' ' < "$tmp/cargo.log" | sed 's/ $//')" \
    "cargo metadata --locked --no-deps --format-version 1"
done
rm -rf "$port/target"

# Failing proofs stop `make verus` before the counter: a stub cargo whose
# verus call writes a statistics file and exits 1, and a stub counter
# that logs each call but --version. make must exit non-zero with no
# counter run, so a recipe change that loses cargo verus's exit status
# (a pipe, a `|| true`) fails here, not only in a port's red check.
mkdir -p "$tmp/failbin"
# shellcheck disable=SC2016
printf '#!/bin/sh\necho "cargo $*" >> "%s"\nif [ "$1" = verus ]; then echo "{\\"verification-results\\": {\\"success\\": false}}"; echo "error: assertion failed" >&2; exit 1; fi\n' \
  "$tmp/cargo.log" > "$tmp/failbin/cargo"
chmod +x "$tmp/failbin/cargo"
# shellcheck disable=SC2016
printf '#!/bin/sh\nif [ "${1-}" = --version ]; then echo "verus-count %s"; exit 0; fi\necho "verus-count $*" >> "%s"\n' \
  "$version" "$tmp/count.log" > "$tmp/failbin/verus-count"
chmod +x "$tmp/failbin/verus-count"
: > "$tmp/cargo.log"
: > "$tmp/count.log"
if PATH="$tmp/failbin:$PATH" make -s -C "$port" CARGO_TARGET_DIR= VERUS_BASE=none VERUS_COUNT="$tmp/failbin/verus-count" verus > /dev/null 2>&1; then
  fail "make verus with failing proofs: got = success, want = failure"
fi
expect "make verus with failing proofs runs cargo verus" "$(tr -s ' ' < "$tmp/cargo.log" | sed 's/ $//')" \
  "cargo clean --locked -p alpha -p beta --target-dir target/verus-partial
cargo verus focus --locked -p alpha -p beta -j 1 -- --time-expanded --output-json"
expect "make verus with failing proofs runs no counter after them" "$(cat "$tmp/count.log")" ""
[ -s "$port/target/verus-stats.json" ] ||
  fail "make verus with failing proofs: got = no statistics file, want = the stub's (so the counter had one to read)"
# The same stubs with proofs that pass run the counter, so the row
# above fails on the order, not on a counter stub that never runs.
# shellcheck disable=SC2016
printf '#!/bin/sh\necho "cargo $*" >> "%s"\n[ "$1" != verus ] || echo "{}"\n' \
  "$tmp/cargo.log" > "$tmp/failbin/cargo"
: > "$tmp/count.log"
PATH="$tmp/failbin:$PATH" make -s -C "$port" CARGO_TARGET_DIR= VERUS_BASE=none VERUS_COUNT="$tmp/failbin/verus-count" verus > /dev/null 2>&1 ||
  fail "make verus with passing proofs and a passing counter: got = failure, want = success"
expect "make verus with passing proofs runs the counter" "$(tr -s ' ' < "$tmp/count.log" | sed 's/ $//')" \
  "verus-count --floor verus/FLOOR --rlimit target/verus-stats.json --summary --no-base ."
rm -rf "$port/target"

# Verify mode cleans VERUS_TARGET_DIR itself, which a fresh checkout's
# recipe creates for VERUS_STATS before cargo runs. A stub cargo that, as
# cargo does, refuses to clean an existing directory without
# CACHEDIR.TAG, and writes the tag only into a target directory it
# creates: a fresh checkout's first run and an unchanged rerun both
# clean, so the rerun runs Verus again.
mkdir -p "$tmp/tagbin"
# shellcheck disable=SC2016
printf '#!/bin/sh\necho "cargo $*" >> "%s"\nif [ "$1" = clean ]; then\n  d=; prev=; for a; do [ "$prev" != --target-dir ] || d=$a; prev=$a; done\n  if [ -d "$d" ] && [ ! -f "$d/CACHEDIR.TAG" ]; then echo "error: cannot clean \\`$d\\`: missing or invalid \\`CACHEDIR.TAG\\` file" >&2; exit 101; fi\nfi\n' \
  "$tmp/cargo.log" > "$tmp/tagbin/cargo"
chmod +x "$tmp/tagbin/cargo"
for run in first rerun; do
  : > "$tmp/cargo.log"
  PATH="$tmp/tagbin:$PATH" make -s -C "$port" CARGO_TARGET_DIR= VERUS_MODE=verify verus-proofs > /dev/null 2> "$tmp/err" \
    || fail "make verus-proofs VERUS_MODE=verify, fresh checkout, $run run: got = $(cat "$tmp/err"), want = success"
  expect "make verus-proofs VERUS_MODE=verify, fresh checkout, $run run cleans, then runs Verus" "$(tr -s ' ' < "$tmp/cargo.log" | sed 's/ $//')" \
    "cargo clean --locked -p alpha -p beta --target-dir target
cargo verus verify --locked -p alpha -p beta -j 1 -- --time-expanded --output-json"
done
expect "the recipe writes cargo's tag into the target directory it creates" \
  "$(cat "$port/target/CACHEDIR.TAG")" "Signature: 8a477f597d28d172789f06886806bc55
# This file is a cache directory tag created by cargo.
# For information about cache directory tags see https://bford.info/cachedir/"
rm -rf "$port/target"

expect "make -n verus-count, VERUS_COUNT given" \
  "$(shows verus-count VERUS_BASE=none VERUS_COUNT="$countbin/verus-count")" \
  "$countbin/verus-count --floor verus/FLOOR --rlimit target/verus-stats.json --summary --no-base ."

expect "make -n verus-count-test builds and tests nothing" \
  "$(shows verus-count-test)" \
  "echo 'verus-count-test: verus-count is not built here; its package tests it'"
expect "make verus-count-test says the package's tests cover the counter" \
  "$(make -s -C "$port" verus-count-test)" \
  "verus-count-test: verus-count is not built here; its package tests it"

expect "make -n verus-headers" "$(shows verus-headers)" "VERUS_FLOOR=verus/FLOOR sh $home/make/headers.sh ."
expect "make -n verus-headers, another name (verus/SHARES)" "$(shows verus-headers VERUS_FLOOR=verus/SHARES)" \
  "VERUS_FLOOR=verus/SHARES sh $home/make/headers.sh ."
expect "make -n kani" "$(shows kani)" "sh $home/make/kani.sh"
expect "make -n kani-list" "$(shows kani-list)" "sh $home/make/kani.sh --list"
# A workspace below the root (#71, the uutils port): VERUS_CARGO_FLAGS'
# --manifest-path, in either form, is kani.sh's KANI_MANIFEST too, and a
# KANI_MANIFEST of its own wins.
expect "make -n kani takes VERUS_CARGO_FLAGS' --manifest-path" \
  "$(shows kani VERUS_CARGO_FLAGS='--manifest-path crates/uutils/Cargo.toml')" \
  "KANI_MANIFEST='crates/uutils/Cargo.toml' sh $home/make/kani.sh"
expect "make -n kani-list takes --manifest-path=P" \
  "$(shows kani-list VERUS_CARGO_FLAGS='--features verus --manifest-path=crates/uutils/Cargo.toml')" \
  "KANI_MANIFEST='crates/uutils/Cargo.toml' sh $home/make/kani.sh --list"
expect "make -n kani-regular takes KANI_MANIFEST over VERUS_CARGO_FLAGS" \
  "$(shows kani-regular VERUS_CARGO_FLAGS='--manifest-path a/Cargo.toml' KANI_MANIFEST=b/Cargo.toml)" \
  "KANI_JOBS= KANI_FORMAT=regular KANI_CBMC_ARGS='--verbosity 9' KANI_FAIL_PATTERN='warning: ignoring' KANI_MANIFEST='b/Cargo.toml' sh $home/make/kani.sh"
expect "make -n kani-regular, challoc's kani-ignoring" "$(shows kani-regular)" \
  "KANI_JOBS= KANI_FORMAT=regular KANI_CBMC_ARGS='--verbosity 9' KANI_FAIL_PATTERN='warning: ignoring' sh $home/make/kani.sh"
expect "make -n kani-regular keeps the port's CBMC arguments and KANI_ARGS" \
  "$(shows kani-regular KANI_CBMC_ARGS='--unwind 4' KANI_ARGS='--features quantum8' KANI_JOBS=4)" \
  "KANI_JOBS= KANI_FORMAT=regular KANI_CBMC_ARGS='--unwind 4 --verbosity 9' KANI_FAIL_PATTERN='warning: ignoring' sh $home/make/kani.sh --features quantum8"

# verus-mutants passes make verus's crates, cargo and Verus settings,
# KANI_ARGS and the KANI_MANIFEST to mutants.sh; MUTANTS_BASE, else
# VERUS_BASE unless it is none, becomes --changed, and MUTANTS_ARGS (the
# lists, which mutants.sh takes only without a base) follow.
# verus-mutants-check runs no cargo and takes none.
expect "make -n verus-mutants" "$(shows verus-mutants)" \
  "VERUS_CRATES='alpha beta' VERUS_CARGO_FLAGS='' VERUS_FLAGS='' VERUS_THREADS='' KANI_ARGS='' sh $home/make/mutants.sh"
expect "make -n verus-mutants, a base, the Verus and Kani settings" \
  "$(shows verus-mutants MUTANTS_BASE=origin/main VERUS_CRATES='core  capi' VERUS_CARGO_FLAGS='--features verus' VERUS_THREADS=8 KANI_ARGS='--features q8')" \
  "VERUS_CRATES='core capi' VERUS_CARGO_FLAGS='--features verus' VERUS_FLAGS='' VERUS_THREADS='8' KANI_ARGS='--features q8' sh $home/make/mutants.sh --changed origin/main"
expect "make -n verus-mutants, a list" \
  "$(shows verus-mutants MUTANTS_ARGS=verus/mutants/T1.tsv)" \
  "VERUS_CRATES='alpha beta' VERUS_CARGO_FLAGS='' VERUS_FLAGS='' VERUS_THREADS='' KANI_ARGS='' sh $home/make/mutants.sh verus/mutants/T1.tsv"
expect "make -n verus-mutants, the mutants check's VERUS_BASE" \
  "$(shows verus-mutants VERUS_BASE=0123abc)" \
  "VERUS_CRATES='alpha beta' VERUS_CARGO_FLAGS='' VERUS_FLAGS='' VERUS_THREADS='' KANI_ARGS='' sh $home/make/mutants.sh --changed 0123abc"
expect "make -n verus-mutants, VERUS_BASE=none runs every list" \
  "$(shows verus-mutants VERUS_BASE=none)" \
  "VERUS_CRATES='alpha beta' VERUS_CARGO_FLAGS='' VERUS_FLAGS='' VERUS_THREADS='' KANI_ARGS='' sh $home/make/mutants.sh"
expect "make -n verus-mutants, MUTANTS_BASE over VERUS_BASE" \
  "$(shows verus-mutants VERUS_BASE=0123abc MUTANTS_BASE=origin/main)" \
  "VERUS_CRATES='alpha beta' VERUS_CARGO_FLAGS='' VERUS_FLAGS='' VERUS_THREADS='' KANI_ARGS='' sh $home/make/mutants.sh --changed origin/main"
expect "make -n verus-mutants takes VERUS_CARGO_FLAGS' --manifest-path for kani checks" \
  "$(shows verus-mutants VERUS_CARGO_FLAGS='--manifest-path crates/uutils/Cargo.toml')" \
  "VERUS_CRATES='alpha beta' VERUS_CARGO_FLAGS='--manifest-path crates/uutils/Cargo.toml' VERUS_FLAGS='' VERUS_THREADS='' KANI_ARGS='' KANI_MANIFEST='crates/uutils/Cargo.toml' sh $home/make/mutants.sh"
# verus-mutants-all runs every list: neither a base nor a list on the
# command line narrows it, where verus-mutants takes both (a makefile
# that sets one fails every mutants target: below, after refuses_make).
expect "make -n verus-mutants-all" "$(shows verus-mutants-all)" \
  "VERUS_CRATES='alpha beta' VERUS_CARGO_FLAGS='' VERUS_FLAGS='' VERUS_THREADS='' KANI_ARGS='' sh $home/make/mutants.sh"
expect "make -n verus-mutants-all, a base, VERUS_BASE and a list" \
  "$(shows verus-mutants-all MUTANTS_BASE=origin/main VERUS_BASE=0123abc MUTANTS_ARGS=verus/mutants/T1.tsv VERUS_THREADS=8)" \
  "VERUS_CRATES='alpha beta' VERUS_CARGO_FLAGS='' VERUS_FLAGS='' VERUS_THREADS='8' KANI_ARGS='' sh $home/make/mutants.sh"
expect "make -n verus-mutants-check" "$(shows verus-mutants-check)" "sh $home/make/mutants.sh --check"
expect "make -n verus-mutants-check, a list" "$(shows verus-mutants-check MUTANTS_ARGS=verus/mutants/T1.tsv)" \
  "sh $home/make/mutants.sh --check verus/mutants/T1.tsv"

# lint-unsafe passes the port's settings to lint-unsafe.sh; its manifest
# is KANI_MANIFEST's unless the port gives its own.
expect "make -n lint-unsafe, one crate allowed unsafe" \
  "$(shows lint-unsafe UNSAFE_CRATES=alpha-capi)" \
  "UNSAFE_CRATES='alpha-capi' UNSAFE_WORKSPACE_LINTS='yes' UNSAFE_MANIFEST='' UNSAFE_CHECK_FLAGS='' sh $home/make/lint-unsafe.sh ."
expect "make -n lint-unsafe, two fence crates, no workspace lints, features" \
  "$(shows lint-unsafe UNSAFE_CRATES='xml3-capi  xml3-cmem' UNSAFE_WORKSPACE_LINTS=no UNSAFE_CHECK_FLAGS='--features x')" \
  "UNSAFE_CRATES='xml3-capi xml3-cmem' UNSAFE_WORKSPACE_LINTS='no' UNSAFE_MANIFEST='' UNSAFE_CHECK_FLAGS='--features x' sh $home/make/lint-unsafe.sh ."
expect "make -n lint-unsafe takes VERUS_CARGO_FLAGS' --manifest-path" \
  "$(shows lint-unsafe UNSAFE_CRATES=uu-capi VERUS_CARGO_FLAGS='--manifest-path crates/uutils/Cargo.toml')" \
  "UNSAFE_CRATES='uu-capi' UNSAFE_WORKSPACE_LINTS='yes' UNSAFE_MANIFEST='crates/uutils/Cargo.toml' UNSAFE_CHECK_FLAGS='' sh $home/make/lint-unsafe.sh ."
expect "make -n lint-unsafe takes UNSAFE_MANIFEST over KANI_MANIFEST" \
  "$(shows lint-unsafe UNSAFE_CRATES=c KANI_MANIFEST=a/Cargo.toml UNSAFE_MANIFEST=b/Cargo.toml)" \
  "UNSAFE_CRATES='c' UNSAFE_WORKSPACE_LINTS='yes' UNSAFE_MANIFEST='b/Cargo.toml' UNSAFE_CHECK_FLAGS='' sh $home/make/lint-unsafe.sh ."

# noalias passes the port's settings to noalias.sh: one build by default,
# and each build's own flags; its target directory is CARGO_TARGET_DIR's.
expect "make -n noalias, one build" \
  "$(shows noalias NOALIAS_CRATE=alpha NOALIAS_TYPE=heap::Heap)" \
  "NOALIAS_CRATE='alpha' NOALIAS_TYPE='heap::Heap' NOALIAS_BUILDS='default' NOALIAS_FLAGS_default='' NOALIAS_CARGO_FLAGS='' NOALIAS_TARGET_DIR='target' sh $home/make/noalias.sh ."
expect "make -n noalias, challoc's two quanta" \
  "$(shows noalias NOALIAS_CRATE=challoc NOALIAS_TYPE=heap::Heap NOALIAS_BUILDS='q16  q8' NOALIAS_FLAGS_q8='--no-default-features --features quantum8' CARGO_TARGET_DIR=/t)" \
  "NOALIAS_CRATE='challoc' NOALIAS_TYPE='heap::Heap' NOALIAS_BUILDS='q16 q8' NOALIAS_FLAGS_q16='' NOALIAS_FLAGS_q8='--no-default-features --features quantum8' NOALIAS_CARGO_FLAGS='' NOALIAS_TARGET_DIR='/t' sh $home/make/noalias.sh ."

# codegen, codegen-capture and codegen-compare pass the port's settings
# to codegen.sh: one build by default, each build's own flags, the
# comparer, and CARGO_TARGET_DIR's target directory.
expect "make -n codegen, one build" \
  "$(shows codegen CODEGEN_LIB=libalpha.so)" \
  "CODEGEN_LIB='libalpha.so' CODEGEN_BUILDS='default' CODEGEN_FLAGS_default='' CODEGEN_CARGO_FLAGS='' CODEGEN_TARGET_DIR='target' CODEGEN_FNCMP='proved-port-fncmp' CODEGEN_BASE='' sh $home/make/codegen.sh base"
expect "make -n codegen, challoc's two quanta" \
  "$(shows codegen CODEGEN_LIB=libchalloc.so CODEGEN_BUILDS='q16  q8' CODEGEN_FLAGS_q8='--no-default-features --features quantum8' CARGO_TARGET_DIR=/t CODEGEN_FNCMP=/bin/fncmp CODEGEN_BASE=main)" \
  "CODEGEN_LIB='libchalloc.so' CODEGEN_BUILDS='q16 q8' CODEGEN_FLAGS_q16='' CODEGEN_FLAGS_q8='--no-default-features --features quantum8' CODEGEN_CARGO_FLAGS='' CODEGEN_TARGET_DIR='/t' CODEGEN_FNCMP='/bin/fncmp' CODEGEN_BASE='main' sh $home/make/codegen.sh base"
expect "make -n codegen-capture" \
  "$(shows codegen-capture CODEGEN_LIB=libalpha.so)" \
  "CODEGEN_LIB='libalpha.so' CODEGEN_BUILDS='default' CODEGEN_FLAGS_default='' CODEGEN_CARGO_FLAGS='' CODEGEN_TARGET_DIR='target' CODEGEN_FNCMP='proved-port-fncmp' sh $home/make/codegen.sh capture 'target/codegen-baseline'"
expect "make -n codegen-compare, another directory" \
  "$(shows codegen-compare CODEGEN_LIB=libalpha.so CODEGEN_DIR=/tmp/base)" \
  "CODEGEN_LIB='libalpha.so' CODEGEN_BUILDS='default' CODEGEN_FLAGS_default='' CODEGEN_CARGO_FLAGS='' CODEGEN_TARGET_DIR='target' CODEGEN_FNCMP='proved-port-fncmp' sh $home/make/codegen.sh compare '/tmp/base'"
# perf-budget and perf-budget-print pass the port's settings to
# perf-budget.sh: one build by default, each build's table and flags.
expect "make -n perf-budget, one build" \
  "$(shows perf-budget PERF_BUDGET_LIB=libalpha.so PERF_BUDGET_TABLE_default=verus/pb.txt)" \
  "PERF_BUDGET_LIB='libalpha.so' PERF_BUDGET_BUILDS='default' PERF_BUDGET_TABLE_default='verus/pb.txt' PERF_BUDGET_FLAGS_default='' PERF_BUDGET_CARGO_FLAGS='' PERF_BUDGET_TARGET_DIR='target' PERF_BUDGET_SELFTEST_EXPORT='' sh $home/make/perf-budget.sh check"
expect "make -n perf-budget-print, challoc's two quanta" \
  "$(shows perf-budget-print PERF_BUDGET_LIB=libchalloc.so PERF_BUDGET_BUILDS='q16  q8' PERF_BUDGET_TABLE_q16=verus/perf-budget.txt PERF_BUDGET_TABLE_q8=verus/perf-budget-q8.txt PERF_BUDGET_FLAGS_q8='--no-default-features --features quantum8' PERF_BUDGET_CARGO_FLAGS=--locked CARGO_TARGET_DIR=/t PERF_BUDGET_SELFTEST_EXPORT=free)" \
  "PERF_BUDGET_LIB='libchalloc.so' PERF_BUDGET_BUILDS='q16 q8' PERF_BUDGET_TABLE_q16='verus/perf-budget.txt' PERF_BUDGET_FLAGS_q16='' PERF_BUDGET_TABLE_q8='verus/perf-budget-q8.txt' PERF_BUDGET_FLAGS_q8='--no-default-features --features quantum8' PERF_BUDGET_CARGO_FLAGS='--locked' PERF_BUDGET_TARGET_DIR='/t' PERF_BUDGET_SELFTEST_EXPORT='free' sh $home/make/perf-budget.sh print"
# skip-summary passes the log and the manifest as skip-summary.sh's
# two arguments, blanks around them dropped.
expect "make -n skip-summary, challoc's cell" \
  "$(shows skip-summary SKIP_LOG=' test.log ' SKIP_MANIFEST=ci/expected-skips/x86_64-glibc.txt)" \
  "sh $home/make/skip-summary.sh 'test.log' 'ci/expected-skips/x86_64-glibc.txt'"
# glibc-max passes the library and the version as glibc-max.sh's two
# arguments, blanks around them dropped.
expect "make -n glibc-max, challoc's library" \
  "$(shows glibc-max GLIBC_MAX_LIB=' .ci/target/release/libchalloc.so ' GLIBC_MAX=2.44)" \
  "sh $home/make/glibc-max.sh '.ci/target/release/libchalloc.so' '2.44'"
# known-failures passes the log and the list as known-failures.sh's
# arguments, blanks around them dropped, and EXTRA as a third only when
# it is set.
expect "make -n known-failures, no EXTRA" \
  "$(shows known-failures KNOWN_FAILURES_LOG=' test.log ' KNOWN_FAILURES_LIST=ci/known-failures.txt KNOWN_FAILURES_EXTRA=' ')" \
  "sh $home/make/known-failures.sh 'test.log' 'ci/known-failures.txt'"
expect "make -n known-failures, challoc's cgroup verdicts as EXTRA" \
  "$(shows known-failures KNOWN_FAILURES_LOG=test.log KNOWN_FAILURES_LIST=ci/known-failures.txt KNOWN_FAILURES_EXTRA=ci/cgroup-failures.sh)" \
  "sh $home/make/known-failures.sh 'test.log' 'ci/known-failures.txt' 'ci/cgroup-failures.sh'"
# header-check passes the upstream directory and the prefixes as one
# argument each, blanks around them dropped, and each header as its own.
expect "make -n header-check, the PCRE2 port's headers, the default upstream" \
  "$(shows header-check HEADER_CHECK_HEADERS=' include/pcre2.h  include/pcre2posix.h ' HEADER_CHECK_PREFIXES=' PCRE2_ REG_ ')" \
  "sh $home/make/header-check.sh '/usr/include' 'PCRE2_ REG_' 'include/pcre2.h' 'include/pcre2posix.h'"
expect "make -n header-check, another upstream" \
  "$(shows header-check HEADER_CHECK_HEADERS=include/foo.h HEADER_CHECK_PREFIXES=FOO_ HEADER_CHECK_UPSTREAM=/opt/foo/include)" \
  "sh $home/make/header-check.sh '/opt/foo/include' 'FOO_' 'include/foo.h'"
# abi-elf passes the library, the map, the SONAME and the needs list as
# one argument each, blanks around them dropped, TLS_MAX only when it
# or DEFAULTS is set (empty for DEFAULTS alone) and DEFAULTS only when
# it is set.
expect "make -n abi-elf, the default needs, no TLS_MAX" \
  "$(shows abi-elf ABI_ELF_LIB=' target/release/libfoo.so.1 ' ABI_ELF_MAP=maps/libfoo.map ABI_ELF_SONAME=libfoo.so.1 ABI_ELF_TLS_MAX=' ' ABI_ELF_DEFAULTS=' ')" \
  "sh $home/make/abi-elf.sh 'target/release/libfoo.so.1' 'maps/libfoo.map' 'libfoo.so.1' 'libc.so.6 ld-linux-x86-64.so.2 ld-linux-aarch64.so.1'"
expect "make -n abi-elf, the PCRE2 port's library, its needs and TLS_MAX" \
  "$(shows abi-elf ABI_ELF_LIB=target/release/libpcre2-8.so.0 ABI_ELF_MAP=maps/libpcre2-8.map ABI_ELF_SONAME=libpcre2-8.so.0 ABI_ELF_NEEDED=' libc.so.6  libm.so.6 ' ABI_ELF_TLS_MAX=512)" \
  "sh $home/make/abi-elf.sh 'target/release/libpcre2-8.so.0' 'maps/libpcre2-8.map' 'libpcre2-8.so.0' 'libc.so.6 libm.so.6' '512'"
expect "make -n abi-elf, DEFAULTS alone" \
  "$(shows abi-elf ABI_ELF_LIB=libfoo.so.1 ABI_ELF_MAP=foo.map ABI_ELF_SONAME=libfoo.so.1 ABI_ELF_DEFAULTS=' foo@V2  bar@V1 ')" \
  "sh $home/make/abi-elf.sh 'libfoo.so.1' 'foo.map' 'libfoo.so.1' 'libc.so.6 ld-linux-x86-64.so.2 ld-linux-aarch64.so.1' '' 'foo@V2 bar@V1'"
expect "make -n abi-elf, TLS_MAX and DEFAULTS" \
  "$(shows abi-elf ABI_ELF_LIB=libfoo.so.1 ABI_ELF_MAP=foo.map ABI_ELF_SONAME=libfoo.so.1 ABI_ELF_TLS_MAX=512 ABI_ELF_DEFAULTS=foo@V2)" \
  "sh $home/make/abi-elf.sh 'libfoo.so.1' 'foo.map' 'libfoo.so.1' 'libc.so.6 ld-linux-x86-64.so.2 ld-linux-aarch64.so.1' '512' 'foo@V2'"
# kani-quotes passes the directory and the roots as one argument each,
# blanks around them dropped, and SKIP only when it is set.
expect "make -n kani-quotes, the defaults" \
  "$(shows kani-quotes KANI_QUOTES_SKIP=' ')" \
  "sh $home/make/kani-quotes.sh 'verus/seams' '.'"
expect "make -n kani-quotes, a vstd root and a skipped record" \
  "$(shows kani-quotes KANI_QUOTES_DIR=' docs/seams ' KANI_QUOTES_ROOTS='. /opt/vstd/src' KANI_QUOTES_SKIP='kani-s3.md  kani-s5.md')" \
  "sh $home/make/kani-quotes.sh 'docs/seams' '. /opt/vstd/src' 'kani-s3.md kani-s5.md'"
# deviations passes the results, the list and the ledger (by default
# docs/abi), blanks around them dropped, and --update first only when
# DEVIATIONS_UPDATE is set.
expect "make -n deviations, the default ledger" \
  "$(shows deviations DEVIATIONS_RESULTS=' target/conformance/results ' DEVIATIONS_LIST=tests/upstream/deviations.txt DEVIATIONS_UPDATE=' ')" \
  "sh $home/make/deviations.sh 'target/conformance/results' 'tests/upstream/deviations.txt' 'docs/abi'"
expect "make -n deviations, a ledger file and --update" \
  "$(shows deviations DEVIATIONS_RESULTS=res DEVIATIONS_LIST=dev.txt DEVIATIONS_LEDGER=' docs/abi-changes.md ' DEVIATIONS_UPDATE=1)" \
  "sh $home/make/deviations.sh --update 'res' 'dev.txt' 'docs/abi-changes.md'"
# known-cites passes the table, the ledger (by default docs/abi) and the
# repositories as one argument each, blanks around them dropped, and
# KNOWN_CITES_OFFLINE and KNOWN_CITES_MACRO stripped in the script's
# environment, always (an empty one the script reads as unset).
expect "make -n known-cites, the default ledger" \
  "$(shows known-cites KNOWN_CITES_FILE=' fuzz/diff/known.c ' KNOWN_CITES_REPO=o/port KNOWN_CITES_MACRO=' ')" \
  "KNOWN_CITES_OFFLINE='' KNOWN_CITES_MACRO='' sh $home/make/known-cites.sh 'fuzz/diff/known.c' 'docs/abi' 'o/port'"
expect "make -n known-cites, KNOWN_CITES_OFFLINE=1" \
  "$(shows known-cites KNOWN_CITES_FILE=known.c KNOWN_CITES_REPO=o/port KNOWN_CITES_OFFLINE=' 1 ')" \
  "KNOWN_CITES_OFFLINE='1' KNOWN_CITES_MACRO='' sh $home/make/known-cites.sh 'known.c' 'docs/abi' 'o/port'"
expect "make -n known-cites, a ledger file, an old name and a macro" \
  "$(shows known-cites KNOWN_CITES_FILE=src/known.rs KNOWN_CITES_LEDGER=' docs/abi-changes.md ' KNOWN_CITES_REPO='o/port  old/name' KNOWN_CITES_MACRO=' known! ')" \
  "KNOWN_CITES_OFFLINE='' KNOWN_CITES_MACRO='known!' sh $home/make/known-cites.sh 'src/known.rs' 'docs/abi-changes.md' 'o/port old/name'"
# consumers-run passes the swap directory and each name as one argument,
# and the directories (by default tests/consumers and target/consumers),
# the sonames and the prefix stripped in the script's environment,
# always (an empty one the script reads as unset).
expect "make -n consumers-run, the defaults" \
  "$(shows consumers-run CONSUMERS_LIB=' target/consumers/lib ' CONSUMERS_SONAME=' ')" \
  "CONSUMERS_DIR='tests/consumers' CONSUMERS_WORK='target/consumers' CONSUMERS_SONAME='' CONSUMERS_PREFIX='' sh $home/make/consumers.sh run 'target/consumers/lib'"
expect "make -n consumers-run, names, sonames, a prefix and directories" \
  "$(shows consumers-run CONSUMERS_LIB=swap CONSUMERS_NAMES=' grep  git ' CONSUMERS_SONAME='libfoo.so.1  libfoo-posix.so.3' CONSUMERS_PREFIX=' CG_FOO ' CONSUMERS_DIR=' t/c ' CONSUMERS_WORK=' w ')" \
  "CONSUMERS_DIR='t/c' CONSUMERS_WORK='w' CONSUMERS_SONAME='libfoo.so.1 libfoo-posix.so.3' CONSUMERS_PREFIX='CG_FOO' sh $home/make/consumers.sh run 'swap' 'grep' 'git'"

# verify runs every target VERIFY_TARGETS lists, in order, each with the
# command line's variables. Under -n make prints its loop (a line naming
# $(MAKE), which -n runs) before the targets' commands; its $t is text.
# shellcheck disable=SC2016
expect "make -n verify prints its loop over VERIFY_TARGETS" "$(shows verify VERUS_BASE=none | head -n 1 | sed 's/ [^ ]*make -r --no-print/ make -r --no-print/')" \
  'for t in verus kani; do echo "verify: make $t"; make -r --no-print-directory $t || exit 1; done'
expect "make -n verify, the default (verus kani)" "$(shows verify VERUS_BASE=none VERUS_THREADS=8 | sed 1d)" \
  "verify: make verus
$(tag target)
mkdir -p target/
cargo clean --locked -p alpha -p beta --target-dir target/verus-partial
cargo verus focus --locked -p alpha -p beta -j 1 -- --time-expanded --output-json --num-threads 8 > target/verus-stats.json
verus-count --floor verus/FLOOR --rlimit target/verus-stats.json --summary --no-base .
verify: make kani
sh $home/make/kani.sh"
expect "make -n verify, a port's own list" "$(shows verify VERUS_BASE=none VERIFY_TARGETS='verus-proofs kani-regular' | sed 1d)" \
  "verify: make verus-proofs
$(tag target)
mkdir -p target/
cargo clean --locked -p alpha -p beta --target-dir target/verus-partial
cargo verus focus --locked -p alpha -p beta -j 1 -- --time-expanded --output-json > target/verus-stats.json
verify: make kani-regular
KANI_JOBS= KANI_FORMAT=regular KANI_CBMC_ARGS='--verbosity 9' KANI_FAIL_PATTERN='warning: ignoring' sh $home/make/kani.sh"
if make -s -n -C "$port" verify VERIFY_TARGETS= > "$tmp/out" 2> "$tmp/err"; then
  fail "make -n verify VERIFY_TARGETS=: got = success, want = failure"
fi
grep -qF 'VERIFY_TARGETS is empty' "$tmp/err" \
  || { cat "$tmp/err" >&2; fail "make -n verify VERIFY_TARGETS=: got = another message, want = VERIFY_TARGETS is empty"; }
[ ! -s "$tmp/out" ] || { cat "$tmp/out" >&2; fail "make -n verify VERIFY_TARGETS=: got = commands, want = none"; }
echo "ok make -n verify fails an empty VERIFY_TARGETS"
# refuses_make WHAT MESSAGE ARGS...: `make -n ARGS` in the port fails
# with MESSAGE and runs no command.
refuses_make() {
  what=$1 msg=$2
  shift 2
  if make -s -n -C "$port" "$@" > "$tmp/out" 2> "$tmp/err"; then
    fail "$what: got = success, want = failure"
  fi
  grep -qF "$msg" "$tmp/err" || { cat "$tmp/err" >&2; fail "$what: got = another message, want = $msg"; }
  [ ! -s "$tmp/out" ] || { cat "$tmp/out" >&2; fail "$what: got = commands, want = none"; }
  echo "ok $what fails"
}
refuses_make "make -n verify naming verify" "VERIFY_TARGETS names verify" \
  verify VERUS_BASE=none VERIFY_TARGETS='verus verify'
# A listed name with a file or directory of its name in the port's root
# (a port's fuzz/ beside VERIFY_TARGETS' fuzz, with no rule or one not
# .PHONY) would be taken as done. The kit's own targets are .PHONY, so
# the port's verus/ directory leaves verus alone.
mkdir -p "$port/fuzz" "$port/verus"
refuses_make "make -n verify naming the port's fuzz/" "VERIFY_TARGETS names fuzz, a file or directory" \
  verify VERUS_BASE=none VERIFY_TARGETS='kani fuzz'
make -s -n -C "$port" verify VERUS_BASE=none > /dev/null ||
  fail "make -n verify, the default beside a verus/ directory: got = failure, want = success"
echo "ok make -n verify takes the kit's verus beside a verus/ directory"
rmdir "$port/fuzz"
refuses_make "make -n kani-regular with an empty KANI_IGNORING_PATTERN" "KANI_IGNORING_PATTERN is empty" \
  kani-regular KANI_IGNORING_PATTERN=
# CBMC takes the first --verbosity, so a port's own would override the 9.
refuses_make "make -n kani-regular with a --verbosity in KANI_CBMC_ARGS" "KANI_CBMC_ARGS sets --verbosity" \
  kani-regular KANI_CBMC_ARGS='--unwind 4 --verbosity 0'
refuses_make "make -n kani-regular with --verbosity=1 in KANI_CBMC_ARGS" "KANI_CBMC_ARGS sets --verbosity" \
  kani-regular KANI_CBMC_ARGS=--verbosity=1
# The mutants targets take MUTANTS_BASE, MUTANTS_ARGS, MUTANTS_SHARD and
# MUTANTS_SHARDS from the command line or the environment alone: a value
# that a makefile sets fails each of them, since it would beat the
# checks' own (the mutants check's VERUS_BASE, every list for
# mutants-check, the foreach's MUTANTS_SHARD in the environment). An
# empty one too: MUTANTS_SHARD = and MUTANTS_SHARDS = would have each
# shard of mutants-all run every mutant.
cp "$port/Makefile" "$tmp/Makefile.mutants"
printf '%s\n' 'VERUS_CRATES = alpha beta' 'MUTANTS_BASE = HEAD' "$pin" > "$port/Makefile"
for t in verus-mutants verus-mutants-all verus-mutants-check; do
  refuses_make "make -n $t with MUTANTS_BASE in the port's Makefile" "MUTANTS_BASE is set in a makefile" \
    "$t" VERUS_BASE=0123abc
done
printf '%s\n' 'VERUS_CRATES = alpha beta' 'MUTANTS_ARGS = verus/mutants/T1.tsv' "$pin" > "$port/Makefile"
refuses_make "make -n verus-mutants-check with MUTANTS_ARGS in the port's Makefile" \
  "MUTANTS_ARGS is set in a makefile" verus-mutants-check
printf '%s\n' 'VERUS_CRATES = alpha beta' 'MUTANTS_SHARD = 1' "$pin" > "$port/Makefile"
export MUTANTS_SHARD=2 MUTANTS_SHARDS=2
refuses_make "make -n verus-mutants-all with MUTANTS_SHARD in the port's Makefile" \
  "MUTANTS_SHARD is set in a makefile" verus-mutants-all
unset MUTANTS_SHARD MUTANTS_SHARDS
printf '%s\n' 'VERUS_CRATES = alpha beta' 'override MUTANTS_SHARDS = 3' "$pin" > "$port/Makefile"
refuses_make "make -n verus-mutants-all with an override of MUTANTS_SHARDS in the port's Makefile" \
  "MUTANTS_SHARDS is set in a makefile" verus-mutants-all MUTANTS_SHARDS=2
# An empty assignment fails as a value does, each target and each of
# the four, with the shard in the environment as the foreach puts it.
export MUTANTS_SHARD=2 MUTANTS_SHARDS=2
for v in MUTANTS_BASE MUTANTS_ARGS MUTANTS_SHARD MUTANTS_SHARDS; do
  printf '%s\n' 'VERUS_CRATES = alpha beta' "$v =" "$pin" > "$port/Makefile"
  for t in verus-mutants verus-mutants-all verus-mutants-check; do
    refuses_make "make -n $t with an empty $v in the port's Makefile" "$v is set in a makefile" "$t"
  done
done
printf '%s\n' 'VERUS_CRATES = alpha beta' 'MUTANTS_SHARD :=' 'MUTANTS_SHARDS :=' "$pin" > "$port/Makefile"
refuses_make "make -n verus-mutants-all with MUTANTS_SHARD := and MUTANTS_SHARDS := in the port's Makefile" \
  "MUTANTS_SHARD is set in a makefile" verus-mutants-all
unset MUTANTS_SHARD MUTANTS_SHARDS
# A makefile's VERUS_BASE chooses nothing: the command line's wins.
printf '%s\n' 'VERUS_CRATES = alpha beta' 'VERUS_BASE = 0123abc' "$pin" > "$port/Makefile"
expect "make -n verus-mutants, a VERUS_BASE in the port's Makefile" \
  "$(shows verus-mutants VERUS_BASE=4567def)" \
  "VERUS_CRATES='alpha beta' VERUS_CARGO_FLAGS='' VERUS_FLAGS='' VERUS_THREADS='' KANI_ARGS='' sh $home/make/mutants.sh --changed 4567def"
cp "$tmp/Makefile.mutants" "$port/Makefile"
# The recipe gets the shard as the command line or the environment gives
# it, though the kit exports neither, and no shard when none is given:
# make (not -n) runs a recipe that prints what it got; the recipe's
# shell expands it there.
# shellcheck disable=SC2016
printf 'include Makefile\nshard-env:\n\t%s\n' \
  '@echo "shard=$${MUTANTS_SHARD-unset} of $${MUTANTS_SHARDS-unset}"' > "$port/shard.mk"
got=$(MUTANTS_SHARD=2 MUTANTS_SHARDS=3 make -s -C "$port" -f shard.mk shard-env)
expect "a recipe's MUTANTS_SHARD and MUTANTS_SHARDS from the environment" "$got" "shard=2 of 3"
got=$(make -s -C "$port" -f shard.mk shard-env MUTANTS_SHARD=1 MUTANTS_SHARDS=2)
expect "a recipe's MUTANTS_SHARD and MUTANTS_SHARDS from the command line" "$got" "shard=1 of 2"
got=$(make -s -C "$port" -f shard.mk shard-env)
expect "a recipe's MUTANTS_SHARD and MUTANTS_SHARDS when none is given" "$got" "shard=unset of unset"
mv "$port/shard.mk" "$tmp/shard.mk"
# The foreach's shard comes in the environment, and passes.
expect "make -n verus-mutants-all, a shard in the environment" \
  "$(export MUTANTS_SHARD=2 MUTANTS_SHARDS=2; shows verus-mutants-all)" \
  "VERUS_CRATES='alpha beta' VERUS_CARGO_FLAGS='' VERUS_FLAGS='' VERUS_THREADS='' KANI_ARGS='' sh $home/make/mutants.sh"
refuses_make "make -n lint-unsafe with no UNSAFE_CRATES" "UNSAFE_CRATES is empty" lint-unsafe
refuses_make "make -n lint-unsafe with a blank UNSAFE_CRATES" "UNSAFE_CRATES is empty" lint-unsafe UNSAFE_CRATES=' '
refuses_make "make -n noalias with no NOALIAS_CRATE" "NOALIAS_CRATE is empty" noalias NOALIAS_TYPE=Heap
refuses_make "make -n noalias with no NOALIAS_TYPE" "NOALIAS_TYPE is empty" noalias NOALIAS_CRATE=alpha
refuses_make "make -n noalias with a blank NOALIAS_BUILDS" "NOALIAS_BUILDS is empty" \
  noalias NOALIAS_CRATE=alpha NOALIAS_TYPE=Heap NOALIAS_BUILDS=' '
for t in codegen codegen-capture codegen-compare; do
  refuses_make "make -n $t with no CODEGEN_LIB" "CODEGEN_LIB is empty" $t
  refuses_make "make -n $t with a blank CODEGEN_BUILDS" "CODEGEN_BUILDS is empty" \
    $t CODEGEN_LIB=libalpha.so CODEGEN_BUILDS=' '
done
for t in codegen-capture codegen-compare; do
  refuses_make "make -n $t with a blank CODEGEN_DIR" "CODEGEN_DIR is empty" $t CODEGEN_LIB=libalpha.so CODEGEN_DIR=' '
done
for t in perf-budget perf-budget-print; do
  refuses_make "make -n $t with no PERF_BUDGET_LIB" "PERF_BUDGET_LIB is empty" $t
  refuses_make "make -n $t with a blank PERF_BUDGET_BUILDS" "PERF_BUDGET_BUILDS is empty" \
    $t PERF_BUDGET_LIB=libalpha.so PERF_BUDGET_BUILDS=' '
done
refuses_make "make -n skip-summary with no SKIP_LOG" "SKIP_LOG is empty" skip-summary SKIP_MANIFEST=skips.txt
refuses_make "make -n skip-summary with a blank SKIP_MANIFEST" "SKIP_MANIFEST is empty" skip-summary SKIP_LOG=test.log SKIP_MANIFEST=' '
refuses_make "make -n glibc-max with no GLIBC_MAX_LIB" "GLIBC_MAX_LIB is empty" glibc-max GLIBC_MAX=2.44
refuses_make "make -n glibc-max with a blank GLIBC_MAX" "GLIBC_MAX is empty" glibc-max GLIBC_MAX_LIB=libalpha.so GLIBC_MAX=' '
refuses_make "make -n known-failures with no KNOWN_FAILURES_LOG" "KNOWN_FAILURES_LOG is empty" known-failures KNOWN_FAILURES_LIST=known.txt
refuses_make "make -n known-failures with a blank KNOWN_FAILURES_LIST" "KNOWN_FAILURES_LIST is empty" known-failures KNOWN_FAILURES_LOG=test.log KNOWN_FAILURES_LIST=' '
refuses_make "make -n header-check with no HEADER_CHECK_HEADERS" "HEADER_CHECK_HEADERS is empty" header-check HEADER_CHECK_PREFIXES=FOO_
refuses_make "make -n header-check with a blank HEADER_CHECK_PREFIXES" "HEADER_CHECK_PREFIXES is empty" header-check HEADER_CHECK_HEADERS=include/foo.h HEADER_CHECK_PREFIXES=' '
refuses_make "make -n header-check with a blank HEADER_CHECK_UPSTREAM" "HEADER_CHECK_UPSTREAM is empty" header-check HEADER_CHECK_HEADERS=include/foo.h HEADER_CHECK_PREFIXES=FOO_ HEADER_CHECK_UPSTREAM=' '
refuses_make "make -n abi-elf with no ABI_ELF_LIB" "ABI_ELF_LIB is empty" abi-elf ABI_ELF_MAP=foo.map ABI_ELF_SONAME=libfoo.so.1
refuses_make "make -n abi-elf with a blank ABI_ELF_MAP" "ABI_ELF_MAP is empty" abi-elf ABI_ELF_LIB=libfoo.so.1 ABI_ELF_MAP=' ' ABI_ELF_SONAME=libfoo.so.1
refuses_make "make -n abi-elf with no ABI_ELF_SONAME" "ABI_ELF_SONAME is empty" abi-elf ABI_ELF_LIB=libfoo.so.1 ABI_ELF_MAP=foo.map
refuses_make "make -n abi-elf with a blank ABI_ELF_NEEDED" "ABI_ELF_NEEDED is empty" abi-elf ABI_ELF_LIB=libfoo.so.1 ABI_ELF_MAP=foo.map ABI_ELF_SONAME=libfoo.so.1 ABI_ELF_NEEDED=' '
refuses_make "make -n kani-quotes with a blank KANI_QUOTES_DIR" "KANI_QUOTES_DIR is empty" kani-quotes KANI_QUOTES_DIR=' '
refuses_make "make -n kani-quotes with no KANI_QUOTES_ROOTS" "KANI_QUOTES_ROOTS is empty" kani-quotes KANI_QUOTES_ROOTS=
refuses_make "make -n deviations with no DEVIATIONS_RESULTS" "DEVIATIONS_RESULTS is empty" deviations DEVIATIONS_LIST=dev.txt
refuses_make "make -n deviations with a blank DEVIATIONS_LIST" "DEVIATIONS_LIST is empty" deviations DEVIATIONS_RESULTS=res DEVIATIONS_LIST=' '
refuses_make "make -n deviations with no DEVIATIONS_LEDGER" "DEVIATIONS_LEDGER is empty" deviations DEVIATIONS_RESULTS=res DEVIATIONS_LIST=dev.txt DEVIATIONS_LEDGER=
refuses_make "make -n deviations with DEVIATIONS_UPDATE=0" "DEVIATIONS_UPDATE is '0': set it to 1" deviations DEVIATIONS_RESULTS=res DEVIATIONS_LIST=dev.txt DEVIATIONS_UPDATE=0
refuses_make "make -n deviations with DEVIATIONS_UPDATE=no" "DEVIATIONS_UPDATE is 'no': set it to 1" deviations DEVIATIONS_RESULTS=res DEVIATIONS_LIST=dev.txt DEVIATIONS_UPDATE=no
refuses_make "make -n known-cites with no KNOWN_CITES_FILE" "KNOWN_CITES_FILE is empty" known-cites KNOWN_CITES_REPO=o/port
refuses_make "make -n known-cites with a blank KNOWN_CITES_LEDGER" "KNOWN_CITES_LEDGER is empty" known-cites KNOWN_CITES_FILE=known.c KNOWN_CITES_LEDGER=' ' KNOWN_CITES_REPO=o/port
refuses_make "make -n known-cites with no KNOWN_CITES_REPO" "KNOWN_CITES_REPO is empty" known-cites KNOWN_CITES_FILE=known.c
refuses_make "make -n known-cites with KNOWN_CITES_OFFLINE=0" "KNOWN_CITES_OFFLINE is '0': set it to 1" known-cites KNOWN_CITES_FILE=known.c KNOWN_CITES_REPO=o/port KNOWN_CITES_OFFLINE=0
refuses_make "make -n consumers-run with no CONSUMERS_LIB" "CONSUMERS_LIB is empty" consumers-run
refuses_make "make -n consumers-run with a blank CONSUMERS_DIR" "CONSUMERS_DIR is empty" consumers-run CONSUMERS_LIB=swap CONSUMERS_DIR=' '
refuses_make "make -n consumers-run with no CONSUMERS_WORK" "CONSUMERS_WORK is empty" consumers-run CONSUMERS_LIB=swap CONSUMERS_WORK=
refuses_make "make -n kit-calls with no KIT_CALLS" "KIT_CALLS is empty" kit-calls KIT_CALLS=
refuses_make "make -n kit-calls with a blank KIT_CALLS_RULES" "KIT_CALLS_RULES is empty" kit-calls KIT_CALLS_RULES=' '

# --- kit-calls ---------------------------------------------------------------
# kit-calls writes chainctl's resolved configuration to a temporary file,
# runs the checker over it with the rules file, and removes it. A stub
# chainctl logs its arguments and directory and prints a workflow (or
# fails, under STUB_EXPLAIN_FAIL); a stub checker logs its arguments and
# the file's contents and exits STUB_CALLS_RC. kit/kit-calls-test.sh
# runs the real ones over the templates.
kc=$tmp/kitcalls
mkdir "$kc"
cat > "$kc/chainctl" <<EOF
#!/bin/sh
echo "chainctl \$* in \$(pwd)" > "$kc/explain.log"
echo '{"jobs":{"c":{}}}'
[ -z "\${STUB_EXPLAIN_FAIL-}" ] || { echo 'explain: refused' >&2; exit 1; }
EOF
cat > "$kc/calls" <<EOF
#!/bin/sh
echo "calls \$1 \$2" > "$kc/calls.log"
cat "\$3" >> "$kc/calls.log"
echo "\$3" > "$kc/file"
echo "ok checked"
exit "\${STUB_CALLS_RC:-0}"
EOF
chmod +x "$kc/chainctl" "$kc/calls"
# kitcalls ARG...: make kit-calls in the port with the stubs; its output
# in $tmp/out.
kitcalls() {
  rm -f "$kc/explain.log" "$kc/calls.log" "$kc/file"
  PATH=$kc:$PATH make -s -C "$port" kit-calls KIT_CALLS="$kc/calls" "$@" > "$tmp/out" 2>&1
}
kitcalls || { cat "$tmp/out" >&2; fail "make kit-calls, stubs: got = failure, want = success"; }
expect "make kit-calls runs chainctl checks explain --output=json in the port" "$(cat "$kc/explain.log")" \
  "chainctl checks explain --output=json . in $(cd "$port" && pwd)"
expect "make kit-calls passes the rules file and explain's output to the checker" "$(cat "$kc/calls.log")" \
  'calls -rules ci/kit-calls.rules
{"jobs":{"c":{}}}'
expect "make kit-calls prints the checker's lines" "$(cat "$tmp/out")" "ok checked"
case $(cat "$kc/file") in
  "$port"/*) fail "make kit-calls wrote the configuration in the port: $(cat "$kc/file")" ;;
esac
[ ! -e "$(cat "$kc/file")" ] || fail "make kit-calls left its temporary file $(cat "$kc/file")"
echo "ok make kit-calls removes its temporary file, outside the port"
kitcalls KIT_CALLS_RULES=' r/x.rules ' || { cat "$tmp/out" >&2; fail "make kit-calls KIT_CALLS_RULES: got = failure"; }
expect "make kit-calls passes KIT_CALLS_RULES stripped" "$(head -1 "$kc/calls.log")" "calls -rules r/x.rules"
for rc in 1 2; do
  if STUB_CALLS_RC=$rc kitcalls; then fail "make kit-calls, checker exit $rc: got = success, want = failure"; fi
  [ ! -e "$(cat "$kc/file")" ] || fail "make kit-calls, checker exit $rc: left its temporary file"
  echo "ok make kit-calls fails when the checker exits $rc"
done
if STUB_EXPLAIN_FAIL=1 kitcalls; then fail "make kit-calls, explain fails: got = success, want = failure"; fi
[ ! -e "$kc/calls.log" ] || fail "make kit-calls, explain fails: got = the checker ran, want = it does not"
for line in 'explain: refused' '{"jobs":{"c":{}}}' 'kit-calls: chainctl checks explain --output=json . failed'; do
  grep -qxF "$line" "$tmp/out" \
    || { cat "$tmp/out" >&2; fail "make kit-calls, explain fails: no line $line"; }
done
echo "ok make kit-calls fails when explain fails, printing what it wrote, and runs no checker"
# The no-kit guard kit/count/README.md gives ports lists every kit
# target, so each fails with the kit's message where the package is
# missing: proved_port_phony and verify, in that order.
readme_targets=$(sed -n 's/^  PROVED_PORT_TARGETS = //p' kit/count/README.md)
mk_targets="$(sed -n 's/^proved_port_phony = //p' kit/make/proved-port.mk) verify"
expect "kit/count/README.md's PROVED_PORT_TARGETS are proved-port.mk's targets" "$readme_targets" "$mk_targets"
# lint-unsafe.sh's root reader is awk, and the check environments have
# BusyBox's: its self-test passes with the tools here, needing no cargo.
# kit/lint-unsafe-test.sh runs the rest of it with cargo.
sh "$home/make/lint-unsafe.sh" --self-test > "$tmp/out" 2>&1 \
  || { cat "$tmp/out" >&2; fail "lint-unsafe.sh --self-test: got = failure, want = success"; }
if grep -v '^ok   \|^===' "$tmp/out"; then fail "lint-unsafe.sh --self-test printed a line other than ok"; fi
echo "ok lint-unsafe.sh's self-test passes with these tools ($(grep -c '^ok' "$tmp/out") planted roots)"
if UNSAFE_CRATES='' sh "$home/make/lint-unsafe.sh" "$port" > "$tmp/out" 2>&1; then rc=0; else rc=$?; fi
if [ "$rc" -ne 2 ] || ! grep -qF 'UNSAFE_CRATES is empty' "$tmp/out"; then
  cat "$tmp/out" >&2
  fail "lint-unsafe.sh, no UNSAFE_CRATES: got = exit $rc, want = exit 2 naming UNSAFE_CRATES"
fi
echo "ok lint-unsafe.sh refuses a run with no UNSAFE_CRATES (exit 2)"
# noalias.sh's scan is grep, sed and the shell, the check environments'
# BusyBox ones: its self-test (challoc's fixtures) passes with the tools
# here, needing no cargo. kit/noalias-test.sh runs it with cargo.
sh "$home/make/noalias.sh" --self-test > "$tmp/out" 2>&1 \
  || { cat "$tmp/out" >&2; fail "noalias.sh --self-test: got = failure, want = success"; }
[ "$(grep -c '^self-test: ok ' "$tmp/out")" -eq 5 ] && [ "$(wc -l < "$tmp/out")" -eq 5 ] \
  || { cat "$tmp/out" >&2; fail "noalias.sh --self-test: got = another output, want = five ok lines"; }
echo "ok noalias.sh's self-test passes with these tools (5 fixtures)"
for bad in "NOALIAS_CRATE=" "NOALIAS_TYPE=" "NOALIAS_TYPE=heap:Heap" "NOALIAS_TYPE=heap::" \
  "NOALIAS_TYPE=heap::2Heap" "NOALIAS_CRATE=a.b" "NOALIAS_BUILDS=q-8"; do
  if env NOALIAS_CRATE=alpha NOALIAS_TYPE=heap::Heap "$bad" sh "$home/make/noalias.sh" "$port" > "$tmp/out" 2>&1; then rc=0; else rc=$?; fi
  if [ "$rc" -ne 2 ] || ! grep -qF "${bad%%=*}" "$tmp/out"; then
    cat "$tmp/out" >&2
    fail "noalias.sh, $bad: got = exit $rc, want = exit 2 naming ${bad%%=*}"
  fi
  echo "ok noalias.sh refuses $bad (exit 2)"
done
# Run for real: a port's target that fails fails verify, and the targets
# after it do not run.
cp "$port/Makefile" "$tmp/Makefile.verify"
printf '%s\n' "$pin" 'VERIFY_TARGETS = first broken last' 'first:' '	@echo ran first' 'broken:' '	@false' 'last:' '	@echo ran last' \
  > "$port/Makefile"
if make -s -C "$port" verify > "$tmp/out" 2>&1; then
  cat "$tmp/out" >&2
  fail "make verify with a failing target: got = success, want = failure"
fi
expect "make verify stops at the failing target" "$(grep -v -e '^make' "$tmp/out")" "verify: make first
ran first
verify: make broken"
# A listed name with no rule of the port's, beside a gen.sh make's
# built-in `%: %.sh` rule would build it from: the sub-make runs with
# built-in rules off, so it fails rather than write gen and pass.
printf '%s\n' "$pin" 'VERIFY_TARGETS = gen' > "$port/Makefile"
printf 'echo built\n' > "$port/gen.sh"
if make -s -C "$port" verify > "$tmp/out" 2>&1; then
  cat "$tmp/out" >&2
  fail "make verify naming gen, beside gen.sh, with no rule: got = success, want = failure"
fi
grep -q "No rule to make target" "$tmp/out" ||
  { cat "$tmp/out" >&2; fail "make verify naming gen with no rule: got = another failure, want = No rule to make target"; }
[ ! -e "$port/gen" ] || fail "make verify naming gen: got = a gen built from gen.sh, want = none"
rm "$port/gen.sh"
echo "ok make verify fails a listed name with no rule, beside a NAME.sh"
cp "$tmp/Makefile.verify" "$port/Makefile"

# A port that still has its vendored counter's source: nothing builds or
# tests it.
mkdir -p "$port/verus/count"
printf '[package]\nname = "verus-count"\nversion = "0.2.4"\n' > "$port/verus/count/Cargo.toml"
for t in verus verus-count verus-count-test; do
  if shows "$t" VERUS_BASE=none | grep -q -e cargo.build -e cargo.test -e verus/count/; then
    shows "$t" VERUS_BASE=none >&2
    fail "make -n $t, a port with a verus/count/Cargo.toml: got = a counter build or test, want = none"
  fi
done
echo "ok make -n builds and tests no verus/count/Cargo.toml a port still has"

# A port whose Makefile includes a verus/make/ copy of this proved-port.mk
# (where a vendored copy lived) still runs as installed: the counter from
# PATH, nothing built, the pin required.
mkdir -p "$port/verus/make"
cp "$home/make/proved-port.mk" "$home/make/headers.sh" "$home/make/kani.sh" "$home/make/VERUS-FILES" "$port/verus/make/"
cp "$port/Makefile" "$tmp/Makefile.saved"
printf '%s\n' 'VERUS_CRATES = alpha beta' "PROVED_PORT_VERSION = $version" "PROVED_PORT_HOME = $home" \
  'include verus/make/proved-port.mk' > "$port/Makefile"
expect "make -n verus, proved-port.mk included from verus/make/: the counter from PATH, no build" \
  "$(shows verus VERUS_BASE=main)" \
  "$(tag target)
mkdir -p target/
cargo clean --locked -p alpha -p beta --target-dir target/verus-partial
cargo verus focus --locked -p alpha -p beta -j 1 -- --time-expanded --output-json > target/verus-stats.json
verus-count --floor verus/FLOOR --rlimit target/verus-stats.json --summary --base-rev main ."
expect "make -n verus-count-test, proved-port.mk included from verus/make/: no cargo test" \
  "$(shows verus-count-test)" \
  "echo 'verus-count-test: verus-count is not built here; its package tests it'"
expect "make -n verus-headers, proved-port.mk included from verus/make/: no --installed, the installed home" \
  "$(shows verus-headers)" "VERUS_FLOOR=verus/FLOOR sh verus/make/headers.sh ."
# Run for real: headers.sh, here beside a .mk outside PROVED_PORT_HOME,
# still holds the port to PROVED_PORT_HOME's templates (proved-port.mk
# exports it), not to a directory beside the script. A FLOOR copied from
# the installed template passes; drifted, the message names the
# installed template.
had_floor=
[ ! -e "$port/verus/FLOOR" ] || { had_floor=yes; cp "$port/verus/FLOOR" "$tmp/floor.port"; }
cp "$home/templates/verus/FLOOR" "$port/verus/FLOOR"
make -s -C "$port" verus-headers > "$tmp/out" 2>&1 \
  || { cat "$tmp/out" >&2; fail "make verus-headers, proved-port.mk included from verus/make/: got = failure, want = success"; }
grep -qx 'ok verus/FLOOR' "$tmp/out" || { cat "$tmp/out" >&2; fail "make verus-headers, included from verus/make/: verus/FLOOR was not held"; }
awk 'NR == 2 { print "# something the kit never said"; next } { print }' "$home/templates/verus/FLOOR" > "$port/verus/FLOOR"
if make -s -C "$port" verus-headers > "$tmp/out" 2>&1; then
  fail "make verus-headers, proved-port.mk included from verus/make/, a drifted FLOOR: got = success, want = failure"
fi
grep -qF "the header drifted from the kit's ($home/templates/verus/FLOOR)" "$tmp/out" \
  || { cat "$tmp/out" >&2; fail "make verus-headers, included from verus/make/: the message does not name the installed template"; }
if [ -n "$had_floor" ]; then cp "$tmp/floor.port" "$port/verus/FLOOR"; else rm "$port/verus/FLOOR"; fi
echo "ok make verus-headers, proved-port.mk included from verus/make/, holds the port to PROVED_PORT_HOME's templates"
if make -s -n -C "$port" verus-count VERUS_BASE=none PROVED_PORT_VERSION= > "$tmp/out" 2> "$tmp/err"; then
  fail "make -n verus-count, proved-port.mk included from verus/make/, no pin: got = success, want = failure"
fi
grep -q "PROVED_PORT_VERSION is not set" "$tmp/err" \
  || { cat "$tmp/err" >&2; fail "make -n verus-count, proved-port.mk included from verus/make/, no pin: the message does not say so"; }
echo "ok proved-port.mk included from verus/make/ still requires the pin"
cp "$tmp/Makefile.saved" "$port/Makefile"
rm "$port/verus/make/proved-port.mk" "$port/verus/make/headers.sh" "$port/verus/make/kani.sh" \
  "$port/verus/make/VERUS-FILES" "$port/verus/count/Cargo.toml"
rmdir "$port/verus/make" "$port/verus/count"

# --- the guards --------------------------------------------------------------
# A pin KIT does not record, or none, fails every kit target before it
# runs anything; another counter first on PATH fails verus and
# verus-count, the targets that run it.
for t in verus verus-proofs verus-count verus-count-test verus-headers kani kani-list kani-regular verus-mutants verus-mutants-all verus-mutants-check lint-unsafe noalias codegen codegen-capture codegen-compare perf-budget perf-budget-print skip-summary glibc-max known-failures header-check abi-elf kani-quotes deviations known-cites consumers-run kit-calls verify; do
  for p in "PROVED_PORT_VERSION=0.0.0-other" "PROVED_PORT_VERSION="; do
    case $p in
      *=) msg="PROVED_PORT_VERSION is not set" ;;
      *) msg="PROVED_PORT_VERSION is 0.0.0-other, but $home/KIT records tag v$version" ;;
    esac
    if make -s -n -C "$port" "$t" VERUS_BASE=none UNSAFE_CRATES=alpha-capi NOALIAS_CRATE=alpha NOALIAS_TYPE=Heap CODEGEN_LIB=libalpha.so PERF_BUDGET_LIB=libalpha.so "$p" > "$tmp/out" 2> "$tmp/err"; then
      fail "make -n $t $p: got = success, want = failure"
    fi
    grep -qF "$msg" "$tmp/err" \
      || { cat "$tmp/err" >&2; fail "make -n $t $p: got = another message, want = $msg"; }
    [ ! -s "$tmp/out" ] || { cat "$tmp/out" >&2; fail "make -n $t $p: got = commands, want = none"; }
  done
  echo "ok make -n $t fails a pin KIT does not record, and no pin"
done
mkdir "$tmp/stale"
printf '#!/bin/sh\necho "verus-count 0.2.4"\n' > "$tmp/stale/verus-count"
chmod +x "$tmp/stale/verus-count"
for t in verus verus-count; do
  if PATH=$tmp/stale:$PATH make -s -n -C "$port" "$t" VERUS_BASE=none > "$tmp/out" 2> "$tmp/err"; then
    fail "make -n $t, verus-count 0.2.4 first on PATH: got = success, want = failure"
  fi
  grep -q "$home/KIT records tag v$version, but \`verus-count --version\` prints verus-count 0.2.4" "$tmp/err" \
    || { cat "$tmp/err" >&2; fail "make -n $t, a stale counter: the message does not name its version"; }
  [ ! -s "$tmp/out" ] || { cat "$tmp/out" >&2; fail "make -n $t, a stale counter: got = commands, want = none"; }
  echo "ok make -n $t fails another release's counter first on PATH"
done

# A prerequisite the port adds runs before the recipe.
printf '%s\n' 'VERUS_CRATES = alpha' "$pin" 'verus: verus-scan' 'verus-scan:' > "$port/Makefile"
printf '\tsh verus/scan.sh\n' >> "$port/Makefile"
shows verus VERUS_BASE=x | head -n 1 > "$tmp/first"
expect "a port's prerequisite runs first" "$(cat "$tmp/first")" "sh verus/scan.sh"

# --- kani.sh with a stub cargo ----------------------------------------------
bin=$tmp/bin
mkdir -p "$bin" "$tmp/lists"
log=$tmp/cargo.log
# The stub logs each call, answers --version, writes kani-list.json from
# $tmp/lists/<crate>.json for `list` (<crate>-quantum8.json when the call
# has `--features quantum8` and that file exists, as a feature-gated
# harness is listed only with its feature), fails a run of crate
# $STUB_FAIL and prints $STUB_SAY in each run. Its `list` prints the
# build on stdout, as cargo kani does, and for crate $STUB_LIST_FAIL
# fails it, a compile error on stdout and cargo's summary on stderr; for
# crate $STUB_LIST_NONE it passes and writes no kani-list.json. As
# Kani 0.68.0's does, a
# separate `-p` takes every bare word after it, so `-p CRATE list` is a
# usage error (exit 2).
cat > "$bin/cargo" <<EOF
#!/bin/sh
echo "\$*" >> "$log"
[ "\$1" = fetch ] && exit 0
[ "\$2" = --version ] && { echo "cargo-kani \${STUB_VERSION:-0.68.0}"; exit 0; }
crate=default
if [ "\$2" = -p ]; then
  crate=\$3
  [ "\${4-}" != list ] || { echo "error: unexpected argument '--format' found" >&2; exit 2; }
fi
case "\$2" in -p=*) crate=\${2#-p=} ;; esac
json=$tmp/lists/\$crate.json
case " \$* " in
  *" --features quantum8 "*) [ ! -f "$tmp/lists/\$crate-quantum8.json" ] || json=$tmp/lists/\$crate-quantum8.json ;;
esac
case " \$* " in
  *" list "*)
    echo "Compiling \$crate for Kani"
    if [ "\$crate" = "\${STUB_LIST_FAIL:-}" ]; then
      echo "error: crate \$crate contains global ASM, which kani-list-stub does not support"
      echo "error: could not compile \$crate" >&2
      exit 101
    fi
    [ "\$crate" != "\${STUB_LIST_NONE:-}" ] || exit 0
    cp "\$json" kani-list.json; exit 0 ;;
esac
echo "Checking harness of \$crate"
[ -z "\${STUB_SAY:-}" ] || echo "\$STUB_SAY"
[ "\$crate" != "\${STUB_FAIL:-}" ]
EOF
chmod +x "$bin/cargo"

# list CRATE TOTAL NAME...: CRATE's kani-list.json, with TOTAL in its
# totals.
list() {
  c=$1 total=$2
  shift 2
  {
    echo '{'
    echo '  "kani-version": "0.68.0",'
    echo '  "file-version": "0.1",'
    echo '  "standard-harnesses": {'
    echo '    "src/lib.rs": ['
    for h in "$@"; do echo "      \"$h\","; done
    echo '    ]'
    echo '  },'
    echo '  "contract-harnesses": {},'
    echo '  "contracts": [],'
    echo '  "totals": {'
    echo "    \"standard-harnesses\": $total,"
    echo '    "contract-harnesses": 0,'
    echo '    "functions-under-contract": 0'
    echo '  }'
    echo '}'
  } > "$tmp/lists/$c.json"
}
list alpha 3 kani::a_one kani::a_two kani::a_three
list beta 1 kani::b_one
list default 1 kani::d_one

# kani [VAR=VALUE...] -- [ARGS]: kani.sh in the port with the stub cargo,
# the calls it made (all but fetch) in $tmp/calls, its output in
# $tmp/out; its exit status.
kani() {
  : > "$log"
  rc=0
  (cd "$port" && env PATH="$bin:$PATH" "$@" > "$tmp/out" 2>&1) || rc=$?
  grep -v '^fetch' "$log" > "$tmp/calls" || true
  return $rc
}

# runs WHAT WANT VAR=VALUE... [sh $k ARGS]: it passes,
# and its cargo kani calls are WANT.
runs() {
  what=$1 want=$2
  shift 2
  kani "$@" || { cat "$tmp/out" >&2; fail "$what: kani.sh failed"; }
  grep -v -x 'kani --version' "$log" | head -n 1 | grep -qx 'fetch --locked' ||
    fail "$what: no cargo fetch --locked before the kani calls"
  expect "kani.sh $what" "$(cat "$tmp/calls")" "$want"
}

# refuses WHAT CODE VAR=VALUE...: it exits CODE.
refuses() {
  what=$1 code=$2
  shift 2
  rc=0
  kani "$@" || rc=$?
  [ "$rc" -eq "$code" ] || { cat "$tmp/out" >&2; fail "kani.sh $what: exit $rc, want $code"; }
  echo "ok kani.sh $what exits $code"
}

k=$home/make/kani.sh
# A run of every harness lists them first (cargo kani passes a crate
# with none), then runs each crate.
la='kani -p=alpha list --format json'
lb='kani -p=beta list --format json'
runs "runs each crate" "$la
$lb
kani -p=alpha
kani -p=beta" KANI_CRATES="alpha beta" sh "$k"
runs "runs cargo's default selection with no KANI_CRATES" "kani list --format json
kani" sh "$k"
runs "KANI_ONLY" "$la
kani -p=alpha" KANI_CRATES="alpha beta" KANI_ONLY=alpha sh "$k"
runs "KANI_EXCLUDE" "$lb
kani -p=beta" KANI_CRATES="alpha beta" KANI_EXCLUDE=alpha sh "$k"
runs "KANI_HARNESS (the zlib port's foreach), with no listing" "kani -p=beta --harness b_one" \
  KANI_CRATES="alpha beta" KANI_ONLY=beta KANI_HARNESS=b_one sh "$k"
# KANI_EXACT=yes (a mutant's kani check): the full name, that harness
# alone, not every one whose name holds it.
runs "KANI_HARNESS with KANI_EXACT=yes" "kani -p=beta --exact --harness m::b_one" \
  KANI_CRATES="alpha beta" KANI_ONLY=beta KANI_HARNESS=m::b_one KANI_EXACT=yes sh "$k"
runs "KANI_JOBS (the PCRE2 port)" "$la
kani -p=alpha -j 4 --output-format terse" \
  KANI_CRATES=alpha KANI_JOBS=4 sh "$k"
runs "flags, ARGS and CBMC arguments (challoc)" \
  "kani -Z stubbing --features quantum16 -Z extra list --format json
kani -Z stubbing --features quantum16 --output-format regular -Z extra --cbmc-args --verbosity 9" \
  KANI_FLAGS="-Z stubbing --features quantum16" KANI_FORMAT=regular \
  KANI_CBMC_ARGS="--verbosity 9" sh "$k" -Z extra
runs "KANI_VERSION it has" "kani --version
$la
kani -p=alpha" KANI_CRATES=alpha KANI_VERSION=0.68.0 sh "$k"

# A listing that fails (a crate Kani cannot compile) fails the run at
# once, though a stale kani-list.json (a manual `cargo kani list`'s) sits
# in the port's root: no harness runs and no other crate is listed. It
# prints what cargo kani printed on both streams; one that passes prints
# none of its build output.
cp "$tmp/lists/beta.json" "$port/kani-list.json"
refuses "a crate whose listing fails" 1 KANI_CRATES="alpha beta" STUB_LIST_FAIL=alpha sh "$k"
rm -f "$port/kani-list.json"
expect "kani.sh lists and runs nothing after a failed listing, a stale kani-list.json aside" "$(cat "$tmp/calls")" "$la"
for said in "kani: cargo kani list failed for alpha, printing:" \
  "error: crate alpha contains global ASM, which kani-list-stub does not support" "error: could not compile alpha"; do
  grep -qxF "$said" "$tmp/out" ||
    { cat "$tmp/out" >&2; fail "kani.sh, a failed listing: got = no \"$said\", want = it"; }
done
echo "ok kani.sh prints a failed listing's output"
# A listing that passes but writes no kani-list.json fails, though a
# stale one (beta's) sits in the root: it is removed before the listing,
# so alpha is not run with beta's harnesses.
cp "$tmp/lists/beta.json" "$port/kani-list.json"
refuses "a listing that writes no kani-list.json, a stale one aside" 1 KANI_CRATES=alpha STUB_LIST_NONE=alpha sh "$k"
[ ! -e "$port/kani-list.json" ] || { rm -f "$port/kani-list.json"; fail "kani.sh, a listing that writes none: the stale kani-list.json is still there"; }
grep -qxF "kani: cargo kani list wrote no kani-list.json for alpha" "$tmp/out" ||
  { cat "$tmp/out" >&2; fail "kani.sh, a listing that writes none: got = no message naming alpha, want = one"; }
expect "kani.sh runs nothing after a listing that writes none" "$(cat "$tmp/calls")" "$la"
echo "ok kani.sh refuses a listing that writes no kani-list.json"
kani KANI_CRATES=alpha sh "$k" || { cat "$tmp/out" >&2; fail "kani.sh, a listing that passes: kani.sh failed"; }
! grep -q 'Compiling alpha for Kani' "$tmp/out" ||
  { cat "$tmp/out" >&2; fail "kani.sh, a listing that passes: got = its build output, want = none"; }
echo "ok kani.sh prints nothing of a listing that passes"

# No harnesses: a selection with none fails, since cargo kani would pass
# it having checked nothing, unless KANI_NONE=yes declares it; under the
# declaration a harness fails the run, so it cannot hide one.
list gamma 0
lg='kani -p=gamma list --format json'
refuses "a selection with no harnesses" 1 KANI_CRATES=gamma sh "$k"
expect "kani.sh runs nothing for a selection with no harnesses" "$(cat "$tmp/calls")" "$lg"
grep -q 'have no harnesses, so nothing would run; a port with none yet sets KANI_NONE = yes' "$tmp/out" ||
  { cat "$tmp/out" >&2; fail "kani.sh with no harnesses: got = no message naming KANI_NONE, want = one"; }
refuses "KANI_ONLY on the crate with no harnesses" 1 KANI_CRATES="alpha gamma" KANI_ONLY=gamma sh "$k"
# cargo's default selection whose last harness is gone: an ordinary,
# unsharded run, which cargo kani would pass.
list default 0
refuses "cargo's default selection with no harnesses" 1 sh "$k"
expect "kani.sh runs nothing for a default selection with no harnesses" "$(cat "$tmp/calls")" "kani list --format json"
list default 1 kani::d_one
runs "a crate with no harnesses beside one with some" "$la
$lg
kani -p=alpha
kani -p=gamma" KANI_CRATES="alpha gamma" sh "$k"
runs "KANI_NONE=yes with no harnesses" "$lg" KANI_CRATES=gamma KANI_NONE=yes sh "$k"
grep -qx 'kani: no harnesses, as KANI_NONE=yes declares' "$tmp/out" ||
  { cat "$tmp/out" >&2; fail "kani.sh KANI_NONE=yes: got = no declaration line, want = it"; }
refuses "KANI_NONE=yes with harnesses" 1 KANI_CRATES="alpha gamma" KANI_NONE=yes sh "$k"
expect "kani.sh runs no harness under a stale KANI_NONE" "$(cat "$tmp/calls")" "$la
$lg"
grep -q 'KANI_NONE=yes declares no harnesses, but the selected crates have 3; delete KANI_NONE' "$tmp/out" ||
  { cat "$tmp/out" >&2; fail "kani.sh stale KANI_NONE: got = no message, want = one naming the 3 harnesses"; }
refuses "KANI_NONE=yes over cargo's default selection, which has a harness" 1 KANI_NONE=yes sh "$k"
refuses "a KANI_NONE other than yes" 2 KANI_CRATES=gamma KANI_NONE=1 sh "$k"
refuses "KANI_NONE=yes with KANI_HARNESS" 2 KANI_CRATES=gamma KANI_NONE=yes KANI_HARNESS=g sh "$k"
refuses "KANI_NONE=yes with KANI_SHARD" 2 KANI_CRATES=gamma KANI_NONE=yes KANI_SHARD=1 KANI_SHARDS=1 sh "$k"
refuses "a shard of a selection with no harnesses" 1 KANI_CRATES=gamma KANI_SHARD=1 KANI_SHARDS=1 sh "$k"

# A list file in another shape than Kani 0.68.0's would read as no
# harnesses, which KANI_NONE=yes passes, so it fails: written on one
# line, with no totals, or with a total missing.
printf '{"kani-version":"0.68.0","standard-harnesses":{"src/lib.rs":["kani::o_one"]},"totals":{"standard-harnesses":1,"contract-harnesses":0}}\n' \
  > "$tmp/lists/odd.json"
refuses "KANI_NONE=yes over a list file on one line" 1 KANI_CRATES=odd KANI_NONE=yes sh "$k"
grep -q 'has no "totals" block giving "standard-harnesses" and "contract-harnesses"' "$tmp/out" ||
  { cat "$tmp/out" >&2; fail "kani.sh with a one-line list file: got = no message naming the totals, want = one"; }
list odd 1 kani::o_one
grep -v -e totals -e '-harnesses": ' -e 'functions-under-contract' "$tmp/lists/odd.json" > "$tmp/odd" &&
  cp "$tmp/odd" "$tmp/lists/odd.json"
refuses "KANI_NONE=yes over a list file with no totals" 1 KANI_CRATES=odd KANI_NONE=yes sh "$k"
list odd 0
grep -v '"contract-harnesses": ' "$tmp/lists/odd.json" > "$tmp/odd" && cp "$tmp/odd" "$tmp/lists/odd.json"
refuses "KANI_NONE=yes over a list file with no contract-harnesses total" 1 KANI_CRATES=odd KANI_NONE=yes sh "$k"

refuses "on a failing crate" 1 KANI_CRATES="alpha beta" STUB_FAIL=alpha sh "$k"
grep -qx 'kani -p=beta' "$tmp/calls" || fail "kani.sh stopped at the failing crate"
echo "ok kani.sh runs the other crates after a failure"
refuses "KANI_ONLY and KANI_EXCLUDE on one crate" 1 KANI_CRATES="alpha beta" KANI_ONLY=alpha KANI_EXCLUDE=alpha sh "$k"
refuses "a KANI_ONLY not in KANI_CRATES" 2 KANI_CRATES="alpha beta" KANI_ONLY=gamma sh "$k"
refuses "KANI_ONLY with no KANI_CRATES" 2 KANI_ONLY=alpha sh "$k"
refuses "KANI_HARNESS over two crates" 2 KANI_CRATES="alpha beta" KANI_HARNESS=a_one sh "$k"
refuses "KANI_EXACT=yes with no KANI_HARNESS" 2 KANI_CRATES=alpha KANI_EXACT=yes sh "$k"
grep -q 'KANI_EXACT=yes runs KANI_HARNESS by its full name; KANI_HARNESS is empty' "$tmp/out" ||
  { cat "$tmp/out" >&2; fail "kani.sh KANI_EXACT=yes alone: got = no message naming KANI_HARNESS, want = one"; }
refuses "a KANI_EXACT other than yes" 2 KANI_CRATES=alpha KANI_HARNESS=a_one KANI_EXACT=1 sh "$k"
grep -q 'KANI_EXACT is yes (KANI_HARNESS is a full name) or empty, not 1' "$tmp/out" ||
  { cat "$tmp/out" >&2; fail "kani.sh KANI_EXACT=1: got = no message, want = one"; }
# KANI_EXACT=yes runs that harness alone: another --harness, in the
# flags or the arguments, in either form, is refused before cargo runs.
exact_other() { # WHAT
  grep -q "KANI_EXACT=yes runs KANI_HARNESS alone; KANI_FLAGS and ARGS give no other --harness, not --harness" "$tmp/out" ||
    { cat "$tmp/out" >&2; fail "kani.sh KANI_EXACT=yes with $1: got = no message naming the --harness, want = one"; }
  [ ! -s "$tmp/calls" ] || fail "kani.sh KANI_EXACT=yes with $1: got = $(cat "$tmp/calls"), want = no cargo call"
}
refuses "KANI_EXACT=yes with --harness in KANI_FLAGS" 2 KANI_CRATES=beta KANI_HARNESS=m::b_one KANI_EXACT=yes \
  KANI_FLAGS="-Z stubbing --harness m::other" sh "$k"
exact_other "--harness in KANI_FLAGS"
refuses "KANI_EXACT=yes with --harness= in KANI_FLAGS" 2 KANI_CRATES=beta KANI_HARNESS=m::b_one KANI_EXACT=yes \
  KANI_FLAGS="--harness=m::other" sh "$k"
exact_other "--harness= in KANI_FLAGS"
refuses "KANI_EXACT=yes with --harness in ARGS" 2 KANI_CRATES=beta KANI_HARNESS=m::b_one KANI_EXACT=yes \
  sh "$k" --features q8 --harness m::other
exact_other "--harness in ARGS"
refuses "KANI_EXACT=yes with --harness= in ARGS" 2 KANI_CRATES=beta KANI_HARNESS=m::b_one KANI_EXACT=yes \
  sh "$k" --harness=m::other
exact_other "--harness= in ARGS"
# Nor a package selection, in any form, which would run the harness of
# that name in another crate beside it.
exact_pkg() { # WHAT WORD
  grep -q "KANI_EXACT=yes runs KANI_HARNESS of one crate alone; KANI_FLAGS and ARGS select no package, not $2" "$tmp/out" ||
    { cat "$tmp/out" >&2; fail "kani.sh KANI_EXACT=yes with $1: got = no message naming $2, want = one"; }
  [ ! -s "$tmp/calls" ] || fail "kani.sh KANI_EXACT=yes with $1: got = $(cat "$tmp/calls"), want = no cargo call"
}
refuses "KANI_EXACT=yes with -p in ARGS" 2 KANI_CRATES=beta KANI_HARNESS=m::b_one KANI_EXACT=yes \
  sh "$k" -p alpha
exact_pkg "-p in ARGS" -p
refuses "KANI_EXACT=yes with -pNAME in KANI_FLAGS" 2 KANI_CRATES=beta KANI_HARNESS=m::b_one KANI_EXACT=yes \
  KANI_FLAGS="-Z stubbing -palpha" sh "$k"
exact_pkg "-pNAME in KANI_FLAGS" -palpha
refuses "KANI_EXACT=yes with --package= in KANI_FLAGS" 2 KANI_CRATES=beta KANI_HARNESS=m::b_one KANI_EXACT=yes \
  KANI_FLAGS="--package=alpha" sh "$k"
exact_pkg "--package= in KANI_FLAGS" --package=alpha
refuses "KANI_EXACT=yes with --workspace in ARGS" 2 KANI_CRATES=beta KANI_HARNESS=m::b_one KANI_EXACT=yes \
  sh "$k" --features q8 --workspace
exact_pkg "--workspace in ARGS" --workspace
# No flag word is a file pattern (set -f): with a target directory in
# the port, `targe[t]` reaches cargo as written.
mkdir -p "$port/target"
runs "a flag word that is a file pattern, as written" "kani -p=beta --target-dir targe[t] --harness b_one" \
  KANI_CRATES=beta KANI_HARNESS=b_one KANI_FLAGS='--target-dir targe[t]' sh "$k"
refuses "KANI_JOBS with regular output" 2 KANI_JOBS=4 KANI_FORMAT=regular sh "$k"
refuses "KANI_SHARD past KANI_SHARDS" 2 KANI_SHARD=3 KANI_SHARDS=2 sh "$k"
refuses "KANI_SHARDS 0" 2 KANI_SHARD=0 KANI_SHARDS=0 sh "$k"
refuses "a KANI_VERSION it lacks" 1 KANI_VERSION=0.67.0 sh "$k"
refuses "the fail pattern" 1 KANI_CRATES=alpha STUB_SAY='warning: ignoring >=' KANI_FAIL_PATTERN='warning: ignoring' sh "$k"
grep -q 'warning: ignoring' "$tmp/out" || fail "kani.sh did not print the line with the fail pattern"
runs "the fail pattern, absent" "$la
kani -p=alpha" KANI_CRATES=alpha STUB_SAY='VERIFICATION:- SUCCESSFUL' KANI_FAIL_PATTERN='warning: ignoring' sh "$k"
grep -qx 'VERIFICATION:- SUCCESSFUL' "$tmp/out" || fail "kani.sh with a fail pattern did not print the result lines"
# Under the fail pattern each harness's line is printed once, also after
# `Thread N: ` (harnesses side by side) and on a failure, whose tail
# leaves out the lines printed above it: mutants.sh counts them.
runs "the fail pattern, a harness line after Thread N:" "$la
kani -p=alpha" KANI_CRATES=alpha STUB_SAY='Thread 1: Checking harness kani::a_one...' KANI_FAIL_PATTERN='warning: ignoring' sh "$k"
grep -qx 'Thread 1: Checking harness kani::a_one...' "$tmp/out" ||
  { cat "$tmp/out" >&2; fail "kani.sh with a fail pattern did not print the harness line after Thread N:"; }
refuses "on a failing crate under the fail pattern" 1 KANI_CRATES=alpha STUB_FAIL=alpha KANI_FAIL_PATTERN='warning: ignoring' sh "$k"
n=$(grep -c '^Checking harness of alpha$' "$tmp/out" || true)
[ "$n" -eq 1 ] || { cat "$tmp/out" >&2; fail "kani.sh, a failure under the fail pattern: got = the harness line $n times, want = once"; }

kani KANI_CRATES="alpha beta" sh "$k" --list || fail "kani.sh --list failed"
expect "kani.sh --list" "$(grep -v '^kani:' "$tmp/out")" "alpha kani::a_one src/lib.rs
alpha kani::a_three src/lib.rs
alpha kani::a_two src/lib.rs
beta kani::b_one src/lib.rs"
grep -q ' list ' "$tmp/calls" || fail "kani.sh --list did not call cargo kani list"
if grep -v ' list ' "$tmp/calls" | grep -q .; then fail "kani.sh --list ran a harness"; fi
# Each place the installed kani.sh and proved-port.mk (the kani-list
# target's header row and its help) say what --list prints names the
# columns it prints.
grep -v '^kani:' "$tmp/out" | awk '{ print NF }' | LC_ALL=C sort -u > "$tmp/cols"
grep -h -o -E 'one `?CRATE NAME[A-Z ]*' "$home/make/kani.sh" "$home/make/proved-port.mk" |
  awk '{ print NF - 1 }' > "$tmp/doc-cols"
expect "kani.sh, the kani-list target and its help each document --list" "$(wc -l < "$tmp/doc-cols" | tr -d ' ')" 3
expect "the docs of --list name the $(cat "$tmp/cols") columns it prints" "$(LC_ALL=C sort -u "$tmp/doc-cols")" "$(cat "$tmp/cols")"

list beta 2 kani::b_one
refuses "a kani-list.json whose totals do not match" 1 KANI_CRATES=beta KANI_SHARD=1 KANI_SHARDS=1 sh "$k"
list beta 1 kani::b_one

# Shards: a_one marked alone takes shard 1; the rest, longest first, go to
# the least-loaded of shards 2 and 3.
printf '# NAME SECONDS\nkani::a_one 100 alone\nkani::a_two 50\nkani::b_one 40\n' > "$port/weights"
shard() {
  runs "$1" "$2" KANI_CRATES="alpha beta" KANI_WEIGHTS=weights KANI_SHARDS=3 KANI_SHARD="$3" sh "$k"
}
lists="kani -p=alpha list --format json
kani -p=beta list --format json"
shard "shard 1 of 3: the harness marked alone" "$lists
kani -p=alpha --exact --harness kani::a_one" 1
shard "shard 2 of 3" "$lists
kani -p=alpha --exact --harness kani::a_two" 2
shard "shard 3 of 3: one call a crate" "$lists
kani -p=alpha --exact --harness kani::a_three
kani -p=beta --exact --harness kani::b_one" 3
shard "shard 0 runs nothing" "$lists" 0
grep -q 'shard 1: 1 harnesses, ~100 s' "$tmp/out" || fail "shard 0 did not print the split"

# Harnesses marked alone that fill every shard leave the rest to no
# shard, so every shard refuses rather than pass without running them.
printf 'kani::a_one 100 alone\nkani::a_two 50 alone\n' > "$port/weights2"
for s in 0 1 2; do
  refuses "shard $s of 2 with both shards marked alone" 2 \
    KANI_CRATES="alpha beta" KANI_WEIGHTS=weights2 KANI_SHARDS=2 KANI_SHARD="$s" sh "$k"
  grep -q 'fill all 2 shards, leaving 2 harnesses no shard' "$tmp/out" ||
    { cat "$tmp/out" >&2; fail "shard $s of 2: got = no message naming the harnesses left over, want = one"; }
  if grep -q -- '--exact' "$tmp/calls"; then fail "shard $s of 2 ran harnesses before refusing"; fi
done
runs "two shards marked alone of three leave shard 3 for the rest" "$lists
kani -p=alpha --exact --harness kani::a_three
kani -p=beta --exact --harness kani::b_one" \
  KANI_CRATES="alpha beta" KANI_WEIGHTS=weights2 KANI_SHARDS=3 KANI_SHARD=3 sh "$k"

# A harness is its name and its file. cargo's default selection over a
# workspace whose crates a, b and c each have a tests::check (c's a
# contract harness) has four harnesses: the kani-list.json Kani 0.68.0
# wrote for it, whose "contracts" array names c's a second time.
{
  echo '{'
  echo '  "kani-version": "0.68.0",'
  echo '  "file-version": "0.1",'
  echo '  "standard-harnesses": {'
  echo '    "a/src/lib.rs": ['
  echo '      "tests::check"'
  echo '    ],'
  echo '    "b/src/lib.rs": ['
  echo '      "tests::check",'
  echo '      "tests::other"'
  echo '    ]'
  echo '  },'
  echo '  "contract-harnesses": {'
  echo '    "c/src/lib.rs": ['
  echo '      "tests::check"'
  echo '    ]'
  echo '  },'
  echo '  "contracts": ['
  echo '    {'
  echo '      "function": "half",'
  echo '      "file": "c/src/lib.rs",'
  echo '      "harnesses": ['
  echo '        "tests::check"'
  echo '      ]'
  echo '    }'
  echo '  ],'
  echo '  "totals": {'
  echo '    "standard-harnesses": 3,'
  echo '    "contract-harnesses": 1,'
  echo '    "functions-under-contract": 1'
  echo '  }'
  echo '}'
} > "$tmp/lists/default.json"
runs "cargo's default selection with tests::check in three files" "kani list --format json
kani" sh "$k"
kani sh "$k" --list || { cat "$tmp/out" >&2; fail "kani.sh --list over tests::check in three files failed"; }
expect "kani.sh --list keeps each file's tests::check" "$(grep -v '^kani:' "$tmp/out")" "- tests::check a/src/lib.rs
- tests::check b/src/lib.rs
- tests::check c/src/lib.rs
- tests::other b/src/lib.rs"
refuses "KANI_NONE=yes over tests::check in three files" 1 KANI_NONE=yes sh "$k"
grep -q 'the selected crates have 4; delete KANI_NONE' "$tmp/out" ||
  { cat "$tmp/out" >&2; fail "kani.sh KANI_NONE=yes over tests::check in three files: got = no message naming 4 harnesses, want = one"; }
# Sharded, --exact --harness tests::check runs all three, so they share
# a shard: 150 s on shard 1, tests::other on shard 2. Split by file, two
# would go to shard 1 and one to shard 2, which runs all three again.
printf 'tests::check 50\ntests::other 40\n' > "$port/weights3"
runs "shard 1 of 2 runs tests::check of every file" "kani list --format json
kani --exact --harness tests::check" KANI_WEIGHTS=weights3 KANI_SHARDS=2 KANI_SHARD=1 sh "$k"
grep -qx 'kani: shard 1 of 2: 3 of 4 harnesses' "$tmp/out" ||
  { cat "$tmp/out" >&2; fail "shard 1 of 2 over tests::check in three files: got = no count of 3 of 4, want = it"; }
grep -q 'shard 1: 3 harnesses, ~150 s' "$tmp/out" ||
  { cat "$tmp/out" >&2; fail "shard 1 of 2 over tests::check in three files: got = no split line of 3 harnesses, ~150 s, want = it"; }
runs "shard 2 of 2 runs tests::other alone" "kani list --format json
kani --exact --harness tests::other" KANI_WEIGHTS=weights3 KANI_SHARDS=2 KANI_SHARD=2 sh "$k"
kani KANI_SHARDS=2 KANI_SHARD=1 sh "$k" --list || fail "kani.sh --list of shard 1 of 2 failed"
expect "kani.sh --list of a shard keeps each file's tests::check" "$(grep -v '^kani:' "$tmp/out")" "- tests::check a/src/lib.rs
- tests::check b/src/lib.rs
- tests::check c/src/lib.rs"
# A harness map line in another shape fails rather than be skipped: a
# file key with a space.
{
  echo '{'
  echo '  "standard-harnesses": {'
  echo '    "a b/src/lib.rs": ['
  echo '      "tests::check"'
  echo '    ]'
  echo '  },'
  echo '  "contract-harnesses": {},'
  echo '  "totals": {'
  echo '    "standard-harnesses": 1,'
  echo '    "contract-harnesses": 0'
  echo '  }'
  echo '}'
} > "$tmp/lists/default.json"
refuses "a harness map line in another shape" 1 sh "$k"
grep -q 'not a line of a harness map as Kani 0.68.0 writes it' "$tmp/out" ||
  { cat "$tmp/out" >&2; fail "kani.sh with a file key holding a space: got = no message naming the line, want = one"; }
list default 1 kani::d_one

# ARGS reach the harness listing too: a harness gated on quantum8 is
# listed, so its shard runs it.
list alpha-quantum8 4 kani::a_one kani::a_two kani::a_three kani::a_q8
runs "ARGS reach cargo kani list (challoc's quantum8)" \
  "kani -p=alpha --no-default-features --features quantum8 list --format json
kani -p=alpha --exact --harness kani::a_one --harness kani::a_q8 --harness kani::a_three --harness kani::a_two --no-default-features --features quantum8" \
  KANI_CRATES=alpha KANI_SHARDS=1 KANI_SHARD=1 sh "$k" --no-default-features --features quantum8
kani KANI_CRATES=alpha sh "$k" --list --no-default-features --features quantum8 || fail "kani.sh --list ARGS failed"
expect "kani.sh --list ARGS lists the feature-gated harness" "$(grep -v '^kani:' "$tmp/out")" "alpha kani::a_one src/lib.rs
alpha kani::a_q8 src/lib.rs
alpha kani::a_three src/lib.rs
alpha kani::a_two src/lib.rs"
runs "list flags (challoc)" "kani -Z stubbing list -Z mem-predicates --format json
kani -Z stubbing --exact --harness kani::d_one" \
  KANI_FLAGS="-Z stubbing" KANI_LIST_FLAGS="-Z mem-predicates" KANI_SHARDS=1 KANI_SHARD=1 sh "$k"

# Through make: the snippet exports the KANI_ variables to kani.sh.
: > "$log"
(cd "$port" && PATH="$bin:$PATH" make -s kani KANI_CRATES=alpha KANI_JOBS=2 > "$tmp/out" 2>&1) ||
  { cat "$tmp/out" >&2; fail "make kani failed"; }
expect "make kani passes the KANI_ variables" "$(grep -v '^fetch' "$log")" "$la
kani -p=alpha -j 2 --output-format terse"

# A port with no harnesses yet declares it in its Makefile: make kani
# passes while it has none and fails once it has one.
cp "$port/Makefile" "$tmp/Makefile"
printf '%s\n' 'KANI_NONE = yes' "$pin" > "$port/Makefile"
(cd "$port" && PATH="$bin:$PATH" make -s kani KANI_CRATES=gamma > "$tmp/out" 2>&1) ||
  { cat "$tmp/out" >&2; fail "make kani with the Makefile's KANI_NONE = yes and no harnesses: got = failure, want = success"; }
grep -qx 'kani: no harnesses, as KANI_NONE=yes declares' "$tmp/out" ||
  { cat "$tmp/out" >&2; fail "make kani with KANI_NONE = yes: got = no declaration line, want = it"; }
echo "ok make kani passes a port whose Makefile declares KANI_NONE = yes and has no harnesses"
if (cd "$port" && PATH="$bin:$PATH" make -s kani KANI_CRATES=alpha > "$tmp/out" 2>&1); then
  cat "$tmp/out" >&2
  fail "make kani with the Makefile's KANI_NONE = yes and harnesses: got = success, want = failure"
fi
echo "ok make kani fails a port whose Makefile declares KANI_NONE = yes and has harnesses"
cp "$tmp/Makefile" "$port/Makefile"
if (cd "$port" && PATH="$bin:$PATH" make -s kani KANI_CRATES=gamma > "$tmp/out" 2>&1); then
  cat "$tmp/out" >&2
  fail "make kani with no harnesses and no KANI_NONE: got = success, want = failure"
fi
echo "ok make kani fails a port with no harnesses that does not declare KANI_NONE"
(cd "$port" && PATH="$bin:$PATH" make -s kani-list KANI_CRATES=alpha KANI_ARGS='--no-default-features --features quantum8' > "$tmp/out" 2>&1) ||
  { cat "$tmp/out" >&2; fail "make kani-list KANI_ARGS failed"; }
grep -qx 'alpha kani::a_q8 src/lib.rs' "$tmp/out" ||
  { cat "$tmp/out" >&2; fail "make kani-list KANI_ARGS: got = no kani::a_q8, want = the harness quantum8 gates"; }
echo "ok make kani-list passes KANI_ARGS to the listing"

# A workspace below the root (#71, the uutils port): KANI_MANIFEST goes to
# cargo fetch and, after -p, to each cargo kani call; make kani takes it
# from VERUS_CARGO_FLAGS. One that names no file, or has a space, exits 2.
mkdir -p "$port/ws"
: > "$port/ws/Cargo.toml"
kani KANI_CRATES=alpha KANI_MANIFEST=ws/Cargo.toml sh "$k" ||
  { cat "$tmp/out" >&2; fail "KANI_MANIFEST: kani.sh failed"; }
expect "kani.sh KANI_MANIFEST reaches cargo fetch" "$(grep '^fetch' "$log")" \
  "fetch --locked --manifest-path=ws/Cargo.toml"
expect "kani.sh KANI_MANIFEST reaches each cargo kani call" "$(cat "$tmp/calls")" \
  "kani -p=alpha --manifest-path=ws/Cargo.toml list --format json
kani -p=alpha --manifest-path=ws/Cargo.toml"
kani KANI_MANIFEST=ws/Cargo.toml sh "$k" ||
  { cat "$tmp/out" >&2; fail "KANI_MANIFEST with cargo's default selection: kani.sh failed"; }
expect "kani.sh KANI_MANIFEST with cargo's default selection" "$(cat "$tmp/calls")" \
  "kani --manifest-path=ws/Cargo.toml list --format json
kani --manifest-path=ws/Cargo.toml"
refuses "KANI_MANIFEST naming no file" 2 KANI_MANIFEST=ws/none.toml sh "$k"
: > "$port/ws/a b.toml"
refuses "KANI_MANIFEST with a space" 2 KANI_MANIFEST="ws/a b.toml" sh "$k"
(cd "$port" && PATH="$bin:$PATH" make -s kani KANI_CRATES=alpha VERUS_CARGO_FLAGS='--manifest-path ws/Cargo.toml' > "$tmp/out" 2>&1) ||
  { cat "$tmp/out" >&2; fail "make kani with VERUS_CARGO_FLAGS' --manifest-path failed"; }
expect "make kani passes VERUS_CARGO_FLAGS' --manifest-path to kani.sh" "$(grep -v '^fetch' "$log")" \
  "kani -p=alpha --manifest-path=ws/Cargo.toml list --format json
kani -p=alpha --manifest-path=ws/Cargo.toml"
rm -r "$port/ws"

# --- headers.sh ----------------------------------------------------------
templates=$home/templates
# tpl FILE: the installed template of the port's FILE.
tpl() {
  echo "$templates/$1"
}
# fill FILE: the port's copy of template FILE, as an installed port has
# it: the template's text.
fill() {
  mkdir -p "$port/$(dirname "$1")"
  cp "$(tpl "$1")" "$port/$1"
}
# headers: headers.sh in the port with its defaults (no flag, no
# PROVED_PORT_HOME: the directory above its own), output in $tmp/out.
headers() {
  rc=0
  (cd "$port" && env -u PROVED_PORT_HOME sh "$home/make/headers.sh") > "$tmp/out" 2>&1 || rc=$?
  return $rc
}
# headers_flag: headers.sh in the port with --installed naming the
# install's paths, output in $tmp/out.flag.
headers_flag() {
  rc=0
  (cd "$port" && env -u PROVED_PORT_HOME sh "$home/make/headers.sh" --installed "$home/templates" "$home/KIT" "$home/make/VERUS-FILES") \
    > "$tmp/out.flag" 2>&1 || rc=$?
  return $rc
}
# same WHAT: headers.sh with no flag and with --installed exit alike and
# print the same.
same() {
  rc_default=0
  headers || rc_default=$?
  cp "$tmp/out" "$tmp/out.default"
  rc_flag=0
  headers_flag || rc_flag=$?
  [ "$rc_default" -eq "$rc_flag" ] || fail "headers.sh $1: got = exit $rc_flag with --installed, want = exit $rc_default as with no flag"
  expect "headers.sh $1: --installed prints what no flag does" "$(cat "$tmp/out.flag")" "$(cat "$tmp/out.default")"
}
grep -v -e '^#' -e '^$' kit/make/VERUS-FILES | LC_ALL=C sort > "$tmp/verus-files"
expect "kit/make/VERUS-FILES names the Verus files" "$(cat "$tmp/verus-files")" ".chainguard/ci/miri.yaml
.chainguard/ci/verus.yaml
.chainguard/review-prompt.md
.chainguard/reviewers.yaml
verus/FLOOR
verus/MINTS
verus/REACH
verus/RLIMIT
verus/count.toml"
# A list of Verus files that names none (only comments) fails closed:
# with nothing to hold, every port's headers would pass.
printf '# only a comment\n\n' > "$tmp/no-files"
rc=0
(cd "$port" && env -u PROVED_PORT_HOME sh "$home/make/headers.sh" --installed "$home/templates" "$home/KIT" "$tmp/no-files") \
  > "$tmp/out.nofiles" 2>&1 || rc=$?
[ "$rc" -eq 1 ] || { cat "$tmp/out.nofiles" >&2; fail "headers.sh, a Verus-file list that names none: got = exit $rc, want = exit 1"; }
grep -qF "$tmp/no-files names no files" "$tmp/out.nofiles" \
  || { cat "$tmp/out.nofiles" >&2; fail "headers.sh, a Verus-file list that names none: the message does not say so"; }
echo "ok headers.sh fails a Verus-file list that names no files"
while IFS= read -r f; do fill "$f"; done < "$tmp/verus-files"
if grep -rq '^# kit:' "$port/verus" "$port/.chainguard"; then
  fail "the filled port still has a # kit: line"
fi
# The release is the package pin, so no template, held or a starting
# point, carries a kit line in any comment syntax.
if grep -rn 'kit: proved-port v' "$templates" >&2; then
  fail "templates with a kit line: got = the lines above, want = none"
fi
echo "ok no template carries a kit line"
# The port's other check files are its own shape, which headers.sh does
# not hold, though the install has a template of each name: each here has
# no kit header at all.
for f in .chainguard/ci/conformance.yaml .chainguard/ci/consumers.yaml .chainguard/ci/fuzz.yaml \
  .chainguard/ci/test.yaml .chainguard/ci/lint.yaml .chainguard/ci/env/default.yaml \
  .chainguard/ci/env/dev.yaml .chainguard/develop.yaml .chainguard/deps.yaml; do
  [ -f "$templates/$f" ] || fail "the install has no $f to stand in for"
  mkdir -p "$port/$(dirname "$f")"
  printf '# The port'"'"'s own %s, not the kit'"'"'s.\nversion: 1\n' "$f" > "$port/$f"
done
headers || { cat "$tmp/out" >&2; fail "headers.sh failed on the templates as they are"; }
expect "headers.sh checks each Verus file and nothing else" "$(LC_ALL=C sort "$tmp/out")" "$(sed 's/^/ok /' "$tmp/verus-files")"
echo "ok headers.sh passes the templates as they are, with no kit line, beside non-Verus check files of the port's own shape"
same "on a port that passes"

# The review prompt: the kit rule, rewrapped among the port's own text,
# passes; reworded or gone, it fails.
awk '
  /^- The kit,/ { print "- A check of the port'"'"'s own."; print "- The kit"; sub(/^- The kit/, ""); print; next }
  { print }
  /^## / { print "A paragraph of the port'"'"'s own." }' "$(tpl .chainguard/review-prompt.md)" > "$port/.chainguard/review-prompt.md"
grep -qx -- '- The kit' "$port/.chainguard/review-prompt.md" || fail "the kit rule was not rewrapped"
headers || { cat "$tmp/out" >&2; fail "headers.sh failed on a rewrapped kit rule"; }
grep -qx 'ok .chainguard/review-prompt.md' "$tmp/out" || fail "headers.sh did not check .chainguard/review-prompt.md"
echo "ok headers.sh passes the kit rule rewrapped among the port's own text"
cp "$(tpl .chainguard/review-prompt.md)" "$port/.chainguard/review-prompt.md"

# A port fills its placeholders, rewrapping the paragraph, deletes the
# ones that are whole list items, and adds comments of its own after its
# header, past a blank line. A `# kit:` line a port still has ends its
# header and is not read, whatever it names.
awk '
  /[{]RAISE_RULE/ { print "# own PR: the figures rise in their own pull requests, to the figures"; print "# the check names."; skip = 1 }
  skip { if (/}/) skip = 0; next }
  /[{]SHIPPED_CRATES/ { sub(/[{]SHIPPED_CRATES.*/, "every crate of the port") ; print; skip2 = 1; next }
  skip2 { if (/}/) { sub(/.*}/, "#"); skip2 = 0 } else next }
  !own && !/^#/ { print ""; print "# A comment of the port'"'"'s own."; own = 1 }
  { print }' "$port/verus/FLOOR" > "$tmp/FLOOR"
cp "$tmp/FLOOR" "$port/verus/FLOOR"
grep -qx "# A comment of the port's own." "$port/verus/FLOOR" || fail "the fixture added no comment of the port's own to verus/FLOOR"
awk '/^# - [{]PORT_SPECIFIC_ROOTS/ { skip = 1 } skip { if (/}/) skip = 0; next } { print }' \
  "$port/verus/REACH" > "$tmp/REACH"
cp "$tmp/REACH" "$port/verus/REACH"
for f in verus/FLOOR verus/REACH; do
  [ "$(wc -l < "$port/$f")" -lt "$(wc -l < "$(tpl "$f")")" ] ||
    fail "the fixture deleted no placeholder lines from $f"
done
awk '!done && !/^#/ { print "# kit: proved-port v0.0.0 (1234567890abcdef)"; done = 1 } { print }' \
  "$port/verus/RLIMIT" > "$tmp/RLIMIT"
cp "$tmp/RLIMIT" "$port/verus/RLIMIT"
grep -qx '# kit: proved-port v0.0.0 (1234567890abcdef)' "$port/verus/RLIMIT" || fail "the stale kit line was not planted"
rm "$port/verus/MINTS"
headers || { cat "$tmp/out" >&2; fail "headers.sh failed on filled placeholders"; }
grep -qx 'skip verus/MINTS: the port has none' "$tmp/out" || fail "headers.sh did not name the file it skipped"
echo "ok headers.sh passes filled, rewrapped and deleted placeholders, the port's own comments, a stale kit line it does not read, a missing file"

# bad FILE WHAT AWK: FILE edited by the awk program AWK fails.
bad() {
  cp "$port/$1" "$tmp/keep"
  awk "$3" "$tmp/keep" > "$port/$1"
  if headers; then
    cat "$tmp/out" >&2
    fail "headers.sh passed $2"
  fi
  grep -q "headers: $1:" "$tmp/out" || { cat "$tmp/out" >&2; fail "headers.sh did not name $1 ($2)"; }
  cp "$tmp/keep" "$port/$1"
  echo "ok headers.sh fails $2"
}
bad verus/FLOOR "a header line reworded" 'NR == 2 { print "# something the kit never said"; next } { print }'
bad .chainguard/ci/verus.yaml "a header line deleted" 'NR == 3 { next } { print }'
bad verus/count.toml "a count.toml header line reworded" 'NR == 2 { print "# something the kit never said"; next } { print }'
bad .chainguard/ci/miri.yaml "a miri.yaml header line deleted" 'NR == 2 { next } { print }'
bad .chainguard/reviewers.yaml "a reviewers.yaml header line reworded" 'NR == 2 { print "# something the kit never said"; next } { print }'
bad .chainguard/review-prompt.md "the kit rule reworded" '/^- The kit,/ { on = 1 } on && /KIT/ { sub(/KIT/, "KITS"); on = 0 } { print }'
bad .chainguard/review-prompt.md "the kit rule gone" '/^- The kit,/ { skip = 1; next } skip && (/^- / || /^$/) { skip = 0 } skip { next } { print }'
bad .chainguard/ci/miri.yaml "a comment of the port's own run on into its header, with no blank line" '!done && !/^#/ { print "# A comment of the port'"'"'s own."; done = 1 } { print }'

# badtemplate FILE WHAT AWK MESSAGE: the installed template of FILE
# edited by AWK so that it would hold nothing fails every port, with
# MESSAGE, rather than pass the port's copy unchecked.
badtemplate() {
  cp "$(tpl "$1")" "$tmp/keep"
  awk "$3" "$tmp/keep" > "$(tpl "$1")"
  rc=0
  headers || rc=$?
  [ "$rc" -eq 1 ] || { cat "$tmp/out" >&2; fail "headers.sh: $2: got = exit $rc, want = exit 1"; }
  grep -qF "$4" "$tmp/out" || { cat "$tmp/out" >&2; fail "headers.sh: $2: got = no message naming it, want = $4"; }
  cp "$tmp/keep" "$(tpl "$1")"
  echo "ok headers.sh fails $2"
}
badtemplate .chainguard/review-prompt.md "a template whose kit item is reworded" \
  '{ sub(/^- The kit,/, "- Our kit,") } { print }' \
  "$templates/.chainguard/review-prompt.md has no \`- The kit\` item"
badtemplate .chainguard/review-prompt.md "a template whose kit item is gone" \
  '/^- The kit,/ { skip = 1; next } skip && (/^- / || /^$/) { skip = 0 } skip { next } { print }' \
  "$templates/.chainguard/review-prompt.md has no \`- The kit\` item"
# Only an item whose first words are `- The kit` is the rule: one that
# starts `- The kits` or `- The kit's` is not, so a template with only
# such an item has none, and one that has such an item before the rule
# holds the rule, not it.
for word in kits "kit's"; do
  badtemplate .chainguard/review-prompt.md "a template whose kit item starts \`- The $word\`" \
    "{ sub(/^- The kit,/, \"- The $word,\") } { print }" \
    "$templates/.chainguard/review-prompt.md has no \`- The kit\` item"
  cp "$(tpl .chainguard/review-prompt.md)" "$tmp/keep"
  awk -v item="- The $word tests are the package's." '/^- The kit,/ { print item } { print }' "$tmp/keep" \
    > "$(tpl .chainguard/review-prompt.md)"
  grep -qxF -- "- The $word tests are the package's." "$(tpl .chainguard/review-prompt.md)" \
    || fail "the \`- The $word\` item was not planted"
  headers || { cat "$tmp/out" >&2; fail "headers.sh, a \`- The $word\` item before the kit rule in the template: got = failure, want = success (it holds the rule)"; }
  cp "$tmp/keep" "$(tpl .chainguard/review-prompt.md)"
  echo "ok headers.sh takes a template's \`- The $word\` item for no kit rule"
done
# A template with no leading comment at all holds nothing.
badtemplate verus/count.toml "a template with no leading comment" \
  '!body && /^#/ { next } { body = 1; print }' \
  "$templates/verus/count.toml has no leading comment, so it holds nothing"
headers || fail "headers.sh failed after the edits were undone"

# A port that still has the verus/make/templates (NAME.tmpl) and
# verus/count/KIT of a vendored release: neither is read. A drifted .tmpl
# changes nothing, and a drifted header fails against the installed
# template, though the .tmpl beside it has the same drift.
mkdir -p "$port/verus/make/templates/verus" "$port/verus/count"
printf 'commit 0000000000000000000000000000000000000000\ntag v0.2.4\n' > "$port/verus/count/KIT"
while IFS= read -r f; do
  mkdir -p "$port/verus/make/templates/$(dirname "$f")"
  printf '# something the kit never said\n' > "$port/verus/make/templates/$f.tmpl"
done < "$tmp/verus-files"
cp "$tmp/out" "$tmp/out.clean"
headers || { cat "$tmp/out" >&2; fail "headers.sh, drifted .tmpl files in the port: got = failure, want = success (not read)"; }
expect "headers.sh, drifted .tmpl files in the port, says what it says without them" "$(cat "$tmp/out")" "$(cat "$tmp/out.clean")"
cp "$port/verus/FLOOR" "$tmp/floor.saved"
awk 'NR == 2 { print "# something the kit never said"; next } { print }' "$tmp/floor.saved" > "$port/verus/FLOOR"
cp "$port/verus/FLOOR" "$port/verus/make/templates/verus/FLOOR.tmpl"
if headers; then
  cat "$tmp/out" >&2
  fail "headers.sh, a drifted verus/FLOOR with a .tmpl of the same drift: got = success, want = failure"
fi
grep -q "headers: verus/FLOOR: the header drifted from the kit's ($templates/verus/FLOOR)" "$tmp/out" \
  || { cat "$tmp/out" >&2; fail "headers.sh, a drifted verus/FLOOR: the message does not name the installed template"; }
echo "ok headers.sh reads no verus/make/templates or verus/count/KIT a port still has"
same "on a drifted port"
cp "$tmp/floor.saved" "$port/verus/FLOOR"
while IFS= read -r f; do rm "$port/verus/make/templates/$f.tmpl"; done < "$tmp/verus-files"
rm "$port/verus/count/KIT"
rmdir "$port/verus/make/templates/.chainguard/ci" "$port/verus/make/templates/.chainguard" \
  "$port/verus/make/templates/verus" "$port/verus/make/templates" "$port/verus/make" "$port/verus/count"
rc=0
(cd "$port" && sh "$home/make/headers.sh" --installed "$home/templates" > "$tmp/out" 2>&1) || rc=$?
[ "$rc" -eq 2 ] || { cat "$tmp/out" >&2; fail "headers.sh --installed with too few arguments: got = exit $rc, want = exit 2"; }
echo "ok headers.sh --installed with too few arguments exits 2"

# A ratchet named verus/SHARES (VERUS_FLOOR): make verus-headers holds
# its header to the verus/FLOOR template's, and fails when it drifts.
mv "$port/verus/FLOOR" "$port/verus/SHARES"
# floor_headers: make verus-headers with VERUS_FLOOR=verus/SHARES.
floor_headers() {
  rc=0
  make -s -C "$port" verus-headers VERUS_FLOOR=verus/SHARES > "$tmp/out" 2>&1 || rc=$?
  return $rc
}
floor_headers || { cat "$tmp/out" >&2; fail "make verus-headers VERUS_FLOOR=verus/SHARES failed"; }
grep -qx 'ok verus/SHARES' "$tmp/out" ||
  { cat "$tmp/out" >&2; fail "make verus-headers VERUS_FLOOR=verus/SHARES: got = no ok verus/SHARES, want = it"; }
echo "ok make verus-headers checks VERUS_FLOOR (verus/SHARES)"
cp "$port/verus/SHARES" "$tmp/keep"
awk 'NR == 2 { print "# something the kit never said"; next } { print }' "$tmp/keep" > "$port/verus/SHARES"
if floor_headers; then
  cat "$tmp/out" >&2
  fail "make verus-headers VERUS_FLOOR=verus/SHARES: got = success on a drifted verus/SHARES, want = failure"
fi
grep -q 'headers: verus/SHARES: the header drifted' "$tmp/out" ||
  { cat "$tmp/out" >&2; fail "make verus-headers did not name verus/SHARES"; }
echo "ok make verus-headers fails a drifted VERUS_FLOOR (verus/SHARES)"
cp "$tmp/keep" "$port/verus/SHARES"

# --- the verus checks' base ------------------------------------------------
# Both verus checks run the same steps (verus-main's `steps: *verus-steps`),
# and the proofs step passes CHAINGUARD_BASE_REVISION as VERUS_BASE, so on
# main the base is the start of the settled push, not HEAD^; with the
# variable unset, the step fails before make runs.
yaml=kit/templates/.chainguard/ci/verus.yaml
# check_block NAME: the lines of check NAME in verus.yaml.
check_block() {
  awk -v name="  $1:" '$0 == name { on = 1; next } on && /^  [a-z#]/ { exit } on { print }' "$yaml"
}
check_block verus | grep -q '^    steps: &verus-steps$' || fail "verus.yaml: verus does not define &verus-steps"
# The steps hold the Verus files' headers first, so verus-main does too.
check_block verus | awk '/^      - name:/ { n++ } /^        cmd: \[make, verus-headers\]$/ { print n; exit }' > "$tmp/headers-step"
[ "$(cat "$tmp/headers-step")" = 1 ] \
  || { check_block verus >&2; fail "verus.yaml: the verus steps do not run make verus-headers first"; }
[ "$(check_block verus-main | grep -c '^    steps:')" -eq 1 ] || fail "verus.yaml: verus-main has no steps line"
check_block verus-main | grep -q '^    steps: \*verus-steps$' \
  || { check_block verus-main >&2; fail "verus.yaml: verus-main does not run verus's steps (steps: *verus-steps)"; }
# The proofs step's shell command, the list item after its `- -c`.
proofs_cmd=$(check_block verus | awk '/^          - -c$/ { on = 1; next } on && /^          - / { sub(/^          - /, ""); print; exit }')
# shellcheck disable=SC2016  # the literal text of the step's command
base_arg='VERUS_BASE="${CHAINGUARD_BASE_REVISION:?'
case $proofs_cmd in
  *"$base_arg"*) ;;
  *) fail "verus.yaml: the proofs step does not pass CHAINGUARD_BASE_REVISION as VERUS_BASE: $proofs_cmd" ;;
esac
mkdir "$tmp/stubmake"
printf '#!/bin/sh\necho "make $*" >> "%s"\n' "$tmp/stubmake.log" > "$tmp/stubmake/make"
chmod +x "$tmp/stubmake/make"
: > "$tmp/stubmake.log"
PATH=$tmp/stubmake:$PATH CG_CPUS=8 CHAINGUARD_BASE_REVISION=0123abc sh -c "$proofs_cmd" \
  || fail "the verus proofs step, with a base: got = failure, want = success"
grep -qx 'make verus VERUS_THREADS=8 VERUS_BASE=0123abc' "$tmp/stubmake.log" \
  || { cat "$tmp/stubmake.log" >&2; fail "the verus proofs step: got = another make line, want = VERUS_BASE=0123abc"; }
: > "$tmp/stubmake.log"
if (unset CHAINGUARD_BASE_REVISION; PATH=$tmp/stubmake:$PATH sh -c "$proofs_cmd") 2> "$tmp/nobase.err"; then
  fail "the verus proofs step, no base: got = success, want = failure"
fi
[ ! -s "$tmp/stubmake.log" ] || { cat "$tmp/stubmake.log" >&2; fail "the verus proofs step, no base: got = make ran, want = it fails first"; }
grep -q 'no base revision to compare verus/FLOOR with' "$tmp/nobase.err" \
  || { cat "$tmp/nobase.err" >&2; fail "the verus proofs step, no base: the message does not say so"; }
echo "ok verus and verus-main run make verus-headers first, then pass CHAINGUARD_BASE_REVISION as VERUS_BASE, and fail without it"

echo "PASS"
