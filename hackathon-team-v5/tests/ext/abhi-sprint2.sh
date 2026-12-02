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

echo "# 2. hk preflight: keys by name, tools, the remote, the playbook ignored"
if [ -x "$HARN/bin/ext/preflight" ]; then
  newteam fp p1:pia; P1=$T/p1/.hackathon
  o=$(hk p1 preflight; echo "rc=$?"); has "no keys: WARN with the exact fix" "$o" "WARN  ANTHROPIC_API_KEY: not in .env.local, so the demo runs simulated: echo 'ANTHROPIC_API_KEY=<your key>' >> .env.local"
  has "...BOAT_API_KEY too" "$o" "WARN  BOAT_API_KEY"; has "...node" "$o" "PASS  node"; has "...the remote" "$o" "PASS  git remote: origin"
  has "...the playbook is ignored in a set-up project" "$o" "PASS  playbook"; has "...warnings alone exit 0" "$o" "rc=0"
  printf 'ANTHROPIC_API_KEY=sk-ant-secret-xyz\nBOAT_API_KEY=boat-secret-xyz\n' > "$T/p1/.env.local"; o=$(hk p1 preflight)
  has "keys in .env.local: PASS" "$o" "PASS  ANTHROPIC_API_KEY: set in .env.local"; hasnt "...a value is never printed" "$o" "secret-xyz"
  has "...the board gets a PREFLIGHT line" "$(git -C "$T/fp.git" show hackathon-state:LOG.md)" "PREFLIGHT "
  sed -i.bak '/^\.hackathon\/playbook\/$/d' "$T/p1/.gitignore"; rm -f "$T/p1/.gitignore.bak"; git -C "$T/p1" remote remove origin
  o=$(hk p1 preflight; echo "rc=$?"); has "no remote: FAIL with the fix" "$o" "FAIL  git remote: none: gh repo create"; has "playbook not ignored: FAIL with the fix" "$o" "FAIL  playbook: .hackathon/playbook is not git-ignored: echo '.hackathon/playbook/' >> .gitignore"; has "...exit 1" "$o" "rc=1"
  has "hk preflight model still runs the sponsor-call check" "$(hk p1 preflight model 2>&1 | head -n 2)" "MODEL"
  has "team-check reports it" "$(hk p1 team-check)" "FIX  preflight: "; has "/hackathon:setup runs it" "$(cat "$HARN/commands/setup.md")" "run \`hk preflight\`"
  hk p1 config set preflight=off >/dev/null; has "preflight=off: one line" "$(hk p1 preflight)" "off for this project"
else echo "  (skipped: hk preflight isn't installed)"; fi

echo "# 3. /hackathon:go asks solo or team; solo releases the orchestrator"
newteam fs q1:quin q2:quy; Q1=$T/q1/.hackathon
has "/hackathon:go asks solo or team first" "$(cat "$HARN/commands/go.md")" 'ONE question, "solo or team?"'
has "...and solo never waits for an orchestrator" "$(cat "$HARN/commands/go.md")" "never wait for an orchestrator"
(cd "$T/q1" && bash .hackathon/bin/hk orch take >/dev/null 2>&1); o=$(hk q1 go mode team); has "team: unchanged" "$o" "GO MODE: team"; eq "...the orchestrator stays" "$(hk q1 orch show)" "@quin orchestrates (you)"
o=$(hk q1 go mode solo); has "solo releases the orchestrator by itself" "$o" "SOLO: @quin no longer orchestrates"; has "...and says there is none to wait for" "$o" "no orchestrator to wait for"
eq "...the board has no orchestrator" "$(hk q1 orch show)" "nobody orchestrates (a human takes it: hk orch take, or the dashboard)"; eq "...the mode is recorded" "$(hk q1 go mode)" "GO MODE: solo (hk go mode solo|team)"
hk q1 add s1 "files: a/; done: x" >/dev/null; has "solo: the agent claims for itself (no orchestrator)" "$(hk q1 claim s1)" "CLAIMED s1"
(cd "$T/q2" && bash .hackathon/bin/hk sync >/dev/null 2>&1 && bash .hackathon/bin/hk orch take >/dev/null 2>&1); hk q1 sync >/dev/null
o=$(cd "$T/q1" && env -u HK_HUMAN_TOKEN CLAUDECODE=1 bash .hackathon/bin/hk go mode solo 2>&1); has "someone else orchestrates and an agent can't release it: the exact command for the human" "$o" "run hk orch release in your own terminal"
has "...and the agent still goes on solo" "$o" "GO MODE: solo"
has "a bad mode is refused" "$(hk q1 go mode duo)" "usage: hk go mode solo|team"

echo; echo "abhi-sprint2.sh: passed $pass, failed $fail"; [ "$fail" = 0 ]
