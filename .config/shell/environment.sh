# Añadir rutas al $PATH #
#########################

# Añade rutas al FINAL "$PATH:$d", aliases iguales serán sobreescritos por defaults (pacman, ls...)
add_paths() {
  for d in "$@"; do
    [[ -d "$d" && ! "$PATH" =~ (^|:)$d(:|$) ]] && PATH="$PATH:$d"
  done
}

add_paths ~/.local/bin
