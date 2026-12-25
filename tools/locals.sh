#!/bin/bash
# tools/locals.sh <folder, . for this one> [least]: functions that declare many locals. Over 200 in one function (loops' hidden ones count) the game can't read the file with debug on
cd "$1" || exit 1; M=${2:-200}
find Contents -name '*.lua' ! -name HN_TalkData.lua ! -name HN_GrowData.lua -print0 | xargs -0 -P 8 -I{} sh -c '/c/lua51/luac5.1.exe -l -p "{}" | tr -d "\r" | awk -v m='$M' "/^(main|function) </{w=\$2} /^[0-9]+\+? param/{for(i=1;i<=NF;i++) if(\$i ~ /^local/ && \$(i-1)+0>m) print \$(i-1), w}"' | sort -rn
