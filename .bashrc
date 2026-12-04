# Interactive bash configuration. Linux only - Windows uses PowerShell.
#
# This file used to target Git Bash on Windows: it carried a `devshell`
# function that shelled out to cmd.exe, cygpath and vcvars64.bat, and pointed
# at a Visual Studio Enterprise path that did not match the BuildTools install
# the bootstrap actually performed. All of that is gone; `dev` in the
# PowerShell profile is the Windows equivalent.

# --- Homebrew -----------------------------------------------------------------
# Most CLI tools come from Homebrew on Linux, see bootstrap.sh. This sits above
# the interactive check so login shells running a command (`ssh host cmd`,
# `bash -lc`) find them too. The two paths are the installer's shared and
# per-user prefixes.
for _brew in /home/linuxbrew/.linuxbrew/bin/brew "$HOME/.linuxbrew/bin/brew"; do
  if [ -x "$_brew" ]; then
    eval "$("$_brew" shellenv)"
    break
  fi
done
unset _brew

# Skip everything when not interactive (prevents bind warnings in scripts).
case $- in
  *i*) ;;
  *) return ;;
esac

# --- history ------------------------------------------------------------------
shopt -s histappend
HISTCONTROL=ignoredups:erasedups
HISTSIZE=5000
HISTFILESIZE=10000

# --- completion ---------------------------------------------------------------
if [ -z "$DISABLE_BASH_COMPLETION" ]; then
  if [ -r /usr/share/bash-completion/bash_completion ]; then
    . /usr/share/bash-completion/bash_completion
  elif [ -r /etc/bash_completion ]; then
    . /etc/bash_completion
  fi
fi

# Ctrl+n / Ctrl+p cycle completion candidates (replaces Tab cycling).
bind 'set show-all-if-ambiguous on'
bind 'set menu-complete-display-prefix on'
bind '"\C-n":menu-complete'
bind '"\C-p":menu-complete-backward'

