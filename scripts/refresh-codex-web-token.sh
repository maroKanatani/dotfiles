#!/usr/bin/env bash
set -euo pipefail

CODEX_HOME="$(mktemp -d)"
export CODEX_HOME
trap 'rm -rf "$CODEX_HOME"' EXIT

# OSの資格情報ストアではなく auth.json に保存させる
printf 'cli_auth_credentials_store = "file"\n' > "$CODEX_HOME/config.toml"

codex login

jq '{auth_mode, has_refresh_token: ((.tokens.refresh_token // "") != ""), last_refresh}' "$CODEX_HOME/auth.json"

base64 -i "$CODEX_HOME/auth.json" | tr -d '\n' | pbcopy
