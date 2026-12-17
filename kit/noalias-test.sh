#!/bin/sh
# kit/noalias-test.sh: tests of kit/make/noalias.sh with cargo (the
# noalias-test check). A fixture library with no dependencies has a type
# `heap::Heap` with two `&mut self` methods (push writes, peek only
# reads), a `&self` one and one that takes `self` by value and writes
# it, each kept out of line, and a release profile with fat LTO, as
# challoc's has. Then:
#   - with the type `Unpin`, the run fails and names both `&mut self`
#     methods (rustc marks them noalias; after LLVM passes peek would be
#     `noalias readonly` too, so this holds the IR to before them), and
#     lists the `&self` one and the by-value one (`dead_on_return
#     noalias`), which do not fail it;
#   - the same with the release profile at opt-level 0, where rustc
#     would mark nothing noalias but for noalias.sh's -C opt-level=3;
#     with -C opt-level=0 in RUSTFLAGS, which wins, the run fails as
#     unoptimized;
#   - with a stub cargo, two targets in one build are each scanned on
#     their own and must each pass: one whole-crate .ll and one per-unit
#     (one target fails), and one optimized and one not (the unoptimized
#     one fails);
#   - a build with a target triple (--target, IR under TRIPLE/), and its
#     rerun;
#   - with a `PhantomPinned` field (`!Unpin`), the run passes;
#   - two builds, one with a feature that pins the type, each in its own
#     target directory: one verdict per build, and the run fails;
#   - a release profile with several codegen units (one .ll file per
#     unit) gives the same verdicts, and an earlier run's single .ll in
#     the same target directory is not scanned;
#   - an earlier build's clean whole-crate .ll left in the library's out
#     directory with its fingerprint gone is cleared before the build,
#     not scanned: with several codegen units and the type Unpin, the
#     run fails, also when that .ll is dated inside the build's window;
#     so is an earlier build's extra codegen unit dated inside the
#     window, which would otherwise be the only &mut self witness; a
#     whole-crate .ll put in the library's out directory after the
#     cleanup and dated a day after or before the build is not scanned
#     (the timestamp filters), and one written there beside this
#     build's .rcgu.ll files during the build is refused;
#   - with incremental compilation on in the release profile and several
#     codegen units, a rerun gives the same verdict; `-C incremental=DIR`
#     in the caller's flags (RUSTFLAGS, as -C, --C or --codegen, or grouped
#     after other short options, -OCincremental= or -gOC incremental=,
#     CARGO_ENCODED_RUSTFLAGS, build.rustflags, an @FILE) is refused, as
#     is an @FILE the wrapper cannot read; the caller's
#     RUSTC_WORKSPACE_WRAPPER still runs, a relative one (a / or only a
#     backslash) from the directory cargo starts in (also one whose name
#     ends in a newline), a bare name from PATH; with
#     RUSTC_WORKSPACE_WRAPPER unset, a cargo configuration that could set
#     build.rustc-workspace-wrapper (a .cargo/config.toml or
#     .cargo/config here or in a parent of its physical path, or
#     CARGO_HOME's, with `..` dropped by name or, through a symlink,
#     taken as given, and a relative one from the directory cargo starts
#     in, or HOME/.cargo's, whatever it holds: the key bare, quoted,
#     with an escape, after a `#` in a string, an include key;
#     CARGO_BUILD_RUSTC_WORKSPACE_WRAPPER; any --config) is
#     refused, as is a run with neither CARGO_HOME nor HOME set (cargo
#     then reads the password database's home directory), unless a
#     configuration file found above settles it, and one whose
#     CARGO_HOME or HOME, made absolute, holds a newline, or whose
#     directory's physical path does (in a name, or at the end of its
#     own). CARGO_HOME is an empty directory of the test's, so the host's
#     own cargo configuration does not reach the cases;
#   - with a TMPDIR where `mktemp -d` fails, a copy of this test stops
#     at mktemp and leaves the directory it runs in as it was;
#   - a rerun in the same target directory builds the library again and
#     gives the same verdict;
#   - an exported CDPATH whose entry holds a directory named target does
#     not move the default target directory or break the wrapper's path;
#   - a NOALIAS_TARGET_DIR with a `..` after a symlink is the directory
#     mkdir and cargo take, not the one with the `..` dropped by name;
#   - NOALIAS_CARGO_FLAGS reach cargo: from the fixture's parent, with
#     --manifest-path, the same verdict;
#   - a library that builds an rlib only (IR named CRATE-HASH.ll);
#   - a build script that writes CRATE.ll in its OUT_DIR (with cargo
#     1.100's build directory layout, a sibling of the library's out
#     directory): the file is neither scanned nor deleted;
#   - a NOALIAS_TYPE the crate does not have, or one with only `&self`
#     methods, fails, and a NOALIAS_CRATE that is not the library's fails,
#     naming no IR;
#   - a type at the crate root, with its impl there and in a module, and
#     a type of the same name in a module, which is not it.
# Run it from the repository root. It needs cargo and no network.
set -eu
# An exported CDPATH would send the cd calls below through its entries
# (and have the shell print the directory into a $(cd ...)); the CDPATH
# case passes one to noalias.sh alone.
unset CDPATH

# The physical path: noalias.sh walks up from it and names it in its
# refusals, so a TMPDIR through a symlink must not change the paths the
# cases expect.
# mktemp runs on a line of its own, so its failure stops the test (set
# -e) before the trap is set, and the physical path is taken only of a
# directory it made: an empty name must never reach a cd, which several
# shells take as staying in the current directory, or the trap's rm.
tmp=$(mktemp -d)
[ -n "$tmp" ] && [ -d "$tmp" ] || { echo "FAIL: mktemp -d made no directory" >&2; exit 1; }
trap 'rm -rf "$tmp"' EXIT
_p=$(cd "$tmp" && pwd -P)
[ -n "$_p" ] && [ -d "$_p" ] || { echo "FAIL: no physical path for $tmp" >&2; exit 1; }
tmp=$_p
script=$(pwd)/kit/make/noalias.sh
[ -f "$script" ] || { echo "FAIL: run it from the repository root (no kit/make/noalias.sh)" >&2; exit 1; }
unset NOALIAS_CRATE NOALIAS_TYPE NOALIAS_BUILDS NOALIAS_CARGO_FLAGS NOALIAS_TARGET_DIR CARGO_TARGET_DIR \
  CARGO_PROFILE_RELEASE_CODEGEN_UNITS RUSTFLAGS RUSTC_WORKSPACE_WRAPPER CARGO_BUILD_RUSTC_WORKSPACE_WRAPPER || true

fail() {
  echo "FAIL: $*" >&2
  exit 1
}

# The mktemp line above, as a regression case: this test and noalias.sh
# copied to a scratch directory and run from there with a TMPDIR where
# `mktemp -d` fails exit non-zero at mktemp, before the trap and before
# any case (no physical path taken, no CARGO_HOME made, nothing built),
# and the scratch directory is left as it was. NOALIAS_TEST_NESTED keeps
# that run from running this case again.
if [ -z "${NOALIAS_TEST_NESTED-}" ]; then
  _s=$tmp/mktemp-fails
  mkdir -p "$_s/kit/make"
  cp "$script" "$_s/kit/make/noalias.sh"
  cp kit/noalias-test.sh "$_s/kit/noalias-test.sh"
  if (cd "$_s" && NOALIAS_TEST_NESTED=1 TMPDIR=/nonexistent sh kit/noalias-test.sh) > "$tmp/mktemp-fails.out" 2>&1; then
    cat "$tmp/mktemp-fails.out" >&2
    fail "mktemp-fails: the test passed with a TMPDIR where mktemp -d fails"
  fi
  _l=$(cd "$_s" 2> /dev/null && find . | LC_ALL=C sort | tr '\n' ' ') || _l="(no directory)"
  [ "$_l" = ". ./kit ./kit/make ./kit/make/noalias.sh ./kit/noalias-test.sh " ] \
    || { cat "$tmp/mktemp-fails.out" >&2; fail "mktemp-fails: the scratch directory it ran in changed: $_l"; }
  ! grep -v '^FAIL: mktemp -d made no directory$' "$tmp/mktemp-fails.out" | grep -qE '^ok |FAIL' \
    || { cat "$tmp/mktemp-fails.out" >&2; fail "mktemp-fails: the test went on past mktemp"; }
  rm -r "$_s" "$tmp/mktemp-fails.out"
  echo "ok with a TMPDIR where mktemp -d fails, the test stops at mktemp and leaves the directory it runs in as it was"
