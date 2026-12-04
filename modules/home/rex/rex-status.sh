# rex-status: report a program status to Rex (Program Status Protocol, OSC 7501).
# https://www.superlogical.com/rex/docs/build/program-status
#
#   rex-status STATE [MESSAGE]        one report; STATE is idle, working, done,
#                                     blocked, error or clear
#   rex-status wrap APP -- CMD...     report working while CMD runs, then done
#                                     or error from its exit code (idle if
#                                     interrupted); exits with CMD's status
#
# Options before STATE or wrap: --id PATH (a record under the root, e.g.
# patch/pve), --app NAME, --kind permission|question|auth (with blocked).
#
# Rex drops working and blocked when the process exits or the next prompt
# starts; done and error stay until you look at the tab. Outside Rex (no
# REX_BLOCK and TERM isn't xterm-rex) it reports nothing, and wrap just runs
# the command, so scripts can call it unconditionally.

id="" app="" kind=""
while [ $# -gt 0 ]; do
  case "$1" in
    --id) id="$2"; shift 2 ;;
    --app) app="$2"; shift 2 ;;
    --kind) kind="$2"; shift 2 ;;
    *) break ;;
  esac
done

in_rex() {
  [ -n "${REX_BLOCK:-}" ] || [ "${TERM:-}" = xterm-rex ]
}

# The report goes to the terminal itself, so it works with stdout piped.
report() { # STATE [MESSAGE]
  in_rex || return 0
  [ -w /dev/tty ] || return 0
  body="state=$1"
  [ -n "$id" ] && body="$body:id=$id"
  [ -n "$app" ] && body="$body:app=$app"
  [ -n "$kind" ] && [ "$1" = blocked ] && body="$body:kind=$kind"
  if [ -n "${2:-}" ]; then
    body="$body:msg=$(printf '%s' "$2" | base64 | tr -d '\n')"
  fi
  printf '\033]7501;%s\a' "$body" > /dev/tty 2>/dev/null || true
}

if [ "${1:-}" = wrap ]; then
  [ $# -ge 3 ] && [ "$3" = -- ] || {
    echo "usage: rex-status [--id PATH] wrap APP -- CMD..." >&2
    exit 2
  }
  [ -n "$app" ] || app="$2"
  shift 3
  label="$*"
  report working "$label"
  trap 'report idle "$label (interrupted)"; exit 130' INT TERM
  code=0
  "$@" || code=$?
  trap - INT TERM
  if [ "$code" -eq 0 ]; then
    report "done" "$label"
  else
    report error "$label (exit $code)"
  fi
  exit "$code"
fi

case "${1:-}" in
  idle | working | done | blocked | error | clear) report "$1" "${2:-}" ;;
  *)
    echo "usage: rex-status [--id PATH] [--app NAME] [--kind KIND] STATE [MESSAGE]" >&2
    echo "       rex-status [--id PATH] wrap APP -- CMD..." >&2
    exit 2
    ;;
esac
