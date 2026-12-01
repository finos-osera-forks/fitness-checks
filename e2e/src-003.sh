#!/usr/bin/env bash
# SPDX-License-Identifier: Apache-2.0
set -euo pipefail

GITHUB_ACTION_PATH="$(cd "$(dirname "$0")/../.github/actions/src-003-req-001" && pwd)"
export GITHUB_ACTION_PATH
check="$(yq -r '.runs.steps[0].run' "$GITHUB_ACTION_PATH/action.yml")"
tmp="$(mktemp -d "${TMPDIR:-/tmp}/src-003.XXXXXXXX")"
trap 'rm -rf "$tmp"' EXIT
cd "$tmp"
export GIT_CONFIG_GLOBAL=/dev/null
git init -q
git config user.name SRC-003
git config user.email src-003@example.org
export OSERA_REPOSITORY=test/src-003 OSERA_PACK_FILE="$PWD/pack.json"
echo '{"standards":{"included_standards":[{"id":"SRC-003","version":"0.1.0","checks":["SRC-003.CHECK-001"]}],"observe_standards":[]}}' > pack.json

mkdir -p src/http/other test/dtd
apache='Licensed under the Apache License, Version 2.0'
echo "/* Copyright 2002-2016 SpringSource. $apache */" > src/http/AuthenticationEntryPoint.java
echo "/* Copyright 2002-2016 the original authors. $apache */" > src/http/DefaultRedirectStrategy.java
mit='/* SPDX-License-Identifier: MIT */'
echo "$mit" > src/http/other/Example.java
echo "$mit" > src/http/Example.kt
echo '<!-- Keep this declaration in sync with the test. -->' > test/dtd/sample.dtd
git add src test
git commit -qm baseline
base=v1.0.0+patch.baseline
git tag "$base"

n=0
release() {
  local file="$1" expected="$2" evidence="$3"
  git add "$file"
  git commit -qm "$expected: $file"
  n=$((n + 1))
  export OSERA_TAG="v1.0.0+osera-patch.$n"
  git tag "$OSERA_TAG"
  export OSERA_RESULTS_DIR="$tmp/results/$n"
  if bash -c "$check"; then test "$expected" != fail; else test "$expected" = fail; fi
  jq -e --arg result "$expected" --arg evidence "$evidence" \
    '.result == $result and any(.evidence[]; ((.context // "") + ": " + (.value // "")) | contains($evidence))' \
    "$OSERA_RESULTS_DIR/SRC-003.REQ-001.json" >/dev/null
  git switch -q --detach "$base"
}

file=src/http/FormPostRedirectStrategy.java
cp src/http/DefaultRedirectStrategy.java "$file"
release "$file" pass "against src/http/DefaultRedirectStrategy.java"
sed 's/2002-2016/2004-present/' src/http/DefaultRedirectStrategy.java > "$file"
release "$file" pass "against src/http/DefaultRedirectStrategy.java"
echo '<!ELEMENT defaults EMPTY>' > test/dtd/defaults.dtd
release test/dtd/defaults.dtd 'not applicable' 'no same-type file has a leading licence or copyright notice'
echo 'class FormPostRedirectStrategy {}' > "$file"
release "$file" fail 'different'
echo "$mit" > "$file"
release "$file" fail 'different'
