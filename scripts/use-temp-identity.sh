#!/usr/bin/env bash
set -euo pipefail

usage() {
  cat <<'USAGE'
Usage:
  source scripts/use-temp-identity.sh "Your Name" "you@example.com"
  eval "$(scripts/use-temp-identity.sh --print "Your Name" "you@example.com")"

Sets Git author and committer identity for the current terminal session only.
No Git config files are written.

Options:
  --print   Print export commands instead of exporting directly.
  --clear   Clear temporary Git identity variables in the current shell.
USAGE
}

shell_quote() {
  printf "'%s'" "$(printf '%s' "$1" | sed "s/'/'\\\\''/g")"
}

clear_exports() {
  cat <<'EXPORTS'
unset GIT_AUTHOR_NAME
unset GIT_AUTHOR_EMAIL
unset GIT_COMMITTER_NAME
unset GIT_COMMITTER_EMAIL
EXPORTS
}

PRINT=false
CLEAR=false

while [[ $# -gt 0 ]]; do
  case "$1" in
    --print)
      PRINT=true
      shift
      ;;
    --clear)
      CLEAR=true
      shift
      ;;
    -h|--help)
      usage
      if [[ "${BASH_SOURCE[0]}" != "$0" ]]; then
        return 0
      fi
      exit 0
      ;;
    --)
      shift
      break
      ;;
    -*)
      printf 'error: unknown argument: %s\n' "$1" >&2
      if [[ "${BASH_SOURCE[0]}" != "$0" ]]; then
        return 1
      fi
      exit 1
      ;;
    *)
      break
      ;;
  esac
done

if [[ "$CLEAR" == true ]]; then
  if [[ "$PRINT" == true || "${BASH_SOURCE[0]}" == "$0" ]]; then
    clear_exports
  else
    unset GIT_AUTHOR_NAME GIT_AUTHOR_EMAIL GIT_COMMITTER_NAME GIT_COMMITTER_EMAIL
    printf 'Cleared temporary Git identity for this shell.\n'
  fi
  if [[ "${BASH_SOURCE[0]}" != "$0" ]]; then
    return 0
  fi
  exit 0
fi

if [[ $# -ne 2 ]]; then
  usage >&2
  if [[ "${BASH_SOURCE[0]}" != "$0" ]]; then
    return 1
  fi
  exit 1
fi

NAME="$1"
EMAIL="$2"

if [[ "$PRINT" == true || "${BASH_SOURCE[0]}" == "$0" ]]; then
  printf 'export GIT_AUTHOR_NAME=%s\n' "$(shell_quote "$NAME")"
  printf 'export GIT_AUTHOR_EMAIL=%s\n' "$(shell_quote "$EMAIL")"
  printf 'export GIT_COMMITTER_NAME="$GIT_AUTHOR_NAME"\n'
  printf 'export GIT_COMMITTER_EMAIL="$GIT_AUTHOR_EMAIL"\n'
else
  export GIT_AUTHOR_NAME="$NAME"
  export GIT_AUTHOR_EMAIL="$EMAIL"
  export GIT_COMMITTER_NAME="$GIT_AUTHOR_NAME"
  export GIT_COMMITTER_EMAIL="$GIT_AUTHOR_EMAIL"
  printf 'Temporary Git identity set for this shell: %s <%s>\n' "$GIT_AUTHOR_NAME" "$GIT_AUTHOR_EMAIL"
fi