fi

# With RUSTC_WORKSPACE_WRAPPER unset, noalias.sh refuses any cargo
# configuration file in CARGO_HOME or above the fixture, so the host's
# own (a ~/.cargo/config.toml for sccache or a mirror) must not reach
# the cases: CARGO_HOME is an empty directory of the test's (the fixture
# has no dependencies), and a configuration file above $tmp stops the
# test here, naming it, rather than fail the cases on correct code.
export CARGO_HOME="$tmp/cargo-home"
mkdir "$CARGO_HOME"
_d=$(dirname "$tmp")
while :; do
  for _c in "$_d/.cargo/config.toml" "$_d/.cargo/config"; do
    [ ! -e "$_c" ] || fail "a cargo configuration file above the test's directory ($_c), which noalias.sh would refuse in every case: run it with TMPDIR elsewhere"
  done
  [ "$_d" != / ] || break
  _d=$(dirname "$_d")
done

fx=$tmp/fixture
mkdir -p "$fx/src"
nl='
'
# manifest TYPES: the fixture's Cargo.toml, its library's crate-type
# TYPES (a TOML list's items).
manifest() {
  cat > "$fx/Cargo.toml" <<EOF
[package]
name = "noalias-fx"
version = "0.1.0"
edition = "2021"

[lib]
crate-type = [$1]

[features]
pinned = []

# As challoc's: noalias.sh turns fat LTO off for its builds.
[profile.release]
lto = true
EOF
}
manifest '"rlib", "cdylib"'
# lib PINNED [ro]: the fixture's src/lib.rs, with a PhantomPinned field
# in Heap when PINNED is yes, or under the feature `pinned` when it is
# feature; with ro, Heap has its `&self` method only. Each method is
# #[inline(never)], so rustc's own inliner leaves it a `define`.
lib() {
  case $1 in
    yes) pin='pub _pin: core::marker::PhantomPinned,' init='_pin: core::marker::PhantomPinned,' ;;
    feature) pin='#[cfg(feature = "pinned")] pub _pin: core::marker::PhantomPinned,' \
      init='#[cfg(feature = "pinned")] _pin: core::marker::PhantomPinned,' ;;
    *) pin='' init='' ;;
  esac
  muts='        #[inline(never)]
        pub fn push(&mut self, x: u64) {
            self.slots[self.n % 8] = x;
            self.n += 1;
        }
        #[inline(never)]
        pub fn peek(&mut self) -> u64 {
            self.slots[1]
        }'
  calls='    h.push(x);
    let y = h.peek();'
  bind='let mut h'
  if [ "${2-}" = ro ]; then muts='' calls='    let y = 0;' bind='let h'; fi
  cat > "$fx/src/lib.rs" <<EOF
pub mod heap {
    pub struct Heap {
        pub slots: [u64; 8],
        pub n: usize,
        $pin
    }
    impl Heap {
        pub fn new() -> Self {
            Heap { slots: [0; 8], n: 0, $init }
        }
$muts
        #[inline(never)]
        pub fn first(&self) -> u64 {
            self.slots[0]
        }
        #[inline(never)]
        pub fn into_n(mut self) -> usize {
            self.n += 1;
            self.slots[self.n % 8] = 7;
            self.n + self.slots[3] as usize
        }
    }
}

#[no_mangle]
pub extern "C" fn noalias_fx(x: u64) -> u64 {
    $bind = heap::Heap::new();
$calls
    let f = h.first();
    f + x + y + h.into_n() as u64
}
EOF
}

# run NAME WANT [VAR=VALUE...]: noalias.sh over the fixture with the
# settings, from the fixture (or from DIR, when RUN_DIR=DIR is first);
# it must exit WANT (0, 1, or 2 for a refused run), its output to
# $tmp/NAME.
run() {
  _name=$1 _want=$2 _dir=$fx
  shift 2
  case ${1-} in
    RUN_DIR=*)
      _dir=${1#RUN_DIR=}
      shift
      ;;
  esac
  if (cd "$_dir" && env NOALIAS_CRATE=noalias-fx NOALIAS_TYPE=heap::Heap "$@" sh "$script") > "$tmp/$_name" 2>&1; then
    _rc=0
  else
    _rc=$?
  fi
  [ "$_rc" -eq "$_want" ] || { cat "$tmp/$_name" >&2; fail "$_name: got = exit $_rc, want = exit $_want"; }
}

# has NAME TEXT: the output of run NAME has a line TEXT.
has() {
  grep -qxF -- "$2" "$tmp/$1" || { cat "$tmp/$1" >&2; fail "$1: no line '$2'"; }
}

# names NAME: the output of run NAME flags push and peek (and nothing
# else), lists first as the one &self and into_n as the one by value.
names() {
  _sym='  _RNvMNtCs[0-9A-Za-z]*_10noalias_fx4heapNtB2_4Heap'
  sed -n '/take a noalias &mut self:/,/^[^ ]/p' "$tmp/$1" | grep '^  ' > "$tmp/$1.flagged" || true
  sed -n '/take a noalias readonly &self/,/^[^ ]/p' "$tmp/$1" | grep '^  ' > "$tmp/$1.ro" || true
  sed -n '/take self by value/,/^[^ ]/p' "$tmp/$1" | grep '^  ' > "$tmp/$1.bv" || true
  grep -qxE "${_sym}4push" "$tmp/$1.flagged" && grep -qxE "${_sym}4peek" "$tmp/$1.flagged" \
    && [ "$(wc -l < "$tmp/$1.flagged")" -eq 2 ] \
    || { cat "$tmp/$1" >&2; fail "$1: got = another flagged list, want = push and peek"; }
  grep -qxE "${_sym}5first" "$tmp/$1.ro" && [ "$(wc -l < "$tmp/$1.ro")" -eq 1 ] \
    || { cat "$tmp/$1" >&2; fail "$1: got = another &self list, want = first alone"; }
  grep -qxE "${_sym}6into_n" "$tmp/$1.bv" && [ "$(wc -l < "$tmp/$1.bv")" -eq 1 ] \
    || { cat "$tmp/$1" >&2; fail "$1: got = another by-value list, want = into_n alone"; }
}

