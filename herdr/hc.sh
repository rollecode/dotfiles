# herdr-core helpers. Agents live in hc; tmux only holds the view, so ctrl+a d
# detaches as before. hc itself only allows a single ctrl chord (ctrl+\).

# ha NAME: attach to hc terminal NAME
ha() {
  if [ -z "$1" ]; then
    hc ls --table
    return
  fi

  tmux new-session -A -s "hc-$1" "hc attach $1"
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

  printf -v line '%q ' "$@"
  hc run --bg --keep --name "$name" >/dev/null && hc send "$name" "$line" >/dev/null && ha "$name"
}
