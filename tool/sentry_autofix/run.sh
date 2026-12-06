#!/bin/sh
# Wrapper for launchd/cron: load secrets from a file outside the repo.
set -eu

ENV_FILE="${SENTRY_AUTOFIX_ENV:-$HOME/.sentry_autofix/env}"
if [ -f "$ENV_FILE" ]; then
  set -a
  . "$ENV_FILE"
  set +a
fi

# launchd starts with a minimal PATH.
export PATH="/opt/homebrew/bin:$HOME/.pub-cache/bin:$HOME/fvm/versions/3.44.6/bin:/usr/local/bin:/usr/bin:/bin"

exec /usr/bin/python3 "$(dirname "$0")/sentry_autofix.py" "$@"