# ir REL NAME: some file NAME (a glob) of the library's IR is under REL
# (TARGET_DIR/release or TARGET_DIR/TRIPLE/release): in REL/deps (a
# cargo before 1.100) or in the library's REL/build/PACKAGE/HASH/out
# (cargo 1.100's build directory layout).
ir() {
  # NAME is left unquoted so that it globs; it holds no blank.
  # shellcheck disable=SC2231
  for _f in "$1"/deps/$2 "$1"/build/noalias-fx/*/out/$2; do
    case $_f in
      */deps/*) ;;
      *) [ -e "${_f%/out/*}/fingerprint/lib-noalias_fx" ] || continue ;;
    esac
    [ ! -e "$_f" ] || return 0
  done
  return 1
}

# libout [rm]: sets _out to the library's out directory in the gap
# cases' target directory (cargo 1.100's layout, the one whose
# fingerprint has lib-noalias_fx), or to its deps directory with a cargo
# before 1.100; with rm, that fingerprint directory goes, as a build
# interrupted after rustc wrote its IR leaves it.
libout() {
  _out=
  for _fp in "$tmp/gap-target/noalias-default/release/build/noalias-fx"/*/fingerprint/lib-noalias_fx; do
    [ -e "$_fp" ] || continue
    _out=${_fp%/fingerprint/*}/out
    [ "${1-}" != rm ] || rm -rf "${_fp%/*}"
  done
  [ -n "$_out" ] || _out=$tmp/gap-target/noalias-default/release/deps
}

# touch_cargo FILE: a cargo on PATH ($tmp/touch) that touches FILE, if
# it is there, and then runs cargo.
touch_cargo() {
  mkdir -p "$tmp/touch"
  cat > "$tmp/touch/cargo" << EOF
#!/bin/sh
[ ! -e "$1" ] || touch "$1"
exec "$(command -v cargo)" "\$@"
EOF
  chmod +x "$tmp/touch/cargo"
}

flagged='default: FAIL 2 of 4 Heap methods take a noalias &mut self:'
clean='default: ok, 4 Heap methods take self, no &mut self is noalias'

lib no
(cd "$fx" && cargo generate-lockfile --offline -q) || fail "cargo generate-lockfile in the fixture"
run unpin 1
has unpin "$flagged"
has unpin "1 take a noalias readonly &self (allowed):"
has unpin "1 take self by value (allowed):"
names unpin
grep -c '^self-test: ok ' "$tmp/unpin" | grep -qx 5 || fail "unpin: the self-test did not run first"
echo "ok an Unpin type's &mut self is noalias, and fails, a &mut self that only reads included; a self by value is not"

run unpin-again 1
has unpin-again "$flagged"
echo "ok a rerun in the same target directory gives the same verdict"

# An exported CDPATH whose entry holds target/noalias-default: a cd of
# the default (relative) target directory through it would go there and
# print it, so the wrapper's path would hold two lines and its cp fail.
# noalias.sh unsets CDPATH, so the build runs in the fixture's target
# and the entry's directory stays empty.
mkdir -p "$tmp/cdpath-dir/target/noalias-default"
run cdpath 1 CDPATH="$tmp/cdpath-dir"
has cdpath "$flagged"
[ -x "$fx/target/noalias-default/noalias-rustc-wrapper" ] \
  || { cat "$tmp/cdpath" >&2; fail "cdpath: no wrapper in the fixture's target directory"; }
[ -z "$(ls -A "$tmp/cdpath-dir/target/noalias-default")" ] \
  || { cat "$tmp/cdpath" >&2; fail "cdpath: the build wrote into CDPATH's target directory"; }
rm -r "$tmp/cdpath-dir"
echo "ok an exported CDPATH does not move the target directory or break the wrapper's path"

# A target directory through a symlink and then `..`: mkdir -p and cargo
# take the `..` after the symlink (the kernel's path), where a logical
# cd (busybox sh's) would drop it by name, find no $tmp/tl/out and stop
# the run before cargo. noalias.sh's cd -P goes where mkdir went.
mkdir -p "$tmp/tl" "$tmp/tl-real/c"
ln -s "$tmp/tl-real/c" "$tmp/tl/link"
run target-link 1 NOALIAS_TARGET_DIR="$tmp/tl/link/../out"
has target-link "$flagged"
[ -x "$tmp/tl-real/out/noalias-default/noalias-rustc-wrapper" ] \
  || { cat "$tmp/target-link" >&2; fail "target-link: no wrapper in the target directory the kernel's path names"; }
[ ! -e "$tmp/tl/out" ] \
  || { cat "$tmp/target-link" >&2; fail "target-link: the run made the target directory with .. dropped by name"; }
rm -r "$tmp/tl" "$tmp/tl-real"
echo "ok a target directory through a symlink and .. is the one mkdir and cargo take"

# The default target directory's noalias-default as a symlink to a
# directory whose name ends in a newline, with no directory of that name
# without it: noalias.sh reads the physical path cd -P lands in with a
# sentinel, so the wrapper goes into the real directory, where
# $(cd -P ... && pwd) alone would drop the newline and the cp would fail
# before cargo ran.
mv "$fx/target/noalias-default" "$tmp/tn-saved"
mkdir -p "$tmp/tn-out${nl}"
ln -s "$tmp/tn-out${nl}" "$fx/target/noalias-default"
run target-link-newline 1
has target-link-newline "$flagged"
[ -x "$tmp/tn-out${nl}/noalias-rustc-wrapper" ] \
  || { cat "$tmp/target-link-newline" >&2; fail "target-link-newline: no wrapper in the directory whose name ends in a newline"; }
[ ! -e "$tmp/tn-out" ] \
  || { cat "$tmp/target-link-newline" >&2; fail "target-link-newline: the run made the target directory with its trailing newline dropped"; }
rm "$fx/target/noalias-default"
rm -r "$tmp/tn-out${nl}"
mv "$tmp/tn-saved" "$fx/target/noalias-default"
echo "ok a default target directory through a symlink to a directory whose name ends in a newline keeps the newline"

run opt0 1 CARGO_PROFILE_RELEASE_OPT_LEVEL=0
has opt0 "$flagged"
names opt0
echo "ok a release profile at opt-level 0 still shows the noalias &mut self"

# RUSTFLAGS come after `cargo rustc --`'s arguments, so their opt-level
# wins: with nothing noundef, the run fails rather than pass.
run rustflags-opt0 1 RUSTFLAGS='-C opt-level=0'
grep -q "^default: FAIL no Heap method's self is noundef" "$tmp/rustflags-opt0" \
  || { cat "$tmp/rustflags-opt0" >&2; fail "rustflags-opt0: no failure for an unoptimized build"; }
echo "ok an opt-level 0 in RUSTFLAGS fails the run"

# Two targets in one build, written by a stub cargo; each is scanned on
# its own and must pass on its own. STUB=units: one has a whole-crate .ll
# (clean), the other per-unit files (a noalias &mut self). STUB=opt: one
# is optimized and clean, the other unoptimized (no noundef).
mkdir -p "$tmp/stub"
cat > "$tmp/stub/cargo" <<'EOF'
#!/bin/sh
a=$CARGO_TARGET_DIR/aarch64-unknown-linux-gnu/release/deps
b=$CARGO_TARGET_DIR/x86_64-unknown-linux-gnu/release/deps
s='define void @_RNvMNtCsabc_10noalias_fx4heapNtB2_4Heap4push'
mkdir -p "$a" "$b"
printf '%s\n' "$s(ptr noundef nonnull align 8 %self) {" > "$a/noalias_fx.ll"
if [ "$STUB" = units ]; then
  printf '%s\n' "$s(ptr noalias noundef align 8 %self) {" > "$b/noalias_fx.noalias_fx.abc-cgu.0.rcgu.ll"
  printf '%s\n' 'define i64 @_RNvMNtCsabc_10noalias_fx4heapNtB2_4Heap5first(ptr noalias noundef readonly align 8 %self) {' \
    > "$b/noalias_fx.noalias_fx.abc-cgu.1.rcgu.ll"
else
  printf '%s\n' "$s(ptr align 8 %self) {" > "$b/noalias_fx.ll"
fi
EOF
chmod +x "$tmp/stub/cargo"
run two-targets 1 PATH="$tmp/stub:$PATH" STUB=units NOALIAS_TARGET_DIR="$tmp/stub-units-target"
has two-targets "default (aarch64-unknown-linux-gnu): ok, 1 Heap methods take self, no &mut self is noalias"
has two-targets "default (x86_64-unknown-linux-gnu): FAIL 1 of 2 Heap methods take a noalias &mut self:"
run two-opt 1 PATH="$tmp/stub:$PATH" STUB=opt NOALIAS_TARGET_DIR="$tmp/stub-opt-target"
has two-opt "default (aarch64-unknown-linux-gnu): ok, 1 Heap methods take self, no &mut self is noalias"
grep -q "^default (x86_64-unknown-linux-gnu): FAIL no Heap method's self is noundef" "$tmp/two-opt" \
  || { cat "$tmp/two-opt" >&2; fail "two-opt: the unoptimized target did not fail"; }
echo "ok two targets in one build are each scanned and must each pass (whole and per-unit IR; optimized and not)"

run cargo-flags 1 RUN_DIR="$tmp" NOALIAS_CARGO_FLAGS='--manifest-path fixture/Cargo.toml'
has cargo-flags "$flagged"
[ -d "$tmp/target/noalias-default" ] || fail "cargo-flags: no target directory under the directory it ran from"
echo "ok NOALIAS_CARGO_FLAGS reach cargo (--manifest-path from the fixture's parent)"

host=$(rustc -vV | sed -n 's/^host: //p')
run triple 1 NOALIAS_CARGO_FLAGS="--target $host"
has triple "$flagged"
ir "$fx/target/noalias-default/$host/release" noalias_fx.ll \
  || fail "triple: no IR under $host/release, so the case tested nothing"
run triple-again 1 NOALIAS_CARGO_FLAGS="--target $host"
has triple-again "$flagged"
echo "ok a build with a target triple ($host), and its rerun"

lib yes
run pinned 0
has pinned "$clean"
echo "ok a PhantomPinned type's &mut self is not noalias, and passes"

lib feature
run builds 1 NOALIAS_BUILDS='plain pin' NOALIAS_FLAGS_pin='--features pinned'
has builds "plain: ${flagged#default: }"
has builds "pin: ${clean#default: }"
[ -d "$fx/target/noalias-plain" ] && [ -d "$fx/target/noalias-pin" ] || fail "builds: not one target directory per build"
echo "ok two builds, each its own verdict and target directory"

run cgus 1 CARGO_PROFILE_RELEASE_CODEGEN_UNITS=4 NOALIAS_BUILDS='plain pin' NOALIAS_FLAGS_pin='--features pinned' \
  NOALIAS_TARGET_DIR="$tmp/cgu"
has cgus "plain: ${flagged#default: }"
has cgus "pin: ${clean#default: }"
if ir "$tmp/cgu/noalias-plain/release" noalias_fx.ll \
  || ! ir "$tmp/cgu/noalias-plain/release" 'noalias_fx.*.rcgu.ll'; then
  fail "cgus: got = one .ll file, want = one for each codegen unit"
fi
echo "ok several codegen units give the same verdicts"

# The builds' target directories still hold one .ll each, for an Unpin
# type in plain. Pinned now, and with several codegen units, plain must
# pass: the earlier run's noalias_fx.ll is gone, not scanned.
lib yes
run stale 0 CARGO_PROFILE_RELEASE_CODEGEN_UNITS=4 NOALIAS_BUILDS='plain pin' NOALIAS_FLAGS_pin='--features pinned'
has stale "plain: ${clean#default: }"
! ir "$fx/target/noalias-plain/release" noalias_fx.ll || fail "stale: an earlier run's noalias_fx.ll is still there"
echo "ok an earlier run's IR is not scanned"

# An earlier build's clean whole-crate noalias_fx.ll left in the
# library's out directory with no fingerprint (a build interrupted after
# rustc wrote its IR), where cargo builds the library again: noalias.sh's
# cleanup clears the crate's IR from that directory too, since no
# fingerprint marks it a build script's. With the type Unpin and several
# codegen units, the run must fail on this build's .rcgu.ll files, not
# pass on the old .ll, and the old .ll is gone afterwards. With a cargo
# before 1.100 (no such out directory) the file goes in deps/, and the
# case holds as well.
lib yes
run gap-whole 0 NOALIAS_TARGET_DIR="$tmp/gap-whole-target"
has gap-whole "$clean"
for _f in "$tmp/gap-whole-target/noalias-default/release/deps/noalias_fx.ll" \
  "$tmp/gap-whole-target/noalias-default/release/build/noalias-fx"/*/out/noalias_fx.ll; do
  [ ! -s "$_f" ] || cp "$_f" "$tmp/clean.ll"
done
[ -s "$tmp/clean.ll" ] || fail "gap: no whole-crate noalias_fx.ll from the clean run"
run gap-units 0 CARGO_PROFILE_RELEASE_CODEGEN_UNITS=4 NOALIAS_TARGET_DIR="$tmp/gap-target"
has gap-units "$clean"
libout rm
cp "$tmp/clean.ll" "$_out/noalias_fx.ll"
lib no
run gap 1 CARGO_PROFILE_RELEASE_CODEGEN_UNITS=4 NOALIAS_TARGET_DIR="$tmp/gap-target"
has gap "$flagged"
[ ! -e "$_out/noalias_fx.ll" ] || fail "gap: the earlier build's noalias_fx.ll is still in the out directory"
echo "ok an earlier build's IR in an out directory with no fingerprint is cleared, not scanned"

# The timestamp filters, the second guard behind that cleanup: a clean
# noalias_fx.ll that a cargo on PATH puts in the library's out directory
# after the cleanup, so it is still there when the IR is scanned, dated
# a day after the build (a file copied from a machine whose clock runs
# ahead) or a day before it. It is newer than the stamp made after the
# build, or not newer than the one made before it, so it is not
# scanned: the run fails on this build's .rcgu.ll files. Were it scanned,
# the run would refuse a target with both a whole-crate .ll and .rcgu.ll
# files instead. A day, so that no build is slow enough to bring it
# inside the window.
# drop_cargo FILE TIME: a cargo on PATH ($tmp/touch) that copies the
# clean run's whole-crate IR to FILE, dated TIME (seconds since the
# epoch), and then runs cargo.
drop_cargo() {
  mkdir -p "$tmp/touch"
  cat > "$tmp/touch/cargo" << EOF
#!/bin/sh
cp "$tmp/clean.ll" "$1"
touch -d "@$2" "$1"
exec "$(command -v cargo)" "\$@"
EOF
  chmod +x "$tmp/touch/cargo"
}
for _c in future:86400 past:-86400; do
  _n=gap-${_c%%:*}
  libout
  drop_cargo "$_out/noalias_fx.ll" "$(($(date +%s) + ${_c#*:}))"
  run "$_n" 1 PATH="$tmp/touch:$PATH" CARGO_PROFILE_RELEASE_CODEGEN_UNITS=4 NOALIAS_TARGET_DIR="$tmp/gap-target"
  has "$_n" "$flagged"
  [ -e "$_out/noalias_fx.ll" ] || fail "$_n: the dropped noalias_fx.ll is gone, so the scan never saw it"
done
echo "ok IR in the library's out directory dated after or before the build is not scanned"

# The same with that clean noalias_fx.ll dated inside the build's window
# (a cache's clock ahead by less than the build takes): a cargo on PATH
# touches it, if it is still there, then runs cargo, so it would be
# newer than the first stamp and not newer than the second, which
# timestamps cannot tell from this build's IR. noalias.sh clears the
# crate's IR from every out directory that is not a build script's
# before the build, whatever its time, so it is gone: the run fails on
# this build's .rcgu.ll files, and the file is not there afterwards.
libout rm
cp "$tmp/clean.ll" "$_out/noalias_fx.ll"
touch_cargo "$_out/noalias_fx.ll"
run gap-window 1 PATH="$tmp/touch:$PATH" CARGO_PROFILE_RELEASE_CODEGEN_UNITS=4 NOALIAS_TARGET_DIR="$tmp/gap-target"
has gap-window "$flagged"
[ ! -e "$_out/noalias_fx.ll" ] || fail "gap-window: the earlier build's noalias_fx.ll is still in the out directory"
echo "ok an earlier build's whole-crate IR dated inside the build's window is cleared, not scanned"

# The same with an earlier build's extra codegen unit: a
# noalias_fx.*.rcgu.ll this build does not write (the earlier build had
# more units), holding a clean &mut self method of the type, beside a
# type with only a &self and a by-value method, dated inside the build's
# window. Were it scanned with this build's units, it would be the
# &mut self witness and the run would pass; it is cleared, so the run
# fails as ro-only does.
lib no ro
libout rm
_stale=$_out/noalias_fx.noalias_fx.stale-cgu.9.rcgu.ll
printf '%s\n' 'define void @_RNvMNtCsabc_10noalias_fx4heapNtB2_4Heap4push(ptr noundef nonnull align 8 %self) {' > "$_stale"
touch_cargo "$_stale"
run gap-unit 1 PATH="$tmp/touch:$PATH" CARGO_PROFILE_RELEASE_CODEGEN_UNITS=4 NOALIAS_TARGET_DIR="$tmp/gap-target"
grep -q '^default: FAIL no Heap method with a &mut self' "$tmp/gap-unit" \
  || { cat "$tmp/gap-unit" >&2; fail "gap-unit: an earlier build's codegen unit was scanned with this build's"; }
[ ! -e "$_stale" ] || fail "gap-unit: the earlier build's codegen unit is still in the out directory"
echo "ok an earlier build's extra codegen unit dated inside the build's window is cleared, not scanned"

# A whole-crate .ll that appears in the library's out directory during
# the build, beside this build's .rcgu.ll files (a cargo on PATH writes
# it there after noalias.sh's cleanup): one build writes only one kind,
# and which is this build's cannot be told, so the run must refuse, not
# pass on it.
lib no
libout
cat > "$tmp/touch/cargo" << EOF
#!/bin/sh
cp "$tmp/clean.ll" "$_out/noalias_fx.ll"
exec "$(command -v cargo)" "\$@"
EOF
run gap-both 1 PATH="$tmp/touch:$PATH" CARGO_PROFILE_RELEASE_CODEGEN_UNITS=4 NOALIAS_TARGET_DIR="$tmp/gap-target"
grep -q "^default: both a whole-crate .ll ($_out/noalias_fx.ll) and per-unit .rcgu.ll files for noalias_fx under " "$tmp/gap-both" \
  || { cat "$tmp/gap-both" >&2; fail "gap-both: no refusal of a whole-crate .ll beside this build's .rcgu.ll files"; }
echo "ok a whole-crate .ll written beside this build's .rcgu.ll files during the build is refused"

# Incremental compilation on in the profile, with several codegen units:
# rustc would hard-link a reused unit's .rcgu.ll from its incremental
# cache, keeping the cache's older time, so a rerun would find no IR
# newer than its stamp. noalias.sh builds with CARGO_INCREMENTAL=0, so
# the rerun writes every unit's IR again and gives the same verdict.
run incr 1 CARGO_PROFILE_RELEASE_INCREMENTAL=true CARGO_PROFILE_RELEASE_CODEGEN_UNITS=4 \
  NOALIAS_TARGET_DIR="$tmp/incr-target"
has incr "$flagged"
run incr-again 1 CARGO_PROFILE_RELEASE_INCREMENTAL=true CARGO_PROFILE_RELEASE_CODEGEN_UNITS=4 \
  NOALIAS_TARGET_DIR="$tmp/incr-target"
has incr-again "$flagged"
echo "ok incremental compilation in the profile, and its rerun"

# `-C incremental=DIR` in the caller's flags, which CARGO_INCREMENTAL=0
# does not take out: rustc would link each reused unit's .rcgu.ll from
# DIR with its older time, so after an edit only the recompiled units
# would be scanned. The library's compile is refused, however the flag
# is written and wherever it comes from (RUSTFLAGS,
# CARGO_ENCODED_RUSTFLAGS, a configuration's build.rustflags, an @FILE
# argument file). rustc's option parser takes short options grouped in
# one argument, so -OCincremental=DIR (-O, then -C with the rest of the
# argument) and -gOC incremental=DIR (-g, -O, then -C with the next
# argument) are refused too; so is a -C after an argument that only ends
# in C (-Cmetadata=xC, whose C is in -C's value, not an option). It also
# takes a one-letter option written as a long one, so --C incremental=DIR
# and --C=incremental=DIR are refused as -C's.
printf '%s\n' -C "incremental=$tmp/inc" > "$tmp/incr-args"
for _c in "rustflags:-C incremental=$tmp/inc:RUSTFLAGS=-C incremental=$tmp/inc" \
  "codegen:--codegen incremental=$tmp/inc:RUSTFLAGS=--codegen incremental=$tmp/inc" \
  "long-c:--C incremental=$tmp/inc:RUSTFLAGS=--C incremental=$tmp/inc" \
  "long-c-eq:--C=incremental=$tmp/inc:RUSTFLAGS=--C=incremental=$tmp/inc" \
  "grouped:-OCincremental=$tmp/inc:RUSTFLAGS=-OCincremental=$tmp/inc" \
  "grouped-next:-gOC incremental=$tmp/inc:RUSTFLAGS=-gOC incremental=$tmp/inc" \
  "after-c:-C incremental=$tmp/inc:RUSTFLAGS=-Cmetadata=xC -C incremental=$tmp/inc" \
  "encoded:-Cincremental=$tmp/inc:CARGO_ENCODED_RUSTFLAGS=-Cincremental=$tmp/inc" \
  "config:--codegen=incremental=$tmp/inc:CARGO_BUILD_RUSTFLAGS=--codegen=incremental=$tmp/inc" \
  "argfile:-C incremental=$tmp/inc:RUSTFLAGS=@$tmp/incr-args"; do
  _n=incr-${_c%%:*}
  _v=${_c#*:}
  _flag=${_v%%:*}
  run "$_n" 1 CARGO_PROFILE_RELEASE_CODEGEN_UNITS=4 NOALIAS_TARGET_DIR="$tmp/incr-target" "${_v#*:}"
  grep -qF "'s rustc gets $_flag (incremental compilation)" "$tmp/$_n" \
    || { cat "$tmp/$_n" >&2; fail "$_n: the wrapper did not refuse $_flag"; }
  grep -qF "default: rustc gets $_flag: with incremental compilation" "$tmp/$_n" \
    || { cat "$tmp/$_n" >&2; fail "$_n: no line naming $_flag"; }
  ! grep -q '^default: \(ok\|FAIL\)' "$tmp/$_n" || { cat "$tmp/$_n" >&2; fail "$_n: a verdict despite the refusal"; }
done
echo "ok -C incremental in the caller's flags is refused (RUSTFLAGS, -C, --C and --codegen, grouped short options, CARGO_ENCODED_RUSTFLAGS, build.rustflags, @FILE)"

# An @FILE argument the wrapper cannot read is refused, since it cannot
# tell whether the file turns incremental compilation on. The caller's
# RUSTC_WRAPPER, which cargo runs before the workspace wrapper, appends
# it for the fixture alone, so cargo's probe of rustc never sees it.
cat > "$tmp/argmissing" << EOF
#!/bin/sh
w=\$1
shift
case \${CARGO_PKG_NAME-} in
  noalias-fx) exec "\$w" "\$@" "@$tmp/no-such-args" ;;
esac
exec "\$w" "\$@"
EOF
chmod +x "$tmp/argmissing"
run incr-argfile-missing 1 CARGO_PROFILE_RELEASE_CODEGEN_UNITS=4 NOALIAS_TARGET_DIR="$tmp/incr-target" RUSTC_WRAPPER="$tmp/argmissing"
grep -qF "noalias-fx's rustc gets @$tmp/no-such-args (an argument file noalias.sh cannot read" "$tmp/incr-argfile-missing" \
  || { cat "$tmp/incr-argfile-missing" >&2; fail "incr-argfile-missing: the wrapper did not refuse an argument file it cannot read"; }
grep -qF "default: rustc gets @$tmp/no-such-args (an argument file noalias.sh cannot read" "$tmp/incr-argfile-missing" \
  || { cat "$tmp/incr-argfile-missing" >&2; fail "incr-argfile-missing: no line naming the argument file"; }
! grep -q '^default: \(ok\|FAIL\)' "$tmp/incr-argfile-missing" \
  || { cat "$tmp/incr-argfile-missing" >&2; fail "incr-argfile-missing: a verdict despite the refusal"; }
echo "ok an argument file the wrapper cannot read is refused"

# The caller's RUSTC_WORKSPACE_WRAPPER still runs, inside noalias.sh's.
cat > "$tmp/ww" <<EOF2
#!/bin/sh
echo "\$CARGO_PKG_NAME" >> "$tmp/ww.log"
exec "\$@"
EOF2
chmod +x "$tmp/ww"
run workspace-wrapper 1 RUSTC_WORKSPACE_WRAPPER="$tmp/ww"
has workspace-wrapper "$flagged"
grep -qx noalias-fx "$tmp/ww.log" || fail "workspace-wrapper: the caller's RUSTC_WORKSPACE_WRAPPER did not run"
echo "ok the caller's RUSTC_WORKSPACE_WRAPPER still runs"

# A relative RUSTC_WORKSPACE_WRAPPER (one that holds a /) is a path from
# the directory cargo starts in, as cargo takes it, not from the
# workspace root rustc runs in: from the fixture's parent, with
# --manifest-path, ./ww-rel is $tmp/ww-rel, which runs, and not the
# fixture's own ww-rel, which logs to ww-decoy.log.
cp "$tmp/ww" "$tmp/ww-rel"
cat > "$fx/ww-rel" <<EOF2
#!/bin/sh
echo "\$CARGO_PKG_NAME" >> "$tmp/ww-decoy.log"
exec "\$@"
EOF2
chmod +x "$fx/ww-rel"
: > "$tmp/ww.log"
: > "$tmp/ww-decoy.log"
run ww-relative 1 RUN_DIR="$tmp" NOALIAS_TARGET_DIR="$tmp/ww-rel-target" \
  NOALIAS_CARGO_FLAGS='--manifest-path fixture/Cargo.toml' RUSTC_WORKSPACE_WRAPPER=./ww-rel
has ww-relative "$flagged"
grep -qx noalias-fx "$tmp/ww.log" || { cat "$tmp/ww-relative" >&2; fail "ww-relative: the wrapper in the directory cargo starts in did not run"; }
[ ! -s "$tmp/ww-decoy.log" ] || fail "ww-relative: the workspace root's ww-rel ran in place of the caller's"
rm "$fx/ww-rel" "$tmp/ww-rel" "$tmp/ww-decoy.log"
rm -rf "$tmp/ww-rel-target"
echo "ok a relative RUSTC_WORKSPACE_WRAPPER is taken from the directory cargo starts in"

# A RUSTC_WORKSPACE_WRAPPER with no / is a program cargo looks up in
# PATH, and stays one: ww-path in $tmp/ww-bin on PATH runs, not the
# ww-path in the directory cargo starts in (the fixture), which logs to
# ww-decoy.log.
mkdir -p "$tmp/ww-bin"
cp "$tmp/ww" "$tmp/ww-bin/ww-path"
cat > "$fx/ww-path" <<EOF2
#!/bin/sh
echo "\$CARGO_PKG_NAME" >> "$tmp/ww-decoy.log"
exec "\$@"
EOF2
chmod +x "$fx/ww-path"
: > "$tmp/ww.log"
: > "$tmp/ww-decoy.log"
run ww-bare 1 PATH="$tmp/ww-bin:$PATH" NOALIAS_TARGET_DIR="$tmp/ww-rel-target" RUSTC_WORKSPACE_WRAPPER=ww-path
has ww-bare "$flagged"
grep -qx noalias-fx "$tmp/ww.log" || { cat "$tmp/ww-bare" >&2; fail "ww-bare: the wrapper on PATH did not run"; }
[ ! -s "$tmp/ww-decoy.log" ] || fail "ww-bare: the ww-path in the directory cargo starts in ran in place of the one on PATH"
rm -r "$fx/ww-path" "$tmp/ww-bin" "$tmp/ww-rel-target"
echo "ok a RUSTC_WORKSPACE_WRAPPER with no / is looked up in PATH"

# One whose only separator is a backslash is a path from the directory
# cargo starts in too, as cargo takes it: from the fixture's parent,
# with --manifest-path, ww\bs is $tmp/ww\bs, which runs, not the
# fixture's ww\bs. No ww\bs is on PATH.
cp "$tmp/ww" "$tmp/ww\\bs"
cat > "$fx/ww\\bs" <<EOF2
#!/bin/sh
echo "\$CARGO_PKG_NAME" >> "$tmp/ww-decoy.log"
exec "\$@"
EOF2
chmod +x "$fx/ww\\bs"
: > "$tmp/ww.log"
: > "$tmp/ww-decoy.log"
run ww-backslash 1 RUN_DIR="$tmp" NOALIAS_TARGET_DIR="$tmp/ww-rel-target" \
  NOALIAS_CARGO_FLAGS='--manifest-path fixture/Cargo.toml' RUSTC_WORKSPACE_WRAPPER='ww\bs'
has ww-backslash "$flagged"
grep -qx noalias-fx "$tmp/ww.log" || { cat "$tmp/ww-backslash" >&2; fail "ww-backslash: the wrapper in the directory cargo starts in did not run"; }
[ ! -s "$tmp/ww-decoy.log" ] || fail "ww-backslash: the workspace root's ww\\bs ran in place of the caller's"
rm "$fx/ww\\bs" "$tmp/ww\\bs" "$tmp/ww-decoy.log"
rm -rf "$tmp/ww-rel-target"
echo "ok a RUSTC_WORKSPACE_WRAPPER whose only separator is a backslash is taken from the directory cargo starts in"

# A workspace wrapper the cargo configuration may set
# (build.rustc-workspace-wrapper) would be replaced by noalias.sh's own,
# and noalias.sh does not parse cargo's configuration, so with
# RUSTC_WORKSPACE_WRAPPER unset the run is refused before any build
# whenever the configuration could set it: a .cargo/config.toml or
# .cargo/config here, in a parent of the physical path or in CARGO_HOME
# (whatever it holds: the key bare, quoted, with an escape, after a `#`
# in a string, in a file an include key names, or not at all),
# CARGO_BUILD_RUSTC_WORKSPACE_WRAPPER, or a --config among the cargo
# flags (KEY=VALUE or FILE, as the word after it or after --config=).
# With RUSTC_WORKSPACE_WRAPPER set (to the wrapper, or empty for none),
# which outranks the configuration for cargo too, the run goes ahead.
# refused NAME TEXT [VAR=VALUE...]: run NAME is refused (exit 2) before
# any build, its message naming TEXT as the configuration.
refused() {
  _rn=$1 _rt=$2
  shift 2
  : > "$tmp/ww.log"
  rm -rf "$tmp/ww-target"
  run "$_rn" 2 "$@" NOALIAS_TARGET_DIR="$tmp/ww-target"
  grep -qF "noalias.sh: the cargo configuration ($_rt) can set build.rustc-workspace-wrapper, " "$tmp/$_rn" \
    || { cat "$tmp/$_rn" >&2; fail "$_rn: no refusal naming $_rt"; }
  [ ! -d "$tmp/ww-target" ] && [ ! -s "$tmp/ww.log" ] || fail "$_rn: a build ran despite the refusal"
}
printf '[build]\nrustc-workspace-wrapper = "%s"\n' "$tmp/ww" > "$tmp/ww.toml"
printf 'include = ["%s"]\n' "$tmp/ww.toml" > "$tmp/ww-inc.toml"
mkdir -p "$fx/.cargo"
# config NAME: the fixture's .cargo/config.toml, one of the spellings.
for _c in bare quoted escape hash include include-quoted include-escape include-table include-bom other empty; do
  case $_c in
    bare) cp "$tmp/ww.toml" "$fx/.cargo/config.toml" ;;
    quoted) printf '[build]\n"rustc-workspace-wrapper" = "%s"\n' "$tmp/ww" > "$fx/.cargo/config.toml" ;;
    escape)
      printf 'build."rustc-workspace-\\u0077rapper" = "%s"\n' "$tmp/ww" > "$fx/.cargo/config.toml"
      grep -qF 'build."rustc-workspace-\u0077rapper" = ' "$fx/.cargo/config.toml" || fail "ww-config-escape: the file does not hold the escape"
      ;;
    include-escape)
      printf '"incl\\u0075de" = ["%s"]\n' "$tmp/ww.toml" > "$fx/.cargo/config.toml"
      grep -qF '"incl\u0075de" = ' "$fx/.cargo/config.toml" || fail "ww-config-include-escape: the file does not hold the escape"
      ;;
    hash) printf 'build = { target-dir = "out#1", rustc-workspace-wrapper = "%s" }\n' "$tmp/ww" > "$fx/.cargo/config.toml" ;;
    include) cp "$tmp/ww-inc.toml" "$fx/.cargo/config.toml" ;;
    include-quoted) printf '"include" = ["%s"]\n' "$tmp/ww.toml" > "$fx/.cargo/config.toml" ;;
    include-table) printf '[[include]]\npath = "%s"\n' "$tmp/ww.toml" > "$fx/.cargo/config.toml" ;;
    include-bom) printf '\357\273\277include = ["%s"]\n' "$tmp/ww.toml" > "$fx/.cargo/config.toml" ;;
    other) printf '[term]\nverbose = false\n' > "$fx/.cargo/config.toml" ;;
    empty) : > "$fx/.cargo/config.toml" ;;
  esac
  refused "ww-config-$_c" "$fx/.cargo/config.toml"
