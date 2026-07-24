#!/bin/sh

set -eu

repository_directory=$(CDPATH= cd "$(dirname "$0")/.." && pwd)
temporary_directory=$(mktemp -d)
trap 'rm -rf "$temporary_directory"' EXIT HUP INT TERM

LAUNCHMATE_INSTALL_DIR="$temporary_directory/bin" "$repository_directory/install.sh"

installed_binary="$temporary_directory/bin/launchmate"
test -x "$installed_binary"

case $("$installed_binary" --help) in
    *"USAGE: launchmate"*) ;;
    *) exit 1 ;;
esac
