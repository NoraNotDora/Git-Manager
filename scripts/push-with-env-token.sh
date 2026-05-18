#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)"
SKILL_DIR="$(cd -- "$SCRIPT_DIR/.." && pwd -P)"

ENV_FILE="$SKILL_DIR/.env"
TARGET_DIR="$PWD"

usage() {
  cat <<'USAGE'
Usage: push-with-env-token.sh [--env FILE] [--target DIR] [-- PUSH_ARGS...]

Runs git push with a temporary HTTPS credential helper that reads GITHUB_TOKEN
from an ignored .env file. It does not write tokens into remotes or Git config.

If PUSH_ARGS are omitted, defaults to: -u origin <current-branch>
USAGE
}

die() {
  printf 'error: %s\n' "$*" >&2
  exit 1
}

trim() {
  local value="$1"
  value="${value#"${value%%[![:space:]]*}"}"
  value="${value%"${value##*[![:space:]]}"}"
  printf '%s' "$value"
}

load_env() {
  local file="$1"
  [[ -f "$file" ]] || die "env file not found: $file"

  local line key value
  while IFS= read -r line || [[ -n "$line" ]]; do
    line="${line%$'\r'}"
    line="$(trim "$line")"
    [[ -z "$line" || "${line:0:1}" == "#" ]] && continue
    [[ "$line" == *"="* ]] || continue

    key="$(trim "${line%%=*}")"
    value="$(trim "${line#*=}")"
    [[ "$key" =~ ^[A-Za-z_][A-Za-z0-9_]*$ ]] || continue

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

while [[ $# -gt 0 ]]; do
  case "$1" in
    --env)
      [[ $# -ge 2 ]] || die "--env requires a file"
      ENV_FILE="$2"
      shift 2
      ;;
    --target)
      [[ $# -ge 2 ]] || die "--target requires a directory"
      TARGET_DIR="$2"
      shift 2
      ;;
    --)
      shift
      break
      ;;
    -h|--help)
      usage
      exit 0
      ;;
    -*)
      break
      ;;
    *)
      break
      ;;
  esac
done

load_env "$ENV_FILE"

command -v git >/dev/null 2>&1 || die "git is required"
[[ -n "${GITHUB_TOKEN:-}" ]] || die "GITHUB_TOKEN is required in $ENV_FILE"

GWM_PUSH_USERNAME="${GWM_PUSH_USERNAME:-${GWM_GITHUB_USERNAME:-}}"
if [[ -z "$GWM_PUSH_USERNAME" || "$GWM_PUSH_USERNAME" == "your-github-user" ]]; then
  GWM_PUSH_USERNAME="x-access-token"
fi

if [[ $# -eq 0 ]]; then
  current_branch="$(git -C "$TARGET_DIR" branch --show-current)"
  [[ -n "$current_branch" ]] || die "cannot infer current branch; pass push args after --"
  set -- -u origin "$current_branch"
fi

export GITHUB_TOKEN GWM_PUSH_USERNAME GIT_TERMINAL_PROMPT=0

git -C "$TARGET_DIR" \
  -c credential.helper= \
  -c credential.helper='!f() { test "$1" = get || exit 0; echo username=$GWM_PUSH_USERNAME; echo password=$GITHUB_TOKEN; }; f' \
  push "$@"
