#!/bin/bash

set -e

# Resolve the project from this script so startup also works from another directory.
cd "$(dirname "${BASH_SOURCE[0]}")"

# Load Ruby management directly; interactive zsh configuration cannot run in Bash.
chruby_prefix="$(brew --prefix chruby)"
# ShellCheck cannot resolve Homebrew's runtime-dependent installation path.
# shellcheck source=/dev/null
source "$chruby_prefix/share/chruby/chruby.sh"

# Activate correct Ruby version
chruby 3.4.1

# Install the locked dependencies into the same Ruby environment used to serve.
# Frozen mode prevents routine startup from silently changing dependency versions.
export BUNDLE_FROZEN=true
if ! bundle check; then
  bundle install
fi

# Layer local-only overrides (see _config_dev.yml) on the main config so rebuilds
# are faster. Pass --full to build everything the deployed site includes.
config="_config.yml,_config_dev.yml"
if [[ "${1:-}" == "--full" ]]; then
  config="_config.yml"
fi

# Serve locally; this does not publish the site.
exec bundle exec jekyll serve --host 127.0.0.1 --config "$config"