done
# Set, the configured wrapper runs from RUSTC_WORKSPACE_WRAPPER; set
# empty, none runs.
cp "$tmp/ww.toml" "$fx/.cargo/config.toml"
: > "$tmp/ww.log"
run ww-config-env 1 NOALIAS_TARGET_DIR="$tmp/ww-target" RUSTC_WORKSPACE_WRAPPER="$tmp/ww"
has ww-config-env "$flagged"
grep -qx noalias-fx "$tmp/ww.log" || fail "ww-config-env: the RUSTC_WORKSPACE_WRAPPER did not run"
: > "$tmp/ww.log"
run ww-config-env-empty 1 NOALIAS_TARGET_DIR="$tmp/ww-target" RUSTC_WORKSPACE_WRAPPER=
has ww-config-env-empty "$flagged"
[ ! -s "$tmp/ww.log" ] || fail "ww-config-env-empty: the configured wrapper ran despite an empty RUSTC_WORKSPACE_WRAPPER"
cp "$tmp/ww-inc.toml" "$fx/.cargo/config.toml"
: > "$tmp/ww.log"
run ww-include-env 1 NOALIAS_TARGET_DIR="$tmp/ww-target" RUSTC_WORKSPACE_WRAPPER="$tmp/ww"
has ww-include-env "$flagged"
grep -qx noalias-fx "$tmp/ww.log" || fail "ww-include-env: the RUSTC_WORKSPACE_WRAPPER did not run"
rm -r "$fx/.cargo"
# The legacy name, a parent directory, CARGO_HOME (both names).
mkdir -p "$fx/.cargo"
cp "$tmp/ww.toml" "$fx/.cargo/config"
refused ww-config-legacy "$fx/.cargo/config"
rm -r "$fx/.cargo"
mkdir -p "$tmp/.cargo"
: > "$tmp/.cargo/config.toml"
refused ww-config-parent "$tmp/.cargo/config.toml"
rm -r "$tmp/.cargo"
# Run through a symlink ($tmp/ww-link to a copy of the fixture in
# $tmp/ww-phys): cargo walks up from the physical directory, so the
# physical parent's configuration, which no logical parent has, is
# refused.
mkdir -p "$tmp/ww-phys/.cargo"
mkdir "$tmp/ww-phys/fixture"
cp -R "$fx/Cargo.toml" "$fx/src" "$tmp/ww-phys/fixture"
cp "$tmp/ww.toml" "$tmp/ww-phys/.cargo/config.toml"
ln -s "$tmp/ww-phys/fixture" "$tmp/ww-link"
refused ww-config-symlink "$(cd "$tmp/ww-phys" && pwd -P)/.cargo/config.toml" RUN_DIR="$tmp/ww-link"
rm -r "$tmp/ww-link" "$tmp/ww-phys"
mkdir -p "$tmp/ch"
cp "$tmp/ww.toml" "$tmp/ch/config.toml"
refused ww-config-home "$tmp/ch/config.toml" CARGO_HOME="$tmp/ch"
mv "$tmp/ch/config.toml" "$tmp/ch/config"
refused ww-config-home-legacy "$tmp/ch/config" CARGO_HOME="$tmp/ch"
mv "$tmp/ch/config" "$tmp/ch/config.toml"
# Cargo drops CARGO_HOME's `..` by name, without resolving it, and takes
# a relative one from the directory it starts in: $tmp/missing/../ch is
# $tmp/ch though $tmp/missing does not exist, and ../ch from the fixture
# is $tmp/ch.
refused ww-config-home-dotdot "$tmp/ch/config.toml" CARGO_HOME="$tmp/missing/../ch"
refused ww-config-home-relative "$tmp/ch/config.toml" CARGO_HOME=../ch
rm -r "$tmp/ch"
# A cargo that joins CARGO_HOME without normalizing it leaves the `..`
# to the system, which takes it after a symlink: $tmp/hl/link/../ch,
# with link to $tmp/hb/c, is then $tmp/hb/ch, which holds the only
# configuration ($tmp/hl/ch, the lexical path, does not exist), so the
# path as given is checked too.
mkdir -p "$tmp/hl" "$tmp/hb/c" "$tmp/hb/ch"
ln -s "$tmp/hb/c" "$tmp/hl/link"
cp "$tmp/ww.toml" "$tmp/hb/ch/config.toml"
refused ww-config-home-dotdot-symlink "$tmp/hl/link/../ch/config.toml" CARGO_HOME="$tmp/hl/link/../ch"
rm -r "$tmp/hl" "$tmp/hb"
# HOME/.cargo when CARGO_HOME is unset.
mkdir -p "$tmp/ww-home/.cargo"
: > "$tmp/ww-home/.cargo/config.toml"
refused ww-config-home-home "$tmp/ww-home/.cargo/config.toml" env -u CARGO_HOME HOME="$tmp/ww-home"
rm -r "$tmp/ww-home"
# With neither CARGO_HOME nor HOME set (or both empty), cargo reads the
# account's home directory from the password database, which noalias.sh
# does not look up, so the run is refused, before any build.
for _c in "nohome:env -u HOME -u CARGO_HOME" "emptyhome:HOME= CARGO_HOME="; do
  _n=ww-config-${_c%%:*}
  : > "$tmp/ww.log"
  rm -rf "$tmp/ww-target"
  # shellcheck disable=SC2086 # the settings are a word list
  run "$_n" 2 ${_c#*:} NOALIAS_TARGET_DIR="$tmp/ww-target"
  grep -qF "noalias.sh: neither CARGO_HOME nor HOME is set (or both are empty), so cargo reads its home configuration from the account's home directory" "$tmp/$_n" \
    || { cat "$tmp/$_n" >&2; fail "$_n: no refusal naming the unset CARGO_HOME and HOME"; }
  [ ! -d "$tmp/ww-target" ] && [ ! -s "$tmp/ww.log" ] || fail "$_n: a build ran despite the refusal"
done
# A configuration file found on the walk up settles the refusal, which
# names it, without looking up the home configuration, also with neither
# CARGO_HOME nor HOME set (not a shell error from an unset HOME).
mkdir -p "$tmp/.cargo"
: > "$tmp/.cargo/config.toml"
refused ww-config-parent-nohome "$tmp/.cargo/config.toml" env -u HOME -u CARGO_HOME
rm -r "$tmp/.cargo"
# A CARGO_HOME, or a HOME when CARGO_HOME is unset, that holds a newline
# (made absolute: a relative one too) is refused, rather than split into
# another path that misses the configuration file in the real one. So is
# a run from a directory whose physical path holds a newline, in the
# middle of a name (with a relative CARGO_HOME, which would hold it too)
# or at the end of the directory's own name, which $(pwd -P) would drop
# and so walk up from $tmp/te, missing the .cargo/config.toml in the
# real directory.
mkdir -p "$tmp/ch${nl}x" "$tmp/hm${nl}x/.cargo" "$fx/ch${nl}x" "$tmp/nd${nl}x/fixture/ch" "$tmp/te${nl}/.cargo" "$tmp/th${nl}/ch"
cp "$tmp/ww.toml" "$tmp/ch${nl}x/config.toml"
cp "$tmp/ww.toml" "$tmp/hm${nl}x/.cargo/config.toml"
cp "$tmp/ww.toml" "$fx/ch${nl}x/config.toml"
cp "$tmp/ww.toml" "$tmp/nd${nl}x/fixture/ch/config.toml"
cp "$tmp/ww.toml" "$tmp/te${nl}/.cargo/config.toml"
cp "$tmp/ww.toml" "$tmp/th${nl}/ch/config.toml"
cp -R "$fx/Cargo.toml" "$fx/src" "$tmp/nd${nl}x/fixture"
cp -R "$fx/Cargo.toml" "$fx/Cargo.lock" "$fx/src" "$tmp/te${nl}"
cp -R "$fx/Cargo.toml" "$fx/Cargo.lock" "$fx/src" "$tmp/th${nl}"
# dir-trailing-home: from a directory whose name ends in a newline, with
# CARGO_HOME=ch and the only configuration at ch/config.toml there (no
# .cargo above), which a CARGO_HOME made absolute against the path with
# its newline dropped ($tmp/th/ch) would miss: the run stays refused.
for _c in cargo-home home relative dir dir-trailing dir-trailing-home; do
  _n=ww-config-newline-$_c
  : > "$tmp/ww.log"
  rm -rf "$tmp/ww-target"
  case $_c in
    cargo-home) _v=CARGO_HOME; run "$_n" 2 CARGO_HOME="$tmp/ch${nl}x" NOALIAS_TARGET_DIR="$tmp/ww-target" ;;
    home) _v=HOME; run "$_n" 2 env -u CARGO_HOME HOME="$tmp/hm${nl}x" NOALIAS_TARGET_DIR="$tmp/ww-target" ;;
    relative) _v=CARGO_HOME; run "$_n" 2 CARGO_HOME="ch${nl}x" NOALIAS_TARGET_DIR="$tmp/ww-target" ;;
    dir) _v=; run "$_n" 2 RUN_DIR="$tmp/nd${nl}x/fixture" CARGO_HOME=ch NOALIAS_TARGET_DIR="$tmp/ww-target" ;;
    dir-trailing) _v=; run "$_n" 2 RUN_DIR="$tmp/te${nl}" NOALIAS_TARGET_DIR="$tmp/ww-target" ;;
    dir-trailing-home) _v=; run "$_n" 2 RUN_DIR="$tmp/th${nl}" CARGO_HOME=ch NOALIAS_TARGET_DIR="$tmp/ww-target" ;;
  esac
  if [ -n "$_v" ]; then
    grep -qF "noalias.sh: $_v, as cargo takes it (from the physical directory when relative), holds a newline, so noalias.sh cannot tell" "$tmp/$_n" \
      || { cat "$tmp/$_n" >&2; fail "$_n: no refusal naming the newline in $_v"; }
  else
    grep -qF "noalias.sh: the physical path of the directory cargo starts in holds a newline, so noalias.sh cannot walk its parents" "$tmp/$_n" \
      || { cat "$tmp/$_n" >&2; fail "$_n: no refusal naming the newline in the directory's path"; }
  fi
  [ ! -d "$tmp/ww-target" ] && [ ! -s "$tmp/ww.log" ] || fail "$_n: a build ran despite the refusal"
