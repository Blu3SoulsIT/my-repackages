# Pins a VerseMFD release in pkgs/verse-mfd/sources.json.
# Wrapped by writeShellApplication in verse-mfd.nix, which adds the shebang,
# strict mode and dependencies. Run it from inside the repo.

# The script itself runs from the read-only store, so find the checkout.
root=$(git rev-parse --show-toplevel)
dir="$root/pkgs/verse-mfd"
if [ ! -d "$dir" ]; then
  echo "error: $dir not found; run this from inside the packages repo" >&2
  exit 1
fi
out="$dir/sources.json"

api="https://gitlab.com/api/v4/projects/verseguide%2FVerseMFD/releases"

if [ $# -gt 0 ]; then
  release=$(curl -fsSL "$api/v${1#v}")
else
  release=$(curl -fsSL "$api/permalink/latest")
fi

version=$(jq -er '.tag_name | ltrimstr("v")' <<<"$release")

# Prints "<file name><tab><url>" for the first asset whose name matches $1.
asset() {
  jq -r --arg re "$1" \
    'first(.assets.links[] | select(.name | test($re))) | "\(.name)\t\(.direct_asset_url // .url)"' \
    <<<"$release"
}

IFS=$'\t' read -r name url < <(asset 'x86_64\.AppImage$') || true
if [ -z "${url:-}" ]; then
  echo "error: release $version has no x86_64 AppImage" >&2
  exit 1
fi
if [[ "$url" != *"$version"* ]]; then
  echo "warning: $url has no version in it; its contents may change later" >&2
fi

prefetch=$(nix --extra-experimental-features nix-command \
  store prefetch-file --json --hash-type sha256 \
  --name "versemfd-$version-x86_64.AppImage" "$url")
hash=$(jq -er .hash <<<"$prefetch")
path=$(jq -er .storePath <<<"$prefetch")

# Check the download against upstream's own checksum list.
IFS=$'\t' read -r _ sumsUrl < <(asset '^SHA256SUMS') || true
if [ -n "${sumsUrl:-}" ]; then
  expected=$(curl -fsSL "$sumsUrl" | awk -v n="$name" '{ f = $2; sub(/^\*/, "", f); if (f == n) print tolower($1) }')
  actual=$(sha256sum "$path" | cut -d' ' -f1)
  if [ -z "$expected" ]; then
    echo "warning: $name isn't listed in SHA256SUMS" >&2
  elif [ "$expected" != "$actual" ]; then
    echo "error: checksum mismatch for $name (expected $expected, got $actual)" >&2
    exit 1
  fi
else
  echo "warning: release $version has no SHA256SUMS to check against" >&2
fi

jq -n --arg version "$version" --arg url "$url" --arg hash "$hash" \
  '{ $version, $url, $hash }' >"$out"
echo "pinned VerseMFD $version"