#!/usr/bin/env bash
# tests/ext/abhi-sprint2.sh: round 3 of the sprint (hk claims, hk preflight, go solo or team, timings from the deadline).
# Self-contained, like the other ext tests: throwaway repos and a local bare remote; tests/run.sh runs it.
set -u
HARN=${HARN_OVERRIDE:-$(cd "$(dirname "$0")/../.." && pwd)}
T=$(mktemp -d "${TMPDIR:-/tmp}/hk-sprint2.XXXXXX")
cleanup(){ for f in "$T"/*/.hackathon/.watch.pid; do [ -f "$f" ] && kill "$(cat "$f")" 2>/dev/null; done; sleep 0.3; rm -rf "$T" 2>/dev/null || { sleep 2; rm -rf "$T"; }; }
trap cleanup EXIT
export GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@t GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@t GIT_CONFIG_GLOBAL=$T/gitconfig GIT_CONFIG_NOSYSTEM=1 XDG_CONFIG_HOME=$T/xdg
export HK_PLUGIN_ROOT=$HARN HK_NO_CLAUDE_CLI=1 HK_NO_OPEN=1 HK_UI_AUTO=off
unset CLAUDECODE HK_GUARD HK_STOP_CHECK HK_ROOT CLAUDE_PROJECT_DIR HK_FETCH_EVERY HK_USAGE ANTHROPIC_API_KEY BOAT_API_KEY GEMINI_API_KEY GOOGLE_API_KEY OPENAI_API_KEY
git config --global init.defaultBranch main; git config --global user.name t; git config --global user.email t@t
mkdir -p "$T/xdg/hackathon-harness"; echo sprint-human > "$T/xdg/hackathon-harness/human-token"; export HK_HUMAN_TOKEN=sprint-human
pass=0; fail=0
ok(){ pass=$((pass+1)); echo "ok: $1"; }
no(){ fail=$((fail+1)); echo "FAIL: $1"; [ -n "${2:-}" ] && printf '      %s\n' "$2" | head -n 8; }
has(){ case $2 in *"$3"*) ok "$1";; *) no "$1" "got: $2";; esac; }
hasnt(){ case $2 in *"$3"*) no "$1" "got: $2";; *) ok "$1";; esac; }
eq(){ [ "$2" = "$3" ] && ok "$1" || no "$1" "want '$3' got '$2'"; }
hk(){ (cd "$T/$1" && shift && bash .hackathon/bin/hk "$@" 2>&1); }
date -d @0 >/dev/null 2>&1 && fmt(){ date -d "@$1" +%Y-%m-%dT%H:%M; } || fmt(){ date -r "$1" +%Y-%m-%dT%H:%M; }
git init -q "$T/seed"; (cd "$T/seed" && printf '# p\n' > README.md && HK_ROOT="$T/seed" bash "$HARN/bin/hk" install-project >/dev/null 2>&1 && git add -A && git commit -qm init)
board(){ git -C "$T/$1.git" show hackathon-state:BOARD.md; }
newteam(){ # newteam <name> <clone:person>...: a remote of its own and clones
  local r=$1 c; shift; git init -q --bare "$T/$r.git"; git -C "$T/seed" push -q "$T/$r.git" main
  for c in "$@"; do git clone -q "$T/$r.git" "$T/${c%%:*}"; hk "${c%%:*}" init "${c#*:}" >/dev/null; done; }
stop(){ (cd "$T/$1" && printf '{"hook_event_name":"Stop"}' | bash .hackathon/bin/hk autostop 2>&1); }

echo "# 1. hk claims: the pitch says only what the build backs"
if [ -x "$HARN/bin/ext/claims" ]; then
  newteam fk k1:kai; K1=$T/k1/.hackathon
  has "nothing written yet: one line, exit 0" "$(hk k1 claims; echo "rc=$?")" "rc=0"
  printf '## Plan\n- One-line pitch: x\n- FAKE: Claude replies are recorded (no key at the event)\n' > "$K1/PLAN.md"
  printf '# Pitch\n\n## Script\n- 0:00-0:20 Claude writes the port while Boat runs both VMs.\n- 0:20-1:00 Every result is sealed and streams in real-time.\n\n## Q&A\n1. Q: x? A: y.\n' > "$K1/PITCH.md"
  o=$(hk k1 claims; echo "rc=$?"); has "a simulated sponsor claimed as real is UNBACKED" "$o" "UNBACKED .hackathon/PITCH.md"; has "...exit 1" "$o" "rc=1"
  has "...the reason names PLAN.md's FAKE line" "$o" "Claude: PLAN.md marks it FAKE or simulated"; has "...a missing key counts too (names only)" "$o" "Boat: no BOAT_API_KEY in .env.local"
  has "...and the honest sentence is printed" "$o" 'say instead: "0:00-0:20 Claude (simulated) writes the port while Boat (simulated) runs both VMs."'
  has "a capability nothing in the code backs is unbacked" "$o" '"sealed": nothing in the code backs sealed'
  has "...the board gets a CLAIMS line" "$(git -C "$T/fk.git" show hackathon-state:LOG.md)" "CLAIMS UNBACKED"
  echo "BOAT_API_KEY=boat-secret-value-123" > "$T/k1/.env.local"; o=$(hk k1 claims); hasnt "a key's value is never printed" "$o" "boat-secret-value-123"; hasnt "...a key in .env.local backs its sponsor" "$o" "no BOAT_API_KEY"
  mkdir -p "$T/k1/src"; printf 'import { createHash } from "crypto";\nexport const seal = (x) => createHash("sha256").update(x).digest("hex");\nconst es = new EventSource("/api/stream");\n' > "$T/k1/src/seal.ts"
  printf '# Pitch\n\n## Script\n- 0:00-0:20 Claude (simulated) writes the port while Boat runs both VMs.\n- 0:20-1:00 Every result is sealed and streams in real-time.\n' > "$K1/PITCH.md"
  o=$(hk k1 claims; echo "rc=$?"); has "honest wording and backed capabilities pass" "$o" "CLAIMS OK:"; has "...exit 0" "$o" "rc=0"
  printf 'Our submission: Claude writes the code.\n' > "$K1/SUBMISSION.md"; has "SUBMISSION.md is checked too" "$(hk k1 claims)" "UNBACKED .hackathon/SUBMISSION.md"
  hk k1 config set claims=off >/dev/null; has "claims=off: one line, exit 0" "$(hk k1 claims; echo "rc=$?")" "off for this project"
  has "/hackathon:ship runs it before submission" "$(cat "$HARN/commands/ship.md")" "hk claims"; has "...and go's ready phase" "$(cat "$HARN/commands/go.md")" "first \`hk claims\`"
else echo "  (skipped: hk claims isn't installed)"; fi

echo; echo "abhi-sprint2.sh: passed $pass, failed $fail"; [ "$fail" = 0 ]