done
rm -r "$tmp/ch${nl}x" "$tmp/hm${nl}x" "$fx/ch${nl}x" "$tmp/nd${nl}x" "$tmp/te${nl}/.cargo" "$tmp/th${nl}"
# With RUSTC_WORKSPACE_WRAPPER set, a relative one is taken from that
# directory with its trailing newline kept: $tmp/te<newline>/ww-rel
# runs, not $tmp/te/ww-rel, which logs to ww-decoy.log.
mkdir "$tmp/te"
cp "$tmp/ww" "$tmp/te${nl}/ww-rel"
cat > "$tmp/te/ww-rel" <<EOF2
#!/bin/sh
echo "\$CARGO_PKG_NAME" >> "$tmp/ww-decoy.log"
exec "\$@"
EOF2
chmod +x "$tmp/te/ww-rel"
: > "$tmp/ww.log"
: > "$tmp/ww-decoy.log"
run ww-relative-newline 1 RUN_DIR="$tmp/te${nl}" NOALIAS_TARGET_DIR="$tmp/ww-rel-target" RUSTC_WORKSPACE_WRAPPER=./ww-rel
has ww-relative-newline "$flagged"
grep -qx noalias-fx "$tmp/ww.log" || { cat "$tmp/ww-relative-newline" >&2; fail "ww-relative-newline: the wrapper in the directory cargo starts in did not run"; }
[ ! -s "$tmp/ww-decoy.log" ] || fail "ww-relative-newline: $tmp/te/ww-rel ran in place of the one in the directory whose name ends in a newline"
rm -r "$tmp/te${nl}" "$tmp/te" "$tmp/ww-rel-target" "$tmp/ww-decoy.log"
# CARGO_BUILD_RUSTC_WORKSPACE_WRAPPER, and a --config of any kind.
refused ww-config-var CARGO_BUILD_RUSTC_WORKSPACE_WRAPPER CARGO_BUILD_RUSTC_WORKSPACE_WRAPPER="$tmp/ww"
refused ww-config-flag "a --config in the cargo flags of build default" \
  NOALIAS_CARGO_FLAGS="--config build.rustc-workspace-wrapper=\"$tmp/ww\""
