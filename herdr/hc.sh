# herdr-core helpers. Agents live in hc; tmux only holds the view, so ctrl+a d
# detaches as before. hc itself only allows a single ctrl chord (ctrl+\).

# ha NAME: open hc terminals NAME and NAME-* as the tabs of tmux session
# hc-NAME, like command tmux attach -t NAME did. Works from inside tmux too.
ha() {
  if [ -z "$1" ]; then
    hc ls --table
    return
  fi

  # Full path: the tmux server may run with systemd's PATH, without ~/.local/bin
  local s="hc-$1" t hc_bin
  hc_bin=$(command -v hc) || return 1
  for t in $(hc ls --json | jq -r --arg n "$1" '.terminals[].name // empty | select(. == $n or startswith($n + "-"))'); do
    if ! command tmux has-session -t "=$s" 2>/dev/null; then
      command tmux new-session -d -s "$s" -n "$t" "$hc_bin attach $t"
    elif ! command tmux list-windows -t "=$s" -F '#W' | grep -qx "$t"; then
      command tmux new-window -d -t "=$s:" -n "$t" "$hc_bin attach $t"
    fi
  done

  if ! command tmux has-session -t "=$s" 2>/dev/null; then
    echo "No hc terminal named $1" >&2
    return 1
  fi
  if [ -n "$TMUX" ]; then
    command tmux switch-client -t "=$s"
  else
    command tmux attach -t "=$s"
  fi
}

# hn NAME [COMMAND...]: a kept shell here named NAME running COMMAND (default
# claude), then attach. The shell stays when the agent exits, so the idle close
# and the login restore can type it back in.
hn() {
  local name=$1 line
  shift
  if [ $# -eq 0 ]; then
    set -- claude
  fi

  line=$(printf '%q ' "$@")
  hc rm "$name" >/dev/null 2>&1
  hc run --bg --keep --name "$name" $(_hc_labels "$name") >/dev/null && hc send "$name" "$line" >/dev/null && ha "$name"
}

# Labels that put terminal NAME in the Herdr app: space NAME without -N, tab NAME
_hc_labels() {
  echo "--label herdr.space=${1%-[0-9]*} --label herdr.tab=$1"
}

# A free hc name from this folder: dotfiles, dotfiles-2, ... (home is "home")
_hc_free_name() {
  local base n=2 name
  base=$(basename "$PWD" | tr 'A-Z' 'a-z' | tr -c 'a-z0-9_\n-' '-' | cut -c1-28)
  if [ "$PWD" = "$HOME" ] || [ -z "$base" ]; then
    base=home
  fi
  name=$base
  while hc get "$name" >/dev/null 2>&1; do
    name=$base-$n
    n=$((n + 1))
  done
  echo "$name"
}

# hc has a terminal NAME or NAME-*
_hc_has() {
  hc ls --json | jq -e --arg n "$1" '[.terminals[].name // empty | select(. == $n or startswith($n + "-"))] | length > 0' >/dev/null
}

# The value after FLAG (-t or -s) in the arguments, "" if none
_hc_flag() {
  local flag=$1 prev=""
  shift
  for a in "$@"; do
    if [ "$prev" = "$flag" ]; then
      echo "$a"
      return
    fi
    prev=$a
  done
}

# Keep tmux muscle memory: attach, new and ls reach the hc terminals. Anything
# else, or a name hc does not know, goes to tmux as before.
tmux() {
  local name
  if [ $# -eq 0 ] && [ -z "$TMUX" ]; then
    name=$(_hc_free_name)
    hc run --bg --keep --name "$name" $(_hc_labels "$name") >/dev/null && ha "$name"
    return
  fi

  case "$1" in
    a|at|attach|attach-session)
      name=$(_hc_flag -t "$@")
      if [ -n "$name" ] && _hc_has "$name"; then
        ha "$name"
        return
      fi
      ;;
    new|new-session)
      name=$(_hc_flag -s "$@")
      if [ -n "$name" ] && [ $# -eq 3 ]; then
        if ! _hc_has "$name"; then
          hc rm "$name" >/dev/null 2>&1
          hc run --bg --keep --name "$name" $(_hc_labels "$name") >/dev/null
        fi
        ha "$name"
        return
      fi
      ;;
    ls|list-sessions)
      if [ $# -eq 1 ]; then
        command tmux ls 2>/dev/null
        echo
        hc ls --table
        return
      fi
      ;;
  esac
  command tmux "$@"
}
