# Declarative package-manager IDs shared by parsing and completion.
typeset -ga _ZSH_UPKG_MANAGERS=(
  apt dnf pacman paru brew flatpak nix npm
)

# Presence-only detection shared by upkg and its --only/--skip completion. It
# looks commands up and never runs a package manager, so Tab stays cheap.
# Sets reply to id:active or id:alternate entries in upkg's order: the first
# distro manager found is active and later ones are alternates.
_zsh_upkg_detect_reply() {
  emulate -L zsh

  local manager
  integer have_distro=0
  reply=()

  for manager in paru pacman apt dnf; do
    command -v "$manager" >/dev/null 2>&1 || continue
    if (( have_distro )); then
      reply+=( "${manager}:alternate" )
    else
      reply+=( "${manager}:active" )
      have_distro=1
    fi
  done
  command -v brew >/dev/null 2>&1 && reply+=( brew:active )
  command -v flatpak >/dev/null 2>&1 && reply+=( flatpak:active )
  command -v nix >/dev/null 2>&1 && (( $+functions[npkg] )) && reply+=( nix:active )
  command -v npm >/dev/null 2>&1 && reply+=( npm:active )
  return 0
}
