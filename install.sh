#!/bin/sh

set -eu

repository_directory=$(CDPATH= cd "$(dirname "$0")" && pwd)
install_directory=${LAUNCHMATE_INSTALL_DIR:-"$HOME/.local/bin"}
installed_binary="$install_directory/launchmate"

if ! command -v swift >/dev/null 2>&1; then
    echo "error: Swift is required to build LaunchMate" >&2
    exit 1
fi

cd "$repository_directory"
swift build -c release
mkdir -p "$install_directory"
if [ -d "$installed_binary" ]; then
    echo "error: installation path is a directory: $installed_binary" >&2
    exit 1
fi
candidate_binary=$(mktemp "$install_directory/.launchmate.XXXXXX")
trap 'rm -f "$candidate_binary"' EXIT HUP INT TERM
install -m 755 .build/release/launchmate "$candidate_binary"
"$candidate_binary" --help >/dev/null
mv -f "$candidate_binary" "$installed_binary"

echo "LaunchMate installed at $installed_binary"
case ":$PATH:" in
    *":$install_directory:"*) ;;
    *) echo "Add $install_directory to PATH to run launchmate directly." ;;
esac
