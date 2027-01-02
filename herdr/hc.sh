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

# hn NAME [COMMAND...]: start COMMAND (default claude) here as NAME, then attach
hn() {
  local name=$1
  shift
  if [ $# -eq 0 ]; then
    set -- claude
  fi

  hc run --bg --name "$name" "$@" >/dev/null && ha "$name"
}
