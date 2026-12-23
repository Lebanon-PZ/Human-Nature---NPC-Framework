#!/bin/bash
# Human Nature: one mutation check. Proves a harness test catches a mistake.
#   tools/mutate.sh NAME FILE 'old text' 'new text' [test file]
# FILE is under Contents/mods/HumanNature/common/media/lua (e.g. shared/HumanNature/HN_Gun.lua).
# 'old text' must occur exactly once in it. The test file defaults to tests/test_bootstrap1.lua.
# It copies the mod's media folder to a temp folder, makes the one change there, runs the
# harness against the copy (the tests read HN_LUA), prints "NAME: n passed, m failed | the
# first failures", and removes the copy. The real files are never touched.
# A mutation that prints "0 failed" was NOT caught: the test needs to be stronger.
# Several can run at once: put each in ( ... ) & and end with wait.
NAME="$1"; FILE="$2"; OLD="$3"; NEW="$4"; TEST="${5:-tests/test_bootstrap1.lua}"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
M="$(mktemp -d)/mut_$NAME"
mkdir -p "$M"; cp -r "$ROOT/Contents/mods/HumanNature/common/media" "$M/media"
OLD="$OLD" NEW="$NEW" python - "$M/media/lua/$FILE" <<'PY'
import sys, os
p = sys.argv[1]
s = open(p, encoding='utf-8', newline='').read()
old, new = os.environ['OLD'], os.environ['NEW']
c = s.replace('\r\n', '\n').count(old)
if c != 1:
    print('MUTATION NOT APPLIED: found', c); sys.exit(1)
crlf = '\r\n' in s
s = s.replace('\r\n', '\n').replace(old, new)
if crlf: s = s.replace('\n', '\r\n')
open(p, 'w', encoding='utf-8', newline='').write(s)
PY
if [ $? -ne 0 ]; then echo "$NAME: NOT APPLIED"; rm -rf "$(dirname "$M")"; exit 0; fi
cd "$ROOT"
OUT=$(HN_LUA="$(cygpath -m "$M/media/lua")" PZ_SKILL="${PZ_SKILL:-C:/Users/josep/.claude/skills/pz}" /c/lua51/lua5.1 "$TEST" 2>&1)
echo "$NAME: $(echo "$OUT" | grep -E "passed, [0-9]+ failed" | tail -1) | $(echo "$OUT" | grep "^  FAIL" | head -2 | cut -c1-160 | tr '\n' ';')"
rm -rf "$(dirname "$M")"
