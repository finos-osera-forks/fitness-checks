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
# undici 5.29.0: one file of two has a licence line, the other has no header
mkdir -p test/cookie
echo '// MIT License' > test/cookie/cookies.js
echo 'require("x")' > test/cookie/global-headers.js
# struts 2.3.37: the header of the neighbours carries a version control keyword
mkdir -p src/keyword
# shellcheck disable=SC2016 # the keyword is written as it is
printf '/*\n * $Id$\n *\n * %s\n */\n' "$apache" > src/keyword/Action.java
# struts 2.3.37: the keyword as Subversion wrote it (154 files there)
mkdir -p src/svn
# shellcheck disable=SC2016 # the keyword is written as it is
printf '/*\n * $Id: DefaultActionSupport.java 651946 2008-04-27 13:41:38Z apetrelli $\n *\n * %s\n */\n' "$apache" > src/svn/Action.java
# a licence name split over two lines, as the Mozilla Public License header has it
mkdir -p src/mpl
for name in A B; do
  printf '/* This Source Code Form is subject to the terms of the Mozilla Public\n * License, v. 2.0. */\nclass %s {}\n' "$name" > "src/mpl/$name.java"
done
# bc-java 1.69: one file of four has a copyright line, the others have no header
mkdir -p test/pkcs
echo '// Copyright (c) 2005 The Legion Of The Bouncy Castle' > test/pkcs/Setup.java
for name in A B C; do
  echo "class $name {}" > "test/pkcs/$name.java"
done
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

# a version control keyword is not licence text (struts 2.3.37.1 counter 00004)
echo "/* $apache */" > src/keyword/Other.java
release src/keyword/Other.java pass 'against src/keyword/Action.java'
# no header where half or more of the files of the directory have none (bc-java 1.69.1 counter 00021, undici 5.29.1 counter 00006)
echo 'class New {}' > test/pkcs/New.java
release test/pkcs/New.java 'not applicable' '4; without a header: 3'
echo 'require("y")' > test/cookie/validate.js
release test/cookie/validate.js 'not applicable' '2; without a header: 1'
# a comment the check does not read as a licence is not "no header": never excused by the files without one
echo '/* Proprietary and confidential. Do not distribute. */' > test/cookie/secret.js
release test/cookie/secret.js fail 'a leading comment without licence or copyright words'
# a licence no local file has still fails there
echo "$mit" > test/pkcs/Mit.java
release test/pkcs/Mit.java fail 'different'
# only a real keyword is left out: words between $Id and $ are compared
# shellcheck disable=SC2016 # the keyword is written as it is
printf '/*\n * $Id: NOT under the Apache License. Proprietary $\n *\n * %s\n */\n' "$apache" > src/keyword/Hidden.java
release src/keyword/Hidden.java fail 'different headers: 1'
echo "/* $apache */" > src/svn/Other.java
release src/svn/Other.java pass 'against src/svn/Action.java'
# the header removed where the neighbours have a licence the earlier word list did not know
echo 'class N {}' > src/mpl/N.java
release src/mpl/N.java fail 'no leading comment'
# SRC-003 0.1.0: the licence text without the copyright line of the neighbours fails (the default of the 0.2.0 draft is not applied)
echo "/* $apache */" > "$file"
release "$file" fail 'different'

echo "SRC-003 e2e: $n cases as expected"
