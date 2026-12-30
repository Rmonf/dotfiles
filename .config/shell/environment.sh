# Añadir rutas al $PATH #
#########################

# Añade rutas al FINAL "$PATH:$d", aliases iguales serán sobreescritos por defaults (pacman, ls...)

add_paths() {
  for d in "$@"; do
    [ -d "$d" ] || continue
    case ":$PATH:" in *":$d:"*) ;; *) PATH="$PATH:$d" ;; esac
  done
  export PATH
}

add_paths ~/.local/bin
