#!/usr/bin/env bash
# The optional trusted build must verify its private archive before extraction.
set -euo pipefail

url=${CI_INTEROP_ARCHIVE_URL:-}
sha=${CI_INTEROP_ARCHIVE_SHA256:-}
case "$url" in
  https://?*) ;;
  *) echo 'CI_INTEROP_ARCHIVE_URL must use HTTPS.' >&2; exit 1 ;;
esac
if [[ ! $sha =~ ^[0-9A-Fa-f]{64}$ ]]; then
  echo 'CI_INTEROP_ARCHIVE_SHA256 must contain exactly 64 hexadecimal digits.' >&2
  exit 1
fi

tmp=$(mktemp -d)
trap 'rm -rf -- "$tmp"' EXIT
curl_args=(--fail --silent --show-error --location --proto '=https' --proto-redir '=https'
           --max-redirs 3 --connect-timeout 15 --max-time 240)
if [[ -n ${CI_INTEROP_TOKEN:-} ]]; then
  curl_args+=(--header "Authorization: Bearer $CI_INTEROP_TOKEN")
fi
curl -q "${curl_args[@]}" --output "$tmp/interop.zip" -- "$url"
printf '%s  %s\n' "${sha,,}" "$tmp/interop.zip" | sha256sum --check --status || {
  echo 'CI interop archive SHA-256 mismatch.' >&2
  exit 1
}
mkdir -p .deps/interop
unzip -q "$tmp/interop.zip" -d .deps/interop
