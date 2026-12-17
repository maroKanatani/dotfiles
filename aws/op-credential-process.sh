#!/bin/bash
set -e

CACHE_FILE=~/.aws/.session-cache.json

# キャッシュが有効か確認（期限の5分前まで有効とする）
if [ -f "$CACHE_FILE" ]; then
  expiration=$(jq -r '.Expiration' "$CACHE_FILE" 2>/dev/null)
  if [ -n "$expiration" ] && [ "$expiration" != "null" ]; then
    exp_epoch=$(date -j -f "%Y-%m-%dT%H:%M:%S" "${expiration%%+*}" "+%s" 2>/dev/null || echo 0)
    now_epoch=$(date "+%s")
    if [ $((exp_epoch - 300)) -gt $now_epoch ]; then
      cat "$CACHE_FILE"
      exit 0
    fi
  fi
fi

# 1Passwordから全フィールドを1回で取得
FIELDS=$(op item get "AWS Access Key" --fields "label=access key id,label=secret access key,label=mfa serial,label=one-time password" --format json)

ACCESS_KEY=$(echo "$FIELDS" | jq -r '.[] | select(.label=="access key id") | .value')
SECRET_KEY=$(echo "$FIELDS" | jq -r '.[] | select(.label=="secret access key") | .value')
MFA_SERIAL=$(echo "$FIELDS" | jq -r '.[] | select(.label=="mfa serial") | .value')
TOTP=$(echo "$FIELDS" | jq -r '.[] | select(.label=="one-time password") | .totp')

# GetSessionTokenでMFA認証済みセッションを取得
SESSION=$(AWS_ACCESS_KEY_ID="$ACCESS_KEY" AWS_SECRET_ACCESS_KEY="$SECRET_KEY" \
  aws sts get-session-token \
  --serial-number "$MFA_SERIAL" \
  --token-code "$TOTP" \
  --output json)

OUTPUT=$(echo "$SESSION" | jq '{
  Version: 1,
  AccessKeyId: .Credentials.AccessKeyId,
  SecretAccessKey: .Credentials.SecretAccessKey,
  SessionToken: .Credentials.SessionToken,
  Expiration: .Credentials.Expiration
}')

# キャッシュに保存
echo "$OUTPUT" > "$CACHE_FILE"
echo "$OUTPUT"
