#!/bin/sh
# Runs in a floating Rex pane opened by the dot_cd_popup action: a minimal zsh whose working directory on exit is the
# target, handed to the dot_cd_all_panes action. Exiting with `q` aborts and changes nothing.
set -eu

out=$(mktemp)
zdot=$(mktemp -d)
trap 'rm -rf "$out" "$zdot"' EXIT

# Throwaway ZDOTDIR with no .zshenv and a minimal .zshrc, so of the real startup files only ~/.zshrc_aliases runs.
# compinit provides the compdef it calls. fzf-tab is sourced from zinit's clone, after fzf, so it owns Tab as in the
# regular shell.
cat >"$zdot/.zshrc" <<'ZSHRC'
bindkey -v
PROMPT='%F{yellow}%~%f: '
autoload -Uz compinit && compinit -C
(( $+commands[fzf] )) && eval "$(fzf --zsh)" && bindkey '^E' fzf-cd-widget
(( $+commands[zoxide] )) && eval "$(zoxide init zsh)"
zstyle ':completion:*' matcher-list 'm:{a-z}={A-Za-z}'
zstyle ':completion:*' menu no
zstyle ':fzf-tab:complete:cd:*' fzf-preview 'ls --color $realpath'
fzf_tab=${XDG_DATA_HOME:-$HOME/.local/share}/zinit/plugins/Aloxaf---fzf-tab/fzf-tab.plugin.zsh
[[ -r $fzf_tab ]] && source $fzf_tab
source "$HOME/.zshrc_aliases"
zshexit() { print -r -- $PWD >| $CD_ALL_PANES_OUT }
q() { CD_ALL_PANES_OUT=/dev/null; exit }
ZSHRC

ZDOTDIR=$zdot CD_ALL_PANES_OUT=$out zsh -i || true

target=$(cat "$out")
[ -n "$target" ] && [ -d "$target" ] || exit 0

# -b because `rex do` acts on the focused block by default, which is in another tab once focus has left the popup.
# shellcheck disable=SC1010 # `do` is the rex subcommand
rex do -b "$REX_BLOCK" dot_cd_all_panes "dir=$target"
