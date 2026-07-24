#!/bin/sh

set -eu

repository_directory=$(CDPATH= cd "$(dirname "$0")/.." && pwd)
temporary_directory=$(mktemp -d)
trap 'rm -rf "$temporary_directory"' EXIT HUP INT TERM

install_directory="$temporary_directory/install"
fake_commands_directory="$temporary_directory/fake-commands"
mkdir -p "$install_directory" "$fake_commands_directory"

existing_binary="$install_directory/launchmate"
printf '%s\n' '#!/bin/sh' 'echo "existing launchmate"' > "$existing_binary"
chmod +x "$existing_binary"

cat > "$fake_commands_directory/install" <<'SCRIPT'
#!/bin/sh
for argument in "$@"; do
    destination=$argument
done
printf '%s\n' '#!/bin/sh' 'exit 9' > "$destination"
chmod +x "$destination"
SCRIPT
chmod +x "$fake_commands_directory/install"

if PATH="$fake_commands_directory:$PATH" \
    LAUNCHMATE_INSTALL_DIR="$install_directory" \
    "$repository_directory/install.sh" >/dev/null 2>&1
then
    exit 1
fi

test "$("$existing_binary")" = "existing launchmate"
