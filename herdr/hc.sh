# herdr-core helpers. Agents live in hc; tmux only holds the view, so ctrl+a d
# detaches as before. hc itself only allows a single ctrl chord (ctrl+\).

# ha NAME: open hc terminals NAME and NAME-* as the tabs of tmux session
# hc-NAME, like tmux attach -t NAME did. Works from inside tmux too.
ha() {
  if [ -z "$1" ]; then
    hc ls --table
    return
  fi

  # Full path: the tmux server may run with systemd's PATH, without ~/.local/bin
  local s="hc-$1" t hc_bin
  hc_bin=$(command -v hc) || return 1
  for t in $(hc ls --json | jq -r --arg n "$1" '.terminals[].name // empty | select(. == $n or startswith($n + "-"))'); do
    if ! tmux has-session -t "=$s" 2>/dev/null; then
      tmux new-session -d -s "$s" -n "$t" "$hc_bin attach $t"
    elif ! tmux list-windows -t "=$s" -F '#W' | grep -qx "$t"; then
      tmux new-window -d -t "=$s:" -n "$t" "$hc_bin attach $t"
    fi
  done

  if ! tmux has-session -t "=$s" 2>/dev/null; then
    echo "No hc terminal named $1" >&2
    return 1
  fi
  if [ -n "$TMUX" ]; then
    tmux switch-client -t "=$s"
  else
    tmux attach -t "=$s"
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
  hc run --bg --keep --name "$name" >/dev/null && hc send "$name" "$line" >/dev/null && ha "$name"
}
