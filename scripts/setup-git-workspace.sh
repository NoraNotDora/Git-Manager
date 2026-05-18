#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)"
SKILL_DIR="$(cd -- "$SCRIPT_DIR/.." && pwd -P)"

ENV_FILE="$SKILL_DIR/.env"
CLI_TARGET_DIR=""
DRY_RUN=false

usage() {
  cat <<'USAGE'
Usage: setup-git-workspace.sh [--env FILE] [--target DIR] [--dry-run]

Reads .env-style settings and configures the target Git repository.
Default env file: <skill-dir>/.env
Default target: current directory, unless GWM_TARGET_DIR is set.
USAGE
}

die() {
  printf 'error: %s\n' "$*" >&2
  exit 1
}

warn() {
  printf 'warning: %s\n' "$*" >&2
}

trim() {
  local value="$1"
  value="${value#"${value%%[![:space:]]*}"}"
  value="${value%"${value##*[![:space:]]}"}"
  printf '%s' "$value"
}

truthy() {
  case "${1:-}" in
    1|true|TRUE|yes|YES|y|Y|on|ON) return 0 ;;
    *) return 1 ;;
  esac
}

abs_path() {
  local path="$1"
  if [[ -d "$path" ]]; then
    cd -- "$path" && pwd -P
  else
    local dir base
    dir="$(dirname -- "$path")"
    base="$(basename -- "$path")"
    cd -- "$dir" && printf '%s/%s\n' "$(pwd -P)" "$base"
  fi
}

run() {
  if [[ "$DRY_RUN" == true ]]; then
    printf '+'
    printf ' %q' "$@"
    printf '\n'
  else
    "$@"
  fi
}

load_env() {
  local file="$1"
  [[ -f "$file" ]] || return 0

  local line key value
  while IFS= read -r line || [[ -n "$line" ]]; do
    line="${line%$'\r'}"
    line="$(trim "$line")"
    [[ -z "$line" || "${line:0:1}" == "#" ]] && continue
    [[ "$line" == *"="* ]] || continue

    key="$(trim "${line%%=*}")"
    value="$(trim "${line#*=}")"

    if [[ ! "$key" =~ ^[A-Za-z_][A-Za-z0-9_]*$ ]]; then
      warn "ignoring invalid env key: $key"
      continue
    fi

    if [[ "${#value}" -ge 2 ]]; then
      if [[ "${value:0:1}" == '"' && "${value: -1}" == '"' ]]; then
        value="${value:1:${#value}-2}"
      elif [[ "${value:0:1}" == "'" && "${value: -1}" == "'" ]]; then
        value="${value:1:${#value}-2}"
      fi
    fi

    export "$key=$value"
  done < "$file"
}

replace_managed_block() {
  local file="$1"
  local marker="$2"
  local content="$3"
  local start="# >>> git-workspace-manager:$marker"
  local end="# <<< git-workspace-manager:$marker"
  local tmp

  mkdir -p -- "$(dirname -- "$file")"
  tmp="$(mktemp)"
  if [[ -f "$file" ]]; then
    awk -v start="$start" -v end="$end" '
      $0 == start { skip = 1; next }
      $0 == end { skip = 0; next }
      !skip { print }
    ' "$file" > "$tmp"
  fi

  {
    cat "$tmp"
    printf '%s\n' "$start"
    printf '%s\n' "$content"
    printf '%s\n' "$end"
  } > "$tmp.managed"

  run mv "$tmp.managed" "$file"
  [[ "$DRY_RUN" == true ]] && rm -f -- "$tmp.managed"
  rm -f -- "$tmp"
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --env)
      [[ $# -ge 2 ]] || die "--env requires a file"
      ENV_FILE="$2"
      shift 2
      ;;
    --target)
      [[ $# -ge 2 ]] || die "--target requires a directory"
      CLI_TARGET_DIR="$2"
      shift 2
      ;;
    --dry-run)
      DRY_RUN=true
      shift
      ;;
    -h|--help)
      usage
      exit 0
      ;;
    *)
      die "unknown argument: $1"
      ;;
  esac
done

load_env "$ENV_FILE"

command -v git >/dev/null 2>&1 || die "git is required"

GWM_MODE="${GWM_MODE:-simple}"
GWM_TARGET_DIR="${CLI_TARGET_DIR:-${GWM_TARGET_DIR:-$PWD}}"
GWM_INIT_REPO="${GWM_INIT_REPO:-false}"
GWM_CREATE_TARGET_DIR="${GWM_CREATE_TARGET_DIR:-false}"
GWM_GIT_USER_NAME="${GWM_GIT_USER_NAME:-}"
GWM_GIT_USER_EMAIL="${GWM_GIT_USER_EMAIL:-}"
GWM_IDENTITY_ALIAS="${GWM_IDENTITY_ALIAS:-default}"
GWM_GITHUB_USERNAME="${GWM_GITHUB_USERNAME:-}"
GWM_DEFAULT_BRANCH="${GWM_DEFAULT_BRANCH:-main}"
GWM_FETCH_PRUNE="${GWM_FETCH_PRUNE:-true}"
GWM_PULL_FF="${GWM_PULL_FF:-only}"
GWM_PUSH_AUTO_SETUP_REMOTE="${GWM_PUSH_AUTO_SETUP_REMOTE:-true}"
GWM_USER_USE_CONFIG_ONLY="${GWM_USER_USE_CONFIG_ONLY:-true}"
GWM_REMOTE_NAME="${GWM_REMOTE_NAME:-origin}"
GWM_REMOTE_URL="${GWM_REMOTE_URL:-}"
GWM_OVERWRITE_REMOTE="${GWM_OVERWRITE_REMOTE:-false}"
GWM_AUTH_MODE="${GWM_AUTH_MODE:-https}"
GWM_CREATE_SSH_KEY="${GWM_CREATE_SSH_KEY:-false}"

[[ -n "$GWM_GIT_USER_NAME" ]] || die "GWM_GIT_USER_NAME is required"
[[ -n "$GWM_GIT_USER_EMAIL" ]] || die "GWM_GIT_USER_EMAIL is required"

if [[ ! -d "$GWM_TARGET_DIR" ]]; then
  if truthy "$GWM_CREATE_TARGET_DIR"; then
    run mkdir -p -- "$GWM_TARGET_DIR"
  else
    die "target directory does not exist: $GWM_TARGET_DIR"
  fi
fi

TARGET_DIR="$(abs_path "$GWM_TARGET_DIR")"

case "$GWM_MODE" in
  simple|multi-identity|shared-server) ;;
  *) die "GWM_MODE must be simple, multi-identity, or shared-server" ;;
