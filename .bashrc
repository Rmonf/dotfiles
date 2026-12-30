#
# ~/.bashrc
#

#  DEFAULTS  #
##############

# If not running interactively, don't do anything
[[ $- != *i* ]] && return

alias ls='ls --color=auto'
alias grep='grep --color=auto'

#PS1='[\u@\h \W]\$ '

#
####

PS1="\[\e[1;37m\]\u@\h \[\e[1;34m\]\w\n\[\e[37m\]\$ \[\e[33m\]❯\[\e[0m\] "

#  LOAD FILES  #
################

# Add secret.sh if existent
if [ -f ~/.config/shell/secret.sh ]; then
    source ~/.config/shell/secret.sh
fi
# Add environment.sh if existent
if [ -f ~/.config/shell/environment.sh ]; then
    source ~/.config/shell/environment.sh
fi

#  ALIASES  #
#############

# Shortcut to dotfiles repo
alias dotfiles='/usr/bin/git --git-dir="$HOME/.dotfiles/" --work-tree="$HOME"'

# Connect to UPClink via openfortivpn. Needs sudo
alias upclink="sudo openfortivpn myupclink.upc.edu:443 --saml-login"

# Reboot once into Windows immediately
alias windows="sudo efibootmgr --bootnext 0000 && systemctl reboot"

#  FUNCTIONS  #
###############

# Quickly update dotfiles
dotfiles-upd() {
    dotfiles add -u
    if dotfiles diff --cached --quiet; then
        echo "Nothing to commit."
        return 0
    fi
    dotfiles status --short
    echo
    dotfiles diff --cached --stat
    echo
    read -p "Press Enter to commit & push, Ctrl+C to cancel"
    dotfiles commit -m "update: $(date '+%Y-%m-%d %H:%M')" && dotfiles push
}

# Official function for yazi to drop you off at its latest terminal
function y() {
	local tmp cwd; tmp="$(mktemp -t "yazi-cwd.XXXXXX")"
	command yazi "$@" --cwd-file="$tmp"
	IFS= read -r -d '' cwd < "$tmp"
	[ "$cwd" != "$PWD" ] && [ -d "$cwd" ] && builtin cd -- "$cwd" || builtin true
	command rm -f -- "$tmp"
}


# Added by Antigravity CLI installer
export PATH="/home/rmonf/.local/bin:$PATH"

# Activate mise (per-folder tool versions) if installed
command -v mise >/dev/null && eval "$(mise activate bash)"
