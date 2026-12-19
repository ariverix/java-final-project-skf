#!/usr/bin/env bash
# On a dedicated Ubuntu VM, through an already trusted admin SSH connection.
set -euo pipefail
[[ $EUID == 0 && ${1:-} =~ ^[A-Za-z0-9+/=]+$ ]] || exit 2
public="ssh-ed25519 $1"
ssh-keygen -l -f - <<< "$public" >/dev/null
. /etc/os-release
[[ $ID == ubuntu && $(uname -m) == x86_64 ]] || {
  echo 'A dedicated Ubuntu x86_64 host is required.' >&2
  exit 1
}
state=/var/lib/skillfactory-shortener
install -d -m 0700 "$state"
if [[ -s "$state/managed-user" ]]; then
  read -r user < "$state/managed-user"
  [[ $user =~ ^sf[a-f0-9]{12}$ ]]
else
  user=sf$(od -An -N6 -tx1 /dev/urandom | tr -d ' ')
fi
home=/home/$user
if id "$user" >/dev/null 2>&1; then
  [[ -s "$state/managed-user" && $(getent passwd "$user" | cut -d: -f6) == "$home" ]] || {
    echo 'Refusing to change an existing unmanaged account.' >&2
    exit 1
  }
fi
export DEBIAN_FRONTEND=noninteractive
apt-get update -qq </dev/null
apt-get install -y ca-certificates openssh-server python3 python3-requests </dev/null
if ! command -v docker >/dev/null; then
  apt-get install -y docker.io </dev/null
fi
systemctl enable --now docker.service
systemctl is-active --quiet ssh.service || systemctl is-active --quiet ssh.socket
if ! id "$user" >/dev/null 2>&1; then
  useradd --create-home --user-group --shell /bin/bash "$user"
  printf '%s\n' "$user" > "$state/managed-user"
fi
usermod -aG docker "$user"
install -d -m 0700 -o "$user" -g "$user" "$home/.ssh"
# This dedicated account has one CI key. Restrict forwarding, PTY and user rc.
runuser -u "$user" -- bash -c '
  set -eu
  umask 077
  key=$(mktemp "$HOME/.ssh/key.XXXXXXXX")
  printf "restrict %s skillfactory-actions\\n" "$1" > "$key"
  mv -f -- "$key" "$HOME/.ssh/authorized_keys"
' _ "$public"
/usr/bin/python3 -c 'import requests'
runuser -u "$user" -- docker info >/dev/null
