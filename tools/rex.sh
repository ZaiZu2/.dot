# shellcheck shell=sh
deps_rex() {
  echo ''
}

is_installed_rex() {
  command -v rex >/dev/null 2>&1
}

install_rex() {
  if [ "$OS" != 'darwin' ]; then
    # Rex has no Linux client, so there is nothing to install for the setup
    warn 'The Rex setup is macOS only, nothing installed'
    return 0
  fi

  # The cask also links the `rex` CLI into the Homebrew prefix
  brew install --cask rex-app || {
    fail "Failed to install Rex"
    return 1
  }

  # The config is symlinked by `dot link`; a failure here leaves Rex installed, only unconfigured
  rex config reload || warn "Failed to reload the Rex config"
  # shellcheck disable=SC1010 # `do` is the rex subcommand
  rex do dot_apply_settings || warn "Failed to apply the Rex settings"
}
