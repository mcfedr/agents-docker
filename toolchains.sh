# /etc/profile resets PATH in login shells, so put the image's PATH back. zsh has its own setup in ~/.zshrc.
case ":$PATH:" in
    *:/home/linuxbrew/.linuxbrew/bin:*) ;;
    *) . /etc/image-path.sh ;;
esac
export PATH="$HOME/.local/bin:$HOME/.cargo/bin:$PATH"
if [ -n "$BASH_VERSION" ]; then
    # Nested scripts keep the version their parent shell picked. fnm leaves a symlink per shell, so those go in /tmp.
    if [ -z "$FNM_MULTISHELL_PATH" ]; then
        export FNM_VERSION_FILE_STRATEGY=recursive FNM_COREPACK_ENABLED=true
        eval "$(XDG_STATE_HOME=/tmp fnm env --use-on-cd --log-level error --shell bash)" >/dev/null
    else
        export PATH="$FNM_MULTISHELL_PATH/bin:$PATH"
    fi
fi
