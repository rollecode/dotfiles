#!/bin/sh
# Prints why a reboot is needed, one reason per line:
#   K<TAB>running<TAB>installed   kernel replaced on disk
#   N<TAB>loaded<TAB>installed    nvidia module older than its userspace
#   P<TAB>name<TAB>old<TAB>new    reboot-only package upgraded since boot
# The last line is always L<TAB>pacman.log mtime, so the widget sees transactions.

running=$(uname -r)
if [ ! -d "/usr/lib/modules/$running" ]; then
  flavor=$(printf '%s' "$running" | sed -E 's/^[0-9.]+(-[0-9]+)?//')
  installed=$(ls -1 /usr/lib/modules 2>/dev/null | grep -E -- "^[0-9.]+(-[0-9]+)?${flavor}\$" | sort -V | tail -n 1)
  printf 'K\t%s\t%s\n' "$running" "${installed:-?}"
fi

if [ -r /sys/module/nvidia/version ]; then
  loaded=$(cat /sys/module/nvidia/version)
  userspace=$(pacman -Q nvidia-utils 2>/dev/null | awk '{ sub(/-[^-]*$/, "", $2); print $2 }')
  if [ -n "$userspace" ] && [ "$loaded" != "$userspace" ]; then
    printf 'N\t%s\t%s\n' "$loaded" "$userspace"
  fi
fi

btime=$(awk '/^btime/ { print $2 }' /proc/stat)
since=$(date -d "@$btime" +%Y-%m-%dT%H:%M:%S)

# Each package keeps the first old and the last new version seen since boot.
awk -v since="$since" '
  /\[ALPM\] upgraded / {
    if (substr($1, 2, 19) < since) next
    name = $4
    if (name ~ /^linux-firmware/) name = "linux-firmware"
    if (name !~ /^(systemd|glibc|dbus|dbus-broker|linux-firmware|amd-ucode|intel-ucode)$/) next
    old = $5; sub(/^\(/, "", old)
    new = $7; sub(/\)$/, "", new)
    if (!(name in first)) { first[name] = old; order[++n] = name }
    last[name] = new
  }
  END { for (i = 1; i <= n; i++) printf "P\t%s\t%s\t%s\n", order[i], first[order[i]], last[order[i]] }
' /var/log/pacman.log

printf 'L\t%s\n' "$(stat -c %Y /var/log/pacman.log)"
