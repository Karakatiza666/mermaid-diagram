#!/usr/bin/env bash
# Bundle package/ as a Roc package for a release:
#   scripts/release.sh VERSION [OUT_DIR]   (OUT_DIR default: dist/VERSION)
# Writes OUT_DIR/<hash>.tar.zst, urls.txt and SHA256SUMS. The bundle holds the modules,
# package.toml, LICENSE, NOTICE and licenses/. The hash is the name that `roc bundle` gives the
# archive, and Roc checks it on download. Upload the .tar.zst to the release VERSION; its URL is
#   https://github.com/Karakatiza666/mermaid-diagram/releases/download/VERSION/<hash>.tar.zst
# When README.md names a URL of this VERSION, its hash must be that of the bundle.
# At the end, the bundle is served from 127.0.0.1 into an empty Roc cache, and a package that
# names it by that URL must draw a pie and a flowchart. Roc downloads the roc-graph-layout
# package then, so this needs the network.
# ROC: the roc binary (default: roc on PATH). A release needs a clean tree (RELEASE_ALLOW_DIRTY=1
# for a local experiment only).
set -euo pipefail
cd "$(dirname "$0")/.."
die() { echo "release.sh: $*" >&2; exit 1; }
version=${1:-}
[[ $version =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || die "usage: scripts/release.sh MAJOR.MINOR.PATCH [OUT_DIR]"
out=${2:-dist/$version}
roc=${ROC:-$(command -v roc || true)}
[ -n "$roc" ] && [ -x "$roc" ] || die "no roc (set ROC)"
roc=$(cd "$(dirname "$roc")" && pwd)/$(basename "$roc")
if [ -n "$(git status --porcelain --untracked-files=no)" ] || [ -n "$(git status --porcelain -- package licenses LICENSE NOTICE)" ]; then
  [ "${RELEASE_ALLOW_DIRTY:-}" = 1 ] || die "the tree is dirty"
  echo "release.sh: WARNING: dirty tree (RELEASE_ALLOW_DIRTY=1, never a published release)" >&2
fi
pin=$(sed -n 's/^[[:space:]]*roc: "\(nightly-[^"]*\)",$/\1/p' package/main.roc)
[ -n "$pin" ] || die "package/main.roc pins no roc nightly"
[ "$pin" = "$(cat .roc-version)" ] || die "package/main.roc and .roc-version pin different nightlies"
case $("$roc" version) in *"$pin"*) ;; *) die "$roc is not $pin, the pin of package/main.roc" ;; esac

work=$(mktemp -d "${TMPDIR:-/tmp}/mermaid-diagram-release.XXXXXX")
serve_pid=
trap '[ -z "$serve_pid" ] || kill "$serve_pid" 2>/dev/null || true; rm -rf "$work"' EXIT
stage=$work/stage
mkdir -p "$stage/licenses" "$work/bundle" "$work/out"
cp package/*.roc package/package.toml LICENSE NOTICE "$stage/"
cp licenses/*.txt "$stage/licenses/"
# The tests are not part of the bundle: tests/ is outside package/. main.roc goes first.
files=()
while IFS= read -r f; do files+=("$f"); done < <(cd "$stage" && find . -type f ! -path ./main.roc | sed 's#^\./##' | LC_ALL=C sort)
(cd "$stage" && HOME="$work/home" XDG_CACHE_HOME="$work/home/.cache" "$roc" bundle --output-dir "$work/bundle" --compression 19 main.roc "${files[@]}") >&2
got=("$work"/bundle/*.tar.zst)
[ ${#got[@]} -eq 1 ] && [ -f "${got[0]}" ] || die "roc bundle made no single archive"
file=$(basename "${got[0]}")
mv "${got[0]}" "$work/out/$file"
base=https://github.com/Karakatiza666/mermaid-diagram/releases/download/$version
url=$base/$file
other=$(grep -oE "$base/[A-Za-z0-9]+\.tar\.zst" README.md | grep -vxF "$url" || true)
[ -z "$other" ] || die "README.md names another bundle of $version than $url"

# The check: an empty Roc cache downloads the bundle from a local server and draws with it.
python3 -I -c '
import functools, http.server, os, sys
handler = functools.partial(http.server.SimpleHTTPRequestHandler, directory=sys.argv[1])
server = http.server.ThreadingHTTPServer(("127.0.0.1", 0), handler)
with open(sys.argv[2] + ".new", "w") as f:
    f.write(str(server.server_port))
os.rename(sys.argv[2] + ".new", sys.argv[2])
server.serve_forever()
' "$work/out" "$work/port" >"$work/server.log" 2>&1 &
serve_pid=$!
for _ in $(seq 100); do [ -f "$work/port" ] && break; sleep 0.1; done
[ -f "$work/port" ] || die "the local server did not start"
mkdir -p "$work/check" "$work/check-home"
printf 'package\n\t[Use]\n\t{\n\t\tmermaid_diagram: "http://127.0.0.1:%s/%s",\n\t}\n' "$(cat "$work/port")" "$file" >"$work/check/main.roc"
cat >"$work/check/Use.roc" <<'ROC'
import mermaid_diagram.Diagram

Use :: [].{}

draws : Str, Str -> Bool
draws = |source, label|
	match Diagram.svg(source) {
		Ok(svg) => svg.starts_with("<svg ") and svg.contains(">${label}</text>")
		Err(_) => Bool.False
	}

expect draws("pie\n \"Cats\" : 3\n \"Dogs\" : 5\n", "Cats")

expect draws("flowchart LR\n A[Start] --> B[End]\n", "Start")
ROC
log=$(HOME="$work/check-home" XDG_CACHE_HOME="$work/check-home/.cache" "$roc" test "$work/check/main.roc" 2>&1) || { printf '%s\n' "$log" >&2; die "roc test of a package on the bundle failed"; }
printf '%s\n' "$log" >&2
kill "$serve_pid" 2>/dev/null || true
wait "$serve_pid" 2>/dev/null || true
serve_pid=

echo "mermaid-diagram $file" >"$work/out/urls.txt"
(cd "$work/out" && sha256sum "$file" urls.txt >SHA256SUMS)
mkdir -p "$(dirname "$out")"
rm -rf "$out"
mv "$work/out" "$out"
echo "$out/$file"
echo "$url"
