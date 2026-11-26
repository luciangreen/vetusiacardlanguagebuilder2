#!/usr/bin/env bash
# Starts the folder loader REPL (see load.pl).
DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
exec swipl -q -g folder_repl -t halt "$DIR/load.pl"
