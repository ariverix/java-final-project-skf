#!/usr/bin/env bash
# Run on a trusted workstation, NOT in Actions or on the deployment machine.
set -euo pipefail
umask 077
repo=ariverix/java-final-project-skf
here=$(cd -- "$(dirname -- "$0")" && pwd)
[[ $# == 1 && $1 =~ ^[a-z_][a-z0-9_-]*@[A-Za-z0-9][A-Za-z0-9.-]*$ ]] || {
  echo 'Usage: bash ansible/connect.sh admin@host' >&2
  exit 2
}
admin=$1
host=${admin#*@}
for tool in ssh ssh-keygen gh; do command -v "$tool" >/dev/null; done
[[ $(gh api "repos/$repo" --jq .permissions.admin) == true ]] || {
  echo 'GitHub CLI needs admin access to the repository.' >&2
  exit 1
}
opts=(-o BatchMode=yes -o StrictHostKeyChecking=yes -o ConnectTimeout=12 -p 22)
# Read the host public key over an independently verified SSH session.
hostkey=$(ssh "${opts[@]}" "$admin" 'cat /etc/ssh/ssh_host_ed25519_key.pub')
read -r algo data _ <<< "$hostkey"
[[ $algo == ssh-ed25519 && $data =~ ^[A-Za-z0-9+/=]+$ ]]
work=$(mktemp -d)
trap 'rm -rf -- "$work"' EXIT
printf '%s %s %s\n' "$host" "$algo" "$data" > "$work/known_hosts"
ssh-keygen -q -t ed25519 -N '' -C skillfactory-actions -f "$work/key"
read -r _ pub _ < "$work/key.pub"

envs=$(gh api "repos/$repo/environments" --paginate --jq '.environments[].name')
if ! grep -Fxq production <<< "$envs"; then
  gh api --silent -X PUT "repos/$repo/environments/production" --input - \
    <<< '{"deployment_branch_policy":{"protected_branches":false,"custom_branch_policies":true}}'
  gh api --silent -X POST "repos/$repo/environments/production/deployment-branch-policies" \
    -f name=main -f type=branch
fi
# Fail closed during first-time enrollment or a deliberate key rotation.
gh variable set DEPLOY_ENABLED -R "$repo" --body false
ssh "${opts[@]}" "$admin" "sudo -n bash -s -- $pub" < "$here/prepare-host.sh"
account=$(ssh "${opts[@]}" "$admin" 'sudo -n cat /var/lib/skillfactory-shortener/managed-user')
[[ $account =~ ^sf[a-f0-9]{12}$ ]]
ssh "${opts[@]}" -o IdentitiesOnly=yes -i "$work/key" -F /dev/null \
  -o UserKnownHostsFile="$work/known_hosts" -o GlobalKnownHostsFile=/dev/null \
  "$account@$host" 'set -e
    /usr/bin/python3 -c "import requests"
    docker info >/dev/null
    docker pull ghcr.io/ariverix/java-final-project-skf:latest
  '
set_secret() {
  gh secret set "$1" --env production --repo "$repo"
}
printf %s "$host" | set_secret DEPLOY_HOST
printf %s "$account" | set_secret DEPLOY_USER
set_secret DEPLOY_SSH_KEY < "$work/key"
set_secret DEPLOY_KNOWN_HOSTS < "$work/known_hosts"
names=$(gh secret list --env production -R "$repo" --json name --jq '.[].name')
for name in DEPLOY_HOST DEPLOY_USER DEPLOY_SSH_KEY DEPLOY_KNOWN_HOSTS; do
  grep -Fxq "$name" <<< "$names"
done
gh variable set DEPLOY_ENABLED -R "$repo" --body true
gh workflow run final-project.yml --ref main -R "$repo"
echo "Check the deploy job: https://github.com/$repo/actions/workflows/final-project.yml"