# --- fuzzy history ------------------------------------------------------------
# Ctrl+R through plain fzf, the fallback when atuin (bottom of this file) is
# missing. Mirrors powershell/functions/fzf-history.ps1;
# no module, no daemon, no database.
_fzf_history_widget() {
  local selected
  selected=$(
    HISTTIMEFORMAT= builtin history |
      fzf +s --tac --no-sort --query "$READLINE_LINE" --prompt='history> ' \
          --bind='ctrl-r:toggle-sort'
  ) || return
  READLINE_LINE=$(printf '%s' "$selected" | sed 's/^[[:space:]]*[0-9]\+[[:space:]]*//')
  READLINE_POINT=${#READLINE_LINE}
}

if command -v fzf >/dev/null 2>&1; then
  bind -x '"\C-r": _fzf_history_widget'
else
  bind '"\C-r": reverse-search-history'
fi

# --- modern replacements ------------------------------------------------------
# Mirrors powershell/functions/modern-cli.ps1. eza was tried and dropped: the
# Windows build hangs on any listing, and keeping the two shells identical is
# worth more than the colours.
alias ls='ls --color=auto'
alias la='ls -lAh --color=auto'

# ll: long listing without the owner and group columns.
#
#   -l  long listing        -g  hide the owner
#   -h  human-readable      -G  hide the group
#   -a  include dotfiles
#
# -g and -G are as close to "size, date, name" as ls gets on its own. The mode
# and link-count columns stay, because -l always prints them and there is no
# column-selection flag. Reformatting to drop them costs a second process and
# loses ls's colours, which is not worth it.
#
# powershell/functions/modern-cli.ps1 has the same two definitions.
alias ll='ls -lhgGa --color=auto'

# e: eva, the calculator. powershell/functions/modern-cli.ps1 has the same alias.
alias e='eva'

if command -v bat >/dev/null 2>&1; then
  # --paging=never so cat stays usable in pipelines instead of opening a pager.
  alias cat='bat --paging=never'
  alias batp='bat'
fi

# --- aliases and functions ----------------------------------------------------

envup() {
  local file="${1:-.env}"
  if [[ -f "$file" ]]; then
    set -a
    # shellcheck disable=SC1090
    source "$file"
    set +a
  else
    echo "envup: no $file found in $(pwd)" >&2
    return 1
  fi
}

# gl: pretty git log. Mirrors powershell/functions/git-shortcuts.ps1.
#   gl              -> current branch only
#   gl main         -> that branch only
#   gl main feat/x  -> those branches only
#   gl --all        -> anything else passes straight through to git log
gl() {
  local fmt='%C(bold blue)%h%C(reset) %C(bold green)%ad%C(reset)%C(red)%d%C(reset)%n  %s %C(dim white)(%an)%C(reset)'
  local common=(--graph --decorate --color --date=short --pretty=format:"$fmt")
  if [ $# -eq 0 ]; then
    # HEAD rather than --all, and it still resolves when detached.
    git log "${common[@]}" HEAD
  else
    git log "${common[@]}" "$@"
  fi
}

# Complete gl with branch names, local first then remote.
_gl_complete() {
  local cur="${COMP_WORDS[COMP_CWORD]}"
  local branches
  branches=$(
    git branch --format='%(refname:short)' 2>/dev/null
    git branch -r --format='%(refname:short)' 2>/dev/null
  )
  mapfile -t COMPREPLY < <(compgen -W "$branches" -- "$cur")
}
complete -F _gl_complete gl

# gs: short status.
gs() { git status --short "$@"; }

# ga: stage everything in the repo, from anywhere inside it.
# `:/` is git's top-level pathspec magic, so this reaches the repo root with no
# cd and no `git rev-parse --show-toplevel`.
ga() {
  if [ $# -eq 0 ]; then
    git add --all -- :/
  else
    git add --all -- "$@"
  fi
}

# Fuzzy navigation, matching the PowerShell functions of the same names.

# cb: fuzzy-pick a directory (recursive) and cd into it.
cb() {
  local sel
  sel=$(fd --type d | fzf) || return
  [ -n "$sel" ] && cd "$sel" || return
}

# cl: fuzzy-pick a file and cd to its containing directory.
cl() {
  local sel
  sel=$(fzf) || return
  [ -n "$sel" ] && cd "$(dirname "$sel")" || return
}

# ch: cd to the best-matching directory ONE level down. No picker, no recursion.
#
# cb/cl already cover "search everywhere and let me choose". ch is the other
# case: you know roughly what the child is called and just want to be there.
#
# Deterministic ranking - the same pattern in the same directory always
# resolves the same way:
#
#   0  name equals the pattern      ch nvim  -> ./nvim
#   1  name starts with it          ch nv    -> ./nvim
#   2  name contains it             ch onf   -> ./.config
#
# Only the BEST rank competes: an exact match always beats a prefix match, so
# `ch i3` goes to i3 and never offers i3status.
#
# The pattern is matched LITERALLY - every expansion below quotes "$lpat", so
# a `*` in the pattern is an ordinary character rather than a glob.
#
# On a tie within the best rank, fzf opens over just those candidates and Enter
# navigates. Without fzf it takes the first alphabetically.
#
# The `.*/` in the loop is what lets `ch conf` see .config at all.
#
# The PowerShell twin is powershell/functions/navigation.ps1. Keep them in sync.
ch() {
  local pattern=$1
  if [ -z "$pattern" ]; then echo "usage: ch <pattern>" >&2; return 2; fi

  local lpat=${pattern,,}
  local d name lname rank best_rank=99
  local -a matched=()

  for d in */ .*/; do
    [ -d "$d" ] || continue
    name=${d%/}
    case "$name" in .|..) continue ;; esac

    lname=${name,,}
    if   [ "$lname" = "$lpat" ];                then rank=0
    elif [ "${lname#"$lpat"}" != "$lname" ];    then rank=1
    elif [[ $lname == *"$lpat"* ]];             then rank=2
    else continue
    fi

    if   [ "$rank" -lt "$best_rank" ]; then best_rank=$rank; matched=("$name")
    elif [ "$rank" -eq "$best_rank" ]; then matched+=("$name")
    fi
  done

  case ${#matched[@]} in
    0) echo "ch: no directory here matching '$pattern'" >&2; return 1 ;;
    1) cd "${matched[0]}" || return ;;
    *)
      if ! command -v fzf >/dev/null 2>&1; then
        # No fzf: first alphabetically, so the result stays deterministic.
        mapfile -t matched < <(printf '%s\n' "${matched[@]}" | sort)
        cd "${matched[0]}" || return
        return
      fi
      local sel
      sel=$(printf '%s\n' "${matched[@]}" | sort |
            fzf --height 40% --reverse --prompt 'ch> ' \
                --header "${#matched[@]} matches for '$pattern'") || return
      [ -n "$sel" ] && cd "$sel" || return
      ;;
  esac
}

fvim() {
  local sel
  sel=$(rg --files --hidden --glob '!.git/*' | fzf) || return
  [ -n "$sel" ] && nvim "$sel"
}

n() { nvim .; }

# o [path]: oil file picker (.config/nvim_oil). Files open in their default app.
o() { NVIM_APPNAME=nvim_oil nvim "$@"; }

# --- prompt -------------------------------------------------------------------
# Native, no starship. See .config/prompt/prompt.sh; the PowerShell half is
# prompt.ps1 beside it and the two must render identically.
[ -r "$HOME/.config/prompt/prompt.sh" ] && . "$HOME/.config/prompt/prompt.sh"

# --- navigation ---------------------------------------------------------------
command -v zoxide >/dev/null 2>&1 && eval "$(zoxide init bash --cmd c)"

# --- history ------------------------------------------------------------------
# atuin takes Ctrl+R (and Up) over from the fzf widget above, which stays as
# the fallback when atuin is not installed. Kept after the prompt and zoxide:
# the bash-preexec it bundles wants to be the last thing to touch PROMPT_COMMAND.
command -v atuin >/dev/null 2>&1 && eval "$(atuin init bash)"

# --- machine-local overrides --------------------------------------------------
# Gitignored. Project shortcuts, proxies, credentials, uv's PATH shim.
[ -f "$HOME/.bashrc.local" ] && . "$HOME/.bashrc.local"
