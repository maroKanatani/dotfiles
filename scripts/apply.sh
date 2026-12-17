#!/usr/bin/env bash

# Home Manager の適用、home のファイルへのリンク、mise の公式版更新、
# エージェント設定の導入を続けて行う。
# エージェント設定は Nix ではなく scripts/setup-agents.sh が checkout からリンクする。
#
#   scripts/apply.sh              適用する
#   scripts/apply.sh --dry-run    変更内容を表示するだけで書き込まない

set -uo pipefail

repo_root="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$repo_root" || exit 1

dry_run=0

fail() {
  printf 'error: %s\n' "$*" >&2
  exit 1
}

parse_args() {
  for arg in "$@"; do
    case "$arg" in
      --dry-run) dry_run=1 ;;
      -h | --help)
        sed -n '3,6p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//'
        exit 0
        ;;
      *) fail "未知の引数: $arg" ;;
    esac
  done
}

# Nix の flake は git 管理下のファイルだけを store へ複製する。未追跡のままだと
# home.nix が参照するパスが store に存在せず「does not exist」で失敗する。
require_tracked_sources() {
  local untracked
  untracked="$(git ls-files --others --exclude-standard -- config nix scripts)"
  [ -n "$untracked" ] || return 0

  {
    printf '未追跡のファイルがあります。Nix flake は git 管理下のファイルだけを取り込むため、\n'
    printf 'このまま適用すると「does not exist」で失敗します。\n\n'
    printf '%s\n\n' "$untracked"
    printf '次を実行してから再実行してください:\n'
    printf '  git add %s\n' "$(printf '%s' "$untracked" | tr '\n' ' ')"
  } >&2
  exit 1
}

run_home_manager() {
  if [ "$dry_run" -eq 1 ]; then
    printf '==> nix run .#apply -- --dry-run\n'
    nix run .#apply -- --dry-run || fail 'Home Manager の dry-run が失敗しました'
  else
    printf '==> nix run .#apply\n'
    nix run .#apply || fail 'Home Manager の適用が失敗しました'
  fi
}

# checkout へリンクする home のファイル。「checkout 内のパス:home からの相対パス」。
# Nix store ではなく checkout へ張る。~/.zshrc を直接編集した変更やインストーラー
# の追記が、このリポジトリの差分として現れるようにするため。
home_links=(
  "zsh/zshrc:.zshrc"
  "aws/op-credential-process.sh:.aws/op-credential-process.sh"
)

# 既存のファイルは消さず、<元の名前>.pre-dotfiles へ退避してからリンクする。
link_home_files() {
  local entry src dest
  for entry in "${home_links[@]}"; do
    src="$repo_root/${entry%%:*}"
    dest="$HOME/${entry#*:}"
    [ -e "$src" ] || fail "リンク元がありません: $src"
    [ "$(readlink "$dest" 2>/dev/null)" = "$src" ] && continue

    if [ "$dry_run" -eq 1 ]; then
      printf '==> --dry-run のためリンクしません: %s -> %s\n' "$dest" "$src"
      continue
    fi

    if [ -e "$dest" ] || [ -L "$dest" ]; then
      [ -e "$dest.pre-dotfiles" ] && fail "退避先が既にあります: $dest.pre-dotfiles"
      mv "$dest" "$dest.pre-dotfiles" || fail "退避に失敗しました: $dest"
      printf '==> 既存のファイルを退避: %s.pre-dotfiles\n' "$dest"
    fi
    mkdir -p "$(dirname "$dest")" && ln -s "$src" "$dest" ||
      fail "リンクに失敗しました: $dest"
    printf '==> リンク: %s -> %s\n' "$dest" "$src"
  done
}

setup_mise() {
  if [ "$dry_run" -eq 1 ]; then
    printf '==> --dry-run のため mise のインストール/更新はしません\n'
    printf '    curl -fsSL https://mise.run | MISE_INSTALL_PATH="$HOME/.local/bin/mise" sh\n'
    return 0
  fi

  printf '==> mise を公式インストーラーでインストール/更新\n'
  curl -fsSL https://mise.run | MISE_INSTALL_PATH="$HOME/.local/bin/mise" sh ||
    fail 'mise のインストールに失敗しました'
}

# setup-agents.sh は home へリンクを張り、plugin を導入する。書き込まない実行は
# できないので、--dry-run では呼ばずに、実行する内容だけを表示する。
setup_agents() {
  if [ "$dry_run" -eq 1 ]; then
    printf '==> --dry-run のため scripts/setup-agents.sh は実行しません\n'
    return 0
  fi
  printf '==> エージェント設定を導入: scripts/setup-agents.sh\n'
  bash scripts/setup-agents.sh || fail 'エージェント設定の導入に失敗しました'
}

main() {
  parse_args "$@"
  require_tracked_sources
  run_home_manager
  link_home_files
  setup_mise
  setup_agents

  if [ "$dry_run" -eq 0 ]; then
    printf '\n完了しました。Claude Code を再起動すると permissions が有効になります。\n'
  fi
}

main "$@"