esac

case "$GWM_AUTH_MODE" in
  https|ssh) ;;
  *) die "GWM_AUTH_MODE must be https or ssh" ;;
esac

if ! git -C "$TARGET_DIR" rev-parse --is-inside-work-tree >/dev/null 2>&1; then
  if truthy "$GWM_INIT_REPO"; then
    if ! run git -C "$TARGET_DIR" init -b "$GWM_DEFAULT_BRANCH"; then
      run git -C "$TARGET_DIR" init
      run git -C "$TARGET_DIR" symbolic-ref HEAD "refs/heads/$GWM_DEFAULT_BRANCH"
    fi
  else
    die "target is not a Git repository; set GWM_INIT_REPO=true to initialize it"
  fi
fi

REPO_DIR="$(git -C "$TARGET_DIR" rev-parse --show-toplevel)"

run git -C "$REPO_DIR" config --local user.name "$GWM_GIT_USER_NAME"
run git -C "$REPO_DIR" config --local user.email "$GWM_GIT_USER_EMAIL"
run git -C "$REPO_DIR" config --local user.useConfigOnly "$GWM_USER_USE_CONFIG_ONLY"
run git -C "$REPO_DIR" config --local init.defaultBranch "$GWM_DEFAULT_BRANCH"
run git -C "$REPO_DIR" config --local fetch.prune "$GWM_FETCH_PRUNE"
run git -C "$REPO_DIR" config --local pull.ff "$GWM_PULL_FF"
run git -C "$REPO_DIR" config --local push.autoSetupRemote "$GWM_PUSH_AUTO_SETUP_REMOTE"

WORKSPACE_ROOT="${GWM_WORKSPACE_ROOT:-$REPO_DIR}"
WORKSPACE_ROOT="$(abs_path "$WORKSPACE_ROOT")"
WORKSPACE_SCOPE="${GWM_WORKSPACE_SCOPE:-$REPO_DIR}"
WORKSPACE_SCOPE="$(abs_path "$WORKSPACE_SCOPE")"
WORKSPACE_SCOPE="${WORKSPACE_SCOPE%/}/"

WORKSPACE_CONFIG="${GWM_WORKSPACE_CONFIG:-$WORKSPACE_ROOT/.gitconfig}"
IDENTITY_FILE="${GWM_IDENTITY_FILE:-$WORKSPACE_ROOT/.gitconfig.identities/$GWM_IDENTITY_ALIAS}"
SSH_CONFIG_PATH="${GWM_SSH_CONFIG_PATH:-$WORKSPACE_ROOT/.ssh/config}"
SSH_KEY_PATH="${GWM_SSH_KEY_PATH:-$WORKSPACE_ROOT/.ssh/id_ed25519_$GWM_IDENTITY_ALIAS}"
SSH_HOST_ALIAS="${GWM_SSH_HOST_ALIAS:-github-$GWM_IDENTITY_ALIAS}"

if [[ "$GWM_MODE" == "multi-identity" || "$GWM_MODE" == "shared-server" ]]; then
  run mkdir -p -- "$(dirname -- "$IDENTITY_FILE")"
  if [[ "$DRY_RUN" == true ]]; then
    printf '+ write identity file %q\n' "$IDENTITY_FILE"
  else
    cat > "$IDENTITY_FILE" <<EOF_IDENTITY
[user]
    name = $GWM_GIT_USER_NAME
    email = $GWM_GIT_USER_EMAIL
