#!/bin/bash
# Human Nature: run test-window buttons in the game with nobody at the keyboard.
#   tools/autotest.sh "god:on invisible:on do:spawn wait:8 combat gun quit" [seconds to wait, default 900]
# The steps are the ones HN_Auto.lua reads (its header lists them). This script:
#   1. makes a test-only copy of the save last played, once (Saves/Sandbox/HN_AutoTest),
#      so the tests never wound or kill the character in a save that is played;
#   2. leaves the order where the mod reads it;
#   3. if the game is not open, opens it into the test save (test-game.bat), and puts
#      the "last save played" note back as it was afterwards;
#   4. clicks once in the game window when the loading screen waits for "Click to
#      start" (tools/click-game.ps1: only when the game is the window in front);
#   5. waits for the answers, then prints them with every error the game logged
#      against Human Nature in this session.
# If the game is already open this script stops and touches nothing: it may be open
# because someone is playing, and an order left lying would run in their world the next
# time it is reloaded (it nearly did, 2026-12-24). To use an open game on purpose, one
# this script opened and a "quit" step did not close: HN_USE_OPEN=1 tools/autotest.sh "...".
set -u
STEPS="${1:?the steps, in quotes}"
# (v0.2.97) the people a run makes are taken out of the test save before it closes, or they
# pile up from run to run (38 by 2026-12-23)
case "$STEPS" in *" quit") STEPS="${STEPS% quit} do:removeAll quit";; esac
WAIT="${2:-900}"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
Z="$(cygpath "$USERPROFILE")/Zomboid"
S="$Z/mod_storage/humannature"
OUT="$S/HumanNature_auto_out.txt"
SAVE=HN_AutoTest
MODE=Sandbox
ID=$(date +%s)
mkdir -p "$S"

running() { tasklist //fi "imagename eq ProjectZomboid64.exe" //nh 2>/dev/null | grep -qi ProjectZomboid64; }

# (v0.2.102) one run at a time, to the very end of its clearing up: two that overlapped lost
# the "last save played" note (2026-12-23), and could have put a test into a played save
LOCK="$S/autotest.pid"
if [ -f "$LOCK" ] && kill -0 "$(cat "$LOCK")" 2>/dev/null; then
    echo "autotest: another run is not finished yet (its game may still be closing). Try again in a moment"
    exit 2
fi
echo $$ > "$LOCK"
trap 'rm -f "$LOCK"' EXIT

LAUNCHED=0
if running && [ "${HN_USE_OPEN:-0}" != 1 ]; then
    echo "autotest: Zomboid is already open. Not touching it: close it first (or HN_USE_OPEN=1 to use it as it is)"
    exit 2
fi
if ! running; then
    if [ ! -d "$Z/Saves/$MODE/$SAVE" ]; then
        SRC="$(sed -n '1p' "$Z/latestSave.ini" | tr -d '\r')"
        SRCMODE="$(sed -n '2p' "$Z/latestSave.ini" | tr -d '\r')"
        if [ -z "$SRC" ] || [ ! -d "$Z/Saves/$SRCMODE/$SRC" ]; then echo "autotest: no save to copy (latestSave.ini names none)"; exit 1; fi
        echo "autotest: making the test save, a copy of $SRCMODE/$SRC"
        cp -r "$Z/Saves/$SRCMODE/$SRC" "$Z/Saves/$MODE/$SAVE" || exit 1
    fi
    # (never the test save itself: a run that was cut off leaves its note here to be put back)
    if [ "$(sed -n '1p' "$Z/latestSave.ini" | tr -d '\r')" != "$SAVE" ]; then cp "$Z/latestSave.ini" "$S/latestSave.keep"; fi
    printf '%s\r\n%s\r\n' "$SAVE" "$MODE" > "$Z/latestSave.ini"
    LAUNCHED=1
fi
: > "$OUT"
printf '%s %s\n' "$ID" "$STEPS" > "$S/HumanNature_auto.txt"
echo "autotest: run $ID: $STEPS"
if [ "$LAUNCHED" = 1 ]; then cmd //c "$(cygpath -w "$ROOT/test-game.bat")" >/dev/null; fi

END=$(( $(date +%s) + WAIT ))
WHY="no answer in $WAIT s"
SEEN=0
while [ "$(date +%s)" -lt "$END" ]; do
    sleep 3
    if running; then SEEN=1; fi
    UPS=$(grep -c "^WORLD UP" "$OUT")
    RELOADS=$(grep -c "| reload | LEAVING" "$OUT")
    if [ "$UPS" -lt $(( LAUNCHED + RELOADS )) ] && running; then
        powershell -NoProfile -ExecutionPolicy Bypass -File "$(cygpath -w "$ROOT/tools/click-game.ps1")" >/dev/null 2>&1
    fi
    if grep -q "^DONE $ID" "$OUT"; then WHY="done"; break; fi
    if grep -q "| quit | LEAVING" "$OUT"; then
        for _ in $(seq 1 40); do running || break; sleep 3; done
        if running; then WHY="quit was asked but the game is still open"; else WHY="done, game closed"; fi
        break
    fi
    if [ "$SEEN" = 1 ] && ! running; then WHY="the game closed before the end"; break; fi
done
if [ "$LAUNCHED" = 1 ] && [ -f "$S/latestSave.keep" ]; then cp "$S/latestSave.keep" "$Z/latestSave.ini"; rm -f "$S/latestSave.keep"; fi
# the order is taken away, so a game opened by hand afterwards is left as it always was
rm -f "$S/HumanNature_auto.txt" "$S/HumanNature_auto_state.txt"

echo "autotest: $WHY"
echo "----- answers"
cat "$OUT"
echo "----- errors the game logged against Human Nature this session"
grep -c "Lua((MOD:Human Nature))" "$Z/console.txt" | sed 's/^/lines naming the mod in a stack: /'
grep -n "Lua((MOD:Human Nature)).*Exception thrown" -A 1 "$Z/console.txt" | cut -c1-300 | sort -u -t: -k3 | head -20