refused ww-config-flag-quoted "a --config in the cargo flags of build default" \
  NOALIAS_CARGO_FLAGS="--config build.\"rustc-workspace-wrapper\"=\"$tmp/ww\""
refused ww-include-flag "a --config in the cargo flags of build default" \
  NOALIAS_CARGO_FLAGS="--config include=[\"$tmp/ww.toml\"]"
refused ww-include-flag-quoted "a --config in the cargo flags of build default" \
  NOALIAS_CARGO_FLAGS="--config \"include\"=[\"$tmp/ww.toml\"]"
refused ww-config-flag-other "a --config in the cargo flags of build default" \
  NOALIAS_CARGO_FLAGS="--config term.verbose=false"
refused ww-config-file "a --config in the cargo flags of build default" NOALIAS_CARGO_FLAGS="--config $tmp/ww.toml"
cp "$tmp/ww.toml" "$fx/ww-rel.toml"
refused ww-config-file-eq "a --config in the cargo flags of build b" NOALIAS_BUILDS=b NOALIAS_FLAGS_b="--config=ww-rel.toml"
rm "$fx/ww-rel.toml"
echo "ok with RUSTC_WORKSPACE_WRAPPER unset, a cargo configuration that could set a workspace wrapper (a configuration file here or a parent, also of the physical path through a symlink, or in CARGO_HOME (its .. dropped by name, or taken as given through a symlink, a relative one from the directory cargo starts in) or HOME/.cargo, either file name, whatever it holds; neither CARGO_HOME nor HOME set, unless a file found above settles it; a CARGO_HOME or HOME that holds a newline, or a directory whose physical path does, at the end of its name too; CARGO_BUILD_RUSTC_WORKSPACE_WRAPPER; any --config) is refused, and the wrapper runs from RUSTC_WORKSPACE_WRAPPER (none when it is empty)"

