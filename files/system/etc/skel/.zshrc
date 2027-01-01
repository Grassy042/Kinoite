# Default interactive shell configuration. Copied only for new users.
[[ -o interactive ]] || return
autoload -Uz compinit
compinit
HISTFILE="$HOME/.zsh_history"
HISTSIZE=10000
SAVEHIST=10000
setopt SHARE_HISTORY HIST_IGNORE_DUPS
alias ll='ls -lah'
if [[ -t 1 && -z "${SSH_CONNECTION:-}" ]]; then fastfetch; fi
eval "$(starship init zsh)"
for f in /usr/share/zsh-autosuggestions/zsh-autosuggestions.zsh /usr/share/zsh/plugins/zsh-autosuggestions/zsh-autosuggestions.zsh; do
    if [[ -r "$f" ]]; then source "$f"; break; fi
done
for f in /usr/share/zsh-syntax-highlighting/zsh-syntax-highlighting.zsh /usr/share/zsh/plugins/zsh-syntax-highlighting/zsh-syntax-highlighting.zsh; do
    if [[ -r "$f" ]]; then source "$f"; break; fi
done
