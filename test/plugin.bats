#!/usr/bin/env bats

setup() {
  export PLUGIN_PATH="$BATS_TEST_DIRNAME/../ez-compinit.plugin.zsh"
  # Keep dump files out of the real home and cache.
  export HOME=$BATS_TEST_TMPDIR XDG_CACHE_HOME=$BATS_TEST_TMPDIR/cache
  unset ZSH_COMPDUMP
  # A relative dump path must not land in the repo.
  cd "$BATS_TEST_TMPDIR"
  # Plain compinit aborts on insecure fpath dirs or their parents, which some CI
  # runners have. Keep only the dirs compaudit passes on their own.
  export SECURE_FPATH='autoload +X -Uz compaudit; typeset -a keep; for d in $fpath; do (fpath=($d); [[ -z "$(compaudit 2>/dev/null)" ]]) && keep+=($d); done; fpath=($keep)'
}

@test "compdef calls made before compinit are replayed after it" {
  run zsh -fc '
    source "$PLUGIN_PATH"
    _foo() { : }
    compdef _foo foo
    (( $+_comps )) && exit 1
    compinit -u -D
    [[ $_comps[foo] == _foo ]] || exit 2
    (( ! $+__compdef_queue )) || exit 3
  '

  [ "$status" -eq 0 ]
}

@test "calling compinit yourself removes the precmd hook" {
  run zsh -fc '
    source "$PLUGIN_PATH"
    [[ -n ${precmd_functions[(r)run-compinit]} ]] || exit 1
    compinit -u -D
    [[ -z ${precmd_functions[(r)run-compinit]} ]] || exit 2
  '

  [ "$status" -eq 0 ]
}

@test "run-compinit writes the dump to the XDG cache by default" {
  run zsh -fc '
    eval "$SECURE_FPATH"
    source "$PLUGIN_PATH"
    run-compinit
    [[ -s $XDG_CACHE_HOME/zsh/zcompdump ]] || exit 1
    [[ -z ${precmd_functions[(r)run-compinit]} ]] || exit 2
  '

  [ "$status" -eq 0 ]
}

@test "run-compinit writes the dump to ZSH_COMPDUMP when set" {
  run zsh -fc '
    eval "$SECURE_FPATH"
    ZSH_COMPDUMP=$HOME/custom/dump
    source "$PLUGIN_PATH"
    run-compinit
    [[ -s $HOME/custom/dump ]]
  '

  [ "$status" -eq 0 ]
}

@test "use-cache reuses a fresh dump, and -f rebuilds it" {
  run zsh -fc '
    zstyle ":plugin:ez-compinit" use-cache yes
    source "$PLUGIN_PATH"
    run-compinit
    print "# marker" >> $XDG_CACHE_HOME/zsh/zcompdump
  '
  [ "$status" -eq 0 ]

  run zsh -fc '
    zstyle ":plugin:ez-compinit" use-cache yes
    source "$PLUGIN_PATH"
    run-compinit
    grep -q "^# marker" $XDG_CACHE_HOME/zsh/zcompdump || exit 1
    run-compinit -f
    ! grep -q "^# marker" $XDG_CACHE_HOME/zsh/zcompdump || exit 2
  '
  [ "$status" -eq 0 ]
}

@test "each built-in compstyle loads cleanly" {
  run zsh -fc '
    source "$PLUGIN_PATH"
    for style in gremlin ohmy prez zshzoo; do
      compstyle $style || exit 1
    done
  '

  [ "$status" -eq 0 ]
  [ -z "$output" ]
}

@test "the compstyle zstyle picks the style at load" {
  run zsh -fc '
    zstyle ":plugin:ez-compinit" compstyle zshzoo
    source "$PLUGIN_PATH"
    zstyle -s ":completion:x:descriptions" format fmt
    [[ $fmt == *"-- %d --"* ]]
  '

  [ "$status" -eq 0 ]
}

@test "compstyle off sets no completion styles" {
  run zsh -fc '
    zstyle ":plugin:ez-compinit" compstyle off
    source "$PLUGIN_PATH"
    ! zstyle -s ":completion:x:descriptions" format fmt
  '

  [ "$status" -eq 0 ]
}

@test "compstyle_format strips prompt attributes only inside fzf-tab" {
  run zsh -fc '
    source "$PLUGIN_PATH"
    fmt=" %B%F{blue}-- %d (errors: %e) --%f%b %K{red}x%k"
    compstyle_format $fmt
    [[ $reply == $fmt ]] || exit 1
    IN_FZF_TAB=1 compstyle_format $fmt
    [[ $reply == " -- %d (errors: %e) -- x" ]] || { print -r -- ${(q+)reply}; exit 2 }
  '

  [ "$status" -eq 0 ]
}

@test "zshzoo and prez formats have no colors inside fzf-tab" {
  run zsh -fc '
    source "$PLUGIN_PATH"
    for style in zshzoo prez; do
      compstyle $style
      for tag in corrections descriptions messages warnings default; do
        zstyle -s ":completion:x:$tag" format fmt
        [[ $fmt == *%F* ]] || exit 1
        IN_FZF_TAB=1 zstyle -s ":completion:x:$tag" format fmt
        [[ $fmt != *%[Ff]* ]] || { print -r -- "$style $tag ${(q+)fmt}"; exit 2 }
      done
    done
  '

  [ "$status" -eq 0 ]
}

@test "run-compinit expands a quoted tilde in ZSH_COMPDUMP" {
  run zsh -fc '
    eval "$SECURE_FPATH"
    ZSH_COMPDUMP="~/custom/dump"
    source "$PLUGIN_PATH"
    run-compinit
    [[ -s $HOME/custom/dump ]] || exit 1
    [[ ! -e "$PWD/~" ]] || exit 2
  '

  [ "$status" -eq 0 ]
}