# An rlib alone: cargo names the IR noalias_fx-HASH.ll.
lib no
manifest '"rlib"'
run rlib 1
has rlib "$flagged"
ir "$fx/target/noalias-default/release" 'noalias_fx-*.ll' \
  || fail "rlib: no noalias_fx-HASH.ll, so the case tested nothing"
run rlib-again 1
has rlib-again "$flagged"
echo "ok a library that builds an rlib only (CRATE-HASH.ll), and its rerun"
manifest '"rlib", "cdylib"'

# A build script that writes CRATE.ll, with a noalias &mut self, in its
# OUT_DIR (from cargo 1.100 on, release/build/PACKAGE/HASH/out, as the
# library's outputs are): with the type pinned, the run passes, so that
# file is not scanned, and the file is still there after a rerun, so it
# is not deleted either (cargo, which takes the build script's run as
# fresh, would not write it again).
lib yes
cat > "$fx/build.rs" <<'EOF'
fn main() {
    let out = std::env::var("OUT_DIR").unwrap();
    std::fs::write(
        format!("{out}/noalias_fx.ll"),
        "; written by the fixture's build script\ndefine void @_RNvMNtCsabc_10noalias_fx4heapNtB2_4Heap4push(ptr noalias noundef align 8 %self) {\n",
    )
    .unwrap();
}
EOF
run build-script 0
has build-script "$clean"
run build-script-again 0
has build-script-again "$clean"
# Only the out directories' files are read (the old layout's
# build/PACKAGE-HASH/out and cargo 1.100's build/PACKAGE/HASH/out): the
# build script's binary, which holds the string too, must not count.
cat "$fx/target/noalias-default"/release/build/*/out/noalias_fx.ll "$fx/target/noalias-default"/release/build/*/*/out/noalias_fx.ll 2> /dev/null \
  | grep -qF "written by the fixture's build script" \
  || fail "build-script: the build script's noalias_fx.ll in its OUT_DIR is gone"
