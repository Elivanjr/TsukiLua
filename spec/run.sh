#!/usr/bin/env bash
# Roda a suíte de caracterização. Usa banco e segredo temporários.
set -euo pipefail
cd "$(dirname "$0")/.."
export TSUKIMI_DB_PATH="${TSUKIMI_DB_PATH:-/tmp/tsukimi_test.db}"
if [[ ! -f /tmp/tsukimi_test.secret ]]; then openssl rand -hex 32 > /tmp/tsukimi_test.secret; fi
export TSUKIMI_SECRET_FILE=/tmp/tsukimi_test.secret
busted --lua=luajit spec/ "$@"
