#!/usr/bin/env bash
set -euo pipefail
script=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)/fetch-ci-interop.sh
tmp=$(mktemp -d)
trap 'rm -rf -- "$tmp"' EXIT
cd "$tmp"
mkdir bin
printf 'synthetic interop test data\n' > fixture.txt
zip -q fixture.zip fixture.txt
export FIXTURE_DIR="$tmp"
export CI_INTEROP_ARCHIVE_URL=https://example.invalid/fixture.zip
export CI_INTEROP_ARCHIVE_SHA256
CI_INTEROP_ARCHIVE_SHA256=$(sha256sum fixture.zip | cut -d' ' -f1)
cat > bin/curl <<'MOCK'
#!/usr/bin/env bash
set -euo pipefail
[[ $1 == -q ]]
: > "$FIXTURE_DIR/fetched"
proto= redirect= out= auth=
while (($#)); do
  case $1 in
    --proto) proto=$2; shift ;;
    --proto-redir) redirect=$2; shift ;;
    --output) out=$2; shift ;;
    --header) auth=$2; shift ;;
  esac
  shift
done
[[ $proto == '=https' && $redirect == '=https' && -n $out ]]
[[ $auth == "${EXPECT_HEADER:-}" ]]
cp "$FIXTURE_DIR/fixture.zip" "$out"
MOCK
chmod +x bin/curl
export PATH="$tmp/bin:$PATH"
unset CI_INTEROP_TOKEN EXPECT_HEADER
bash "$script"
cmp fixture.txt .deps/interop/fixture.txt
echo 'PASS exact digest, no token'
rm -r .deps
CI_INTEROP_TOKEN=fixture-token EXPECT_HEADER='Authorization: Bearer fixture-token' bash "$script"
cmp fixture.txt .deps/interop/fixture.txt
echo 'PASS exact digest, optional token'
rm -r .deps
rm fetched
reject() {
  local name=$1; shift
  if env "$@" bash "$script" >log 2>&1 || [[ -e .deps ]]; then
    echo "FAIL $name" >&2
    exit 1
  fi
  echo "PASS $name"
}
reject 'HTTP rejected before network' CI_INTEROP_ARCHIVE_URL=http://example.invalid/fixture.zip
[[ ! -e fetched ]]
reject 'missing checksum rejected before network' CI_INTEROP_ARCHIVE_SHA256=
[[ ! -e fetched ]]
reject 'bad checksum format rejected before network' CI_INTEROP_ARCHIVE_SHA256=not-a-digest
[[ ! -e fetched ]]
reject 'wrong checksum rejected before extraction' "CI_INTEROP_ARCHIVE_SHA256=$(printf '%064d' 0)"
[[ -e fetched ]]
grep -q 'SHA-256 mismatch' log