rm "$fx/build.rs"
lib no
echo "ok a build script's CRATE.ll in its OUT_DIR is neither scanned nor deleted"

run other-type 1 NOALIAS_TYPE=heap::Arena
grep -q '^default: FAIL no Arena method with a self parameter' "$tmp/other-type" \
  || { cat "$tmp/other-type" >&2; fail "other-type: no failure naming Arena"; }
echo "ok a type the crate does not have fails"

run wrong-crate 1 NOALIAS_CRATE=other
grep -q '^default: no LLVM IR for other' "$tmp/wrong-crate" \
  || { cat "$tmp/wrong-crate" >&2; fail "wrong-crate: no line naming the missing IR"; }
echo "ok a crate name that is not the library's fails"

lib no ro
run ro-only 1
grep -q '^default: FAIL no Heap method with a &mut self' "$tmp/ro-only" \
  || { cat "$tmp/ro-only" >&2; fail "ro-only: no failure for a type with only &self"; }
echo "ok a type with only &self methods fails"

# A type at the crate root, its impl at the root and in a module, and a
# pinned type of the same name in a module, whose &mut self would be a
# witness if it were taken for the root's.
cat > "$fx/src/lib.rs" <<'EOF'
pub struct Heap {
    pub slots: [u64; 8],
    pub n: usize,
}
impl Heap {
    #[inline(never)]
    pub fn push(&mut self, x: u64) {
        self.slots[self.n % 8] = x;
        self.n += 1;
    }
}
pub mod more {
    impl crate::Heap {
        #[inline(never)]
        pub fn pop(&mut self) -> u64 {
            self.n -= 1;
            self.slots[self.n % 8]
        }
    }
    pub struct Heap {
        pub n: usize,
        pub _pin: core::marker::PhantomPinned,
    }
    impl Heap {
        #[inline(never)]
        pub fn bump(&mut self) {
            self.n += 1;
        }
    }
}

#[no_mangle]
pub extern "C" fn noalias_fx(x: u64) -> u64 {
    let mut h = Heap { slots: [0; 8], n: 0 };
    h.push(x);
    let mut o = more::Heap { n: 0, _pin: core::marker::PhantomPinned };
    o.bump();
    h.pop() + o.n as u64
}
EOF
run root 1 NOALIAS_TYPE=Heap
has root "default: FAIL 2 of 2 Heap methods take a noalias &mut self:"
run root-more 0 NOALIAS_TYPE=more::Heap
has root-more "default: ok, 1 Heap methods take self, no &mut self is noalias"
echo "ok a type at the crate root, with impls at the root and in a module, and another of its name in a module"
echo PASS