EOF_IDENTITY
  fi

  run git config --file "$WORKSPACE_CONFIG" user.useConfigOnly "$GWM_USER_USE_CONFIG_ONLY"
  run git config --file "$WORKSPACE_CONFIG" init.defaultBranch "$GWM_DEFAULT_BRANCH"
  run git config --file "$WORKSPACE_CONFIG" fetch.prune "$GWM_FETCH_PRUNE"
  run git config --file "$WORKSPACE_CONFIG" pull.ff "$GWM_PULL_FF"
  run git config --file "$WORKSPACE_CONFIG" push.autoSetupRemote "$GWM_PUSH_AUTO_SETUP_REMOTE"
  run git config --file "$WORKSPACE_CONFIG" "includeIf.gitdir:$WORKSPACE_SCOPE.path" "$IDENTITY_FILE"

  if [[ "$GWM_MODE" == "shared-server" ]]; then
    run git config --file "$WORKSPACE_CONFIG" core.excludesFile "$WORKSPACE_ROOT/.gitignore_global"
    [[ -f "$WORKSPACE_ROOT/.gitignore_global" || "$DRY_RUN" == true ]] || : > "$WORKSPACE_ROOT/.gitignore_global"
  fi
fi

if [[ "$GWM_AUTH_MODE" == "ssh" ]]; then
  run mkdir -p -- "$(dirname -- "$SSH_CONFIG_PATH")"

  if truthy "$GWM_CREATE_SSH_KEY" && [[ ! -f "$SSH_KEY_PATH" ]]; then
    command -v ssh-keygen >/dev/null 2>&1 || die "ssh-keygen is required for GWM_CREATE_SSH_KEY=true"
    run ssh-keygen -t ed25519 -C "$GWM_GIT_USER_EMAIL" -N "" -f "$SSH_KEY_PATH"
  fi

  ssh_block=$(cat <<EOF_SSH
Host $SSH_HOST_ALIAS
    HostName github.com
    User git
    IdentityFile $SSH_KEY_PATH
    IdentitiesOnly yes
EOF_SSH
)
  replace_managed_block "$SSH_CONFIG_PATH" "ssh:$SSH_HOST_ALIAS" "$ssh_block"

  run git -C "$REPO_DIR" config --local core.sshCommand "ssh -F $SSH_CONFIG_PATH"
  if [[ "$GWM_MODE" == "shared-server" || "$GWM_MODE" == "multi-identity" ]]; then
    run git config --file "$WORKSPACE_CONFIG" core.sshCommand "ssh -F $SSH_CONFIG_PATH"
  fi
fi

if [[ -n "$GWM_REMOTE_URL" ]]; then
  if git -C "$REPO_DIR" remote get-url "$GWM_REMOTE_NAME" >/dev/null 2>&1; then
    if truthy "$GWM_OVERWRITE_REMOTE"; then
      run git -C "$REPO_DIR" remote set-url "$GWM_REMOTE_NAME" "$GWM_REMOTE_URL"
    else
      warn "remote '$GWM_REMOTE_NAME' exists; set GWM_OVERWRITE_REMOTE=true to update it"
    fi
  else
    run git -C "$REPO_DIR" remote add "$GWM_REMOTE_NAME" "$GWM_REMOTE_URL"
  fi
fi

printf '\nConfigured Git workspace\n'
printf '  system: %s\n' "$(uname -s 2>/dev/null || printf unknown)"
printf '  mode: %s\n' "$GWM_MODE"
printf '  repo: %s\n' "$REPO_DIR"
printf '  author: %s <%s>\n' "$GWM_GIT_USER_NAME" "$GWM_GIT_USER_EMAIL"

if [[ "$GWM_MODE" == "multi-identity" || "$GWM_MODE" == "shared-server" ]]; then
  printf '  workspace config: %s\n' "$WORKSPACE_CONFIG"
  printf '  identity file: %s\n' "$IDENTITY_FILE"
fi

if [[ "$GWM_AUTH_MODE" == "ssh" ]]; then
  printf '  ssh config: %s\n' "$SSH_CONFIG_PATH"
  printf '  ssh alias: %s\n' "$SSH_HOST_ALIAS"
  [[ -f "$SSH_KEY_PATH.pub" ]] && printf '  public key: %s.pub\n' "$SSH_KEY_PATH"
fi

if [[ "$GWM_MODE" == "shared-server" ]]; then
  printf '\nActivation for this workspace:\n'
  printf '  export GIT_CONFIG_GLOBAL="%s"\n' "$WORKSPACE_CONFIG"
  if [[ "$GWM_AUTH_MODE" == "ssh" ]]; then
    printf '  export GIT_SSH_COMMAND="ssh -F %s"\n' "$SSH_CONFIG_PATH"
  fi
fi

printf '\nRepo-local config:\n'
git -C "$REPO_DIR" config --local --show-origin --get-regexp '^(user\.|core\.sshcommand|init\.|fetch\.|pull\.|push\.)' || true
