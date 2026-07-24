#!/bin/sh

set -eu

repository_directory=$(CDPATH= cd "$(dirname "$0")/.." && pwd)
temporary_directory=$(mktemp -d)
trap 'rm -rf "$temporary_directory"' EXIT HUP INT TERM

install_directory="$temporary_directory/install"
conflicting_path="$install_directory/launchmate"
mkdir -p "$conflicting_path"

if LAUNCHMATE_INSTALL_DIR="$install_directory" \
    "$repository_directory/install.sh" >/dev/null 2>&1
then
    exit 1
fi

test -d "$conflicting_path"
test -z "$(find "$conflicting_path" -mindepth 1 -print -quit)"
