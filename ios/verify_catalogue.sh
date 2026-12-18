#!/bin/sh
set -eu

here=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
checksum_file="$here/catalogue.sha256"
database="$here/Phony/Phony/Resources/phony_catalogue.sqlite"

fail() {
    printf 'error: %s Run `uv run phony-data sqlite --install` from the repository root.\n' "$1" >&2
    exit 1
}

[ -f "$checksum_file" ] || fail "ios/catalogue.sha256 is missing."
expected=""
read -r expected _ < "$checksum_file" || [ -n "$expected" ] || fail "ios/catalogue.sha256 is empty."
case "$expected" in
    *[!0-9a-f]*) fail "ios/catalogue.sha256 does not start with a SHA-256 digest." ;;
esac
[ "${#expected}" -eq 64 ] || fail "ios/catalogue.sha256 does not start with a SHA-256 digest."
[ -f "$database" ] || fail "The catalogue database ios/Phony/Phony/Resources/phony_catalogue.sqlite is missing."
actual=$(shasum -a 256 "$database")
actual=${actual%% *}
[ "$actual" = "$expected" ] || fail "ios/Phony/Phony/Resources/phony_catalogue.sqlite does not match ios/catalogue.sha256 (expected $expected, found $actual)."
printf 'Catalogue checked: %s\n' "$expected"
