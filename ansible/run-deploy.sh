#!/usr/bin/env bash
# Runs on the GitHub-hosted controller. Only the remote host manages Docker.
set -euo pipefail
umask 077
for name in DEPLOY_IMAGE DEPLOY_HOST DEPLOY_USER DEPLOY_SSH_KEY DEPLOY_KNOWN_HOSTS; do
  [[ -n "${!name:-}" ]] || { echo "::error::Missing $name"; exit 1; }
done
[[ "$DEPLOY_IMAGE" =~ ^ghcr\.io/ariverix/java-final-project-skf@sha256:[0-9a-f]{64}$ ]]
[[ "$DEPLOY_HOST" =~ ^[a-zA-Z0-9][a-zA-Z0-9.-]*$ && "$DEPLOY_USER" =~ ^[a-z_][a-z0-9_-]*$ ]]

work=$(mktemp -d "${RUNNER_TEMP:?}/deploy.XXXXXXXX")
trap 'rm -rf -- "$work"' EXIT
printf '%s\n' "$DEPLOY_SSH_KEY" | tr -d '\r' > "$work/key"
printf '%s\n' "$DEPLOY_KNOWN_HOSTS" | tr -d '\r' > "$work/known_hosts"
unset DEPLOY_SSH_KEY DEPLOY_KNOWN_HOSTS
ssh-keygen -y -P '' -f "$work/key" >/dev/null
ssh-keygen -F "$DEPLOY_HOST" -f "$work/known_hosts" >/dev/null || {
  echo "::error::No trusted SSH key for deployment host"
  exit 1
}
cat > "$work/config" <<EOF
Host target
  HostName $DEPLOY_HOST
  User $DEPLOY_USER
  IdentityFile $work/key
  IdentitiesOnly yes
  BatchMode yes
  StrictHostKeyChecking yes
  UserKnownHostsFile $work/known_hosts
  GlobalKnownHostsFile /dev/null
  ConnectTimeout 15
EOF
if [[ "$DEPLOY_HOST" == 127.0.0.1 && "${ANSIBLE_SSH_ARGS:-}" == *Port=2222* ]]; then
  echo '  Port 2222' >> "$work/config"
  ssh -F "$work/config" target 'docker info >/dev/null && echo "Guest SSH and Docker verified"'
fi
unset DEPLOY_HOST DEPLOY_USER
# Restricted deployment keys intentionally disallow pseudo-terminal allocation.
export ANSIBLE_SSH_USETTY=false ANSIBLE_PIPELINING=true
printf '[app]\ntarget ansible_python_interpreter=/usr/bin/python3\n' > "$work/hosts.ini"
export ANSIBLE_SSH_COMMON_ARGS="-F $work/config"
export ANSIBLE_NOCOLOR=1 ANSIBLE_HOST_KEY_CHECKING=True
RUNNER_MACHINE_ID_HASH=$(sha256sum /etc/machine-id | cut -d ' ' -f1)
RUNNER_BOOT_ID_HASH=$(sha256sum /proc/sys/kernel/random/boot_id | cut -d ' ' -f1)
export RUNNER_MACHINE_ID_HASH RUNNER_BOOT_ID_HASH

run_play() {
  local play=$1 stage=$2
  echo "Running $play ($stage)"
  # Never publish raw SSH errors, inventory, server identity or existing links.
  if ! ansible-playbook -i "$work/hosts.ini" "ansible/$play.yml" >"$work/$stage.log" 2>&1; then
    grep -Eo 'Permission denied|Connection refused|Connection timed out|Host key verification failed|PTY allocation request failed|No route to host|Could not resolve hostname|UNREACHABLE|MODULE FAILURE|Error connecting|No such file or directory|not a valid attribute|Unsupported parameters|Failed to pull|Cannot connect to the Docker daemon|Read timed out' "$work/$stage.log" | sort -u || true
    grep -E '^TASK \[|^target +:|^PLAY RECAP' "$work/$stage.log" | tail -n 4 || true
    echo "::error::Ansible $stage failed. Check the last task, SSH trust, Python and Docker access."
    exit 1
  fi
  grep -E '^target +:.*unreachable=0 +failed=0 .*rescued=0 +ignored=0' "$work/$stage.log"
}
run_play deploy first
run_play deploy repeat
grep -Eq '^target +:.*changed=0 +unreachable=0 +failed=0' "$work/repeat.log"
first=$(grep -Eo 'container_id=[a-f0-9]{64}' "$work/first.log")
second=$(grep -Eo 'container_id=[a-f0-9]{64}' "$work/repeat.log")
[[ -n "$first" && "$first" == "$second" ]] || { echo "::error::Container was replaced"; exit 1; }
run_play verify remote
result=$(grep -Eo 'health=[0-9]+ create=[0-9]+ list=[0-9]+ mapping=verified image=verified' "$work/remote.log")
[[ "$result" == 'health=200 create=201 list=200 mapping=verified image=verified' ]]
{
  echo "Commit: $GITHUB_SHA"
  echo "Image: $DEPLOY_IMAGE"
  echo "SSH: verified host key, distinct Linux machine and boot IDs."
  echo "Docker: same $first on both runs."
  echo "First deployment:"
  grep -E '^target +:' "$work/first.log"
  echo "Repeat:"
  grep -E '^target +:' "$work/repeat.log"
  echo "Remote API: $result"
  grep -E '^target +:' "$work/remote.log"
} | tee deploy-summary.txt
cat deploy-summary.txt >> "$GITHUB_STEP_SUMMARY"
