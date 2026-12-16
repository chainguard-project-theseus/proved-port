#!/bin/sh
# kit/shellcheck.sh: lint every kit/*.sh file git tracks (the shellcheck
# check), so a new kit script is covered as soon as it is added. Run it
# from the repository root.
# Wolfi does not package the linter, so this fetches the pinned upstream
# release and checks its SHA-256 (the digests GitHub publishes for the
# release assets) before running it, as challoc's ci/shellcheck.sh does.
# The two pins move separately and nothing cross-checks them. To confirm
# a sum, compare it with the `digest` field the GitHub releases API
# (repos/koalaman/shellcheck/releases/tags/$version) returns for the
# asset shellcheck-$version.linux.<machine>.tar.xz, or hash that tarball.
set -eu
version=v0.12.0
case $(uname -m) in
  x86_64) sum=28827970d4166f58329182a0593f506ea54b40e34f18414ff43392baff9dc754 ;;
  aarch64) sum=ce1d8583a588c1065afc6808ee2d80746d463228323281e625300b3c5df35491 ;;
  *) echo "unsupported machine $(uname -m)" >&2; exit 1 ;;
esac
dir=$(mktemp -d)
trap 'rm -rf "$dir"' EXIT
tarball=$dir/shellcheck.tar.xz
curl -sSfL -o "$tarball" \
  "https://github.com/koalaman/shellcheck/releases/download/$version/shellcheck-$version.linux.$(uname -m).tar.xz"
echo "$sum  $tarball" | sha256sum -c -
tar -xJf "$tarball" -C "$dir"
"$dir/shellcheck-$version/shellcheck" --version
# A command substitution, not a pipe, so a git failure stops the script.
files=$(git -c safe.directory='*' ls-files -- 'kit/*.sh' ':!kit/templates/*')
test -n "$files"
# The paths have no spaces; split them into arguments.
# shellcheck disable=SC2086
"$dir/shellcheck-$version/shellcheck" $files
# The templates' scripts run from kit/templates, as a port runs them from
# its root, so that their `# shellcheck source=ci/lib.sh` lines resolve.
templates=$(git -c safe.directory='*' -C kit/templates ls-files -- '*.sh')
if [ -n "$templates" ]; then
  # shellcheck disable=SC2086
  (cd kit/templates && "$dir/shellcheck-$version/shellcheck" $templates)
fi
