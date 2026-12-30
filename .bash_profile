#
# ~/.bash_profile
#

[[ -f ~/.bashrc ]] && . ~/.bashrc

# Auto launch hyprland via uwsm when logging in tty1 (uncomment if ever dropping greetd)
#if uwsm check may-start; then
#  exec uwsm start hyprland-uwsm.desktop
#fi


# Added by Antigravity CLI installer
export PATH="/home/rmonf/.local/bin:$PATH"
