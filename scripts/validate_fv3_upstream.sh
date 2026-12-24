#!/usr/bin/env bash
# Verify the immutable SRW release baseline and its external dependency pins.
set -euo pipefail

SRW_REPO_URL="${SRW_REPO_URL:-https://github.com/ufs-community/ufs-srweather-app.git}"
SRW_TAG="${SRW_TAG:-ufs-srw-v3.0.0}"
EXPECTED_TAG_COMMIT="2703eae"
EXPECTED_UFS_UTILS="0efd4ee"
EXPECTED_UPP="ce5f3b1"
EXPECTED_NEXUS="e153072"
EXPECTED_AQM_UTILS="e236acd"

workdir="${1:-$(mktemp -d)}"
mkdir -p "$workdir"
trap '[[ -n "${KEEP_WORKDIR:-}" ]] || rm -rf "$workdir"' EXIT

echo "Fetching SRW release metadata: $SRW_TAG"
git -C "$workdir" init -q
git -C "$workdir" remote add origin "$SRW_REPO_URL"
git -C "$workdir" fetch --depth 1 origin "refs/tags/$SRW_TAG:refs/tags/$SRW_TAG"
actual_commit=$(git -C "$workdir" rev-parse "$SRW_TAG^{commit}")
[[ "$actual_commit" == "$EXPECTED_TAG_COMMIT"* ]] || {
  echo "Unexpected SRW tag commit: $actual_commit (expected $EXPECTED_TAG_COMMIT*)" >&2
  exit 1
}

git -C "$workdir" show "$SRW_TAG:Externals.cfg" > "$workdir/Externals.cfg"
check_pin() {
  local section="$1" expected="$2"
  awk -v section="[$section]" '
    $0 == section { active=1; next }
    /^\[/ { active=0 }
    active && /^hash[[:space:]]*=/ { sub(/^[^=]*=[[:space:]]*/, ""); print; exit }
  ' "$workdir/Externals.cfg" | grep -Fxq "$expected" || {
    echo "External pin mismatch: $section expected $expected" >&2
    exit 1
  }
}
check_pin ufs_utils "$EXPECTED_UFS_UTILS"
check_pin UPP "$EXPECTED_UPP"
check_pin arl_nexus "$EXPECTED_NEXUS"
check_pin aqm-utils "$EXPECTED_AQM_UTILS"

grep -A8 '^\[ufs-weather-model\]' "$workdir/Externals.cfg" |
  grep -Fxq 'branch = release/public-v3.0.0' || {
    echo "Unexpected ufs-weather-model release branch" >&2
    exit 1
  }

echo "PASS: SRW $SRW_TAG ($actual_commit) and all recorded external pins match."
