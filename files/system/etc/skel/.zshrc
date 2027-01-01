# Personal Kinoite interactive defaults; copied for new accounts only.
[[ -o interactive ]] || return
autoload -Uz compinit
compinit
HISTFILE="$HOME/.zsh_history"
HISTSIZE=10000
SAVEHIST=10000
setopt COMPLETE_IN_WORD APPEND_HISTORY SHARE_HISTORY HIST_IGNORE_DUPS AUTO_CD
unsetopt NOMATCH
alias ll='ls -lah'

if (( $+commands[starship] )); then
    eval "$(starship init zsh)"
fi
for f in /usr/share/zsh-autosuggestions/zsh-autosuggestions.zsh /usr/share/zsh/plugins/zsh-autosuggestions/zsh-autosuggestions.zsh; do
    if [[ -r "$f" ]]; then source "$f"; break; fi
done
if [[ -r /usr/share/fzf/shell/key-bindings.zsh ]]; then
    source /usr/share/fzf/shell/key-bindings.zsh
elif (( $+commands[fzf] )); then
    source <(fzf --zsh)
fi

bindkey '^[[1;5D' backward-word
bindkey '^[[1;5C' forward-word
bindkey '^H' backward-kill-word
bindkey '^[[3;5~' kill-word
bindkey '^[[3~' delete-char
bindkey -M emacs '^[[3;3~' kill-word

if [[ -t 1 && -z "${SSH_CONNECTION:-}" ]] && (( $+commands[fastfetch] )); then
    fastfetch
fi
# Syntax highlighting must follow all keybindings and other interactive plugins.
for f in /usr/share/zsh-syntax-highlighting/zsh-syntax-highlighting.zsh /usr/share/zsh/plugins/zsh-syntax-highlighting/zsh-syntax-highlighting.zsh; do
    if [[ -r "$f" ]]; then source "$f"; break; fi
done
unset f
