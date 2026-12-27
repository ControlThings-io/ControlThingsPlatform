#!/bin/bash
# Make the 1Password RPM work in an image. Run as root while building:
#   prepare  before the RPM is installed
#   finish   after it is installed
# The RPM installs to /opt, which is /var/opt here. Image updates do not replace
# /var, so its files are redirected to /usr/lib/1Password and a tmpfiles.d link
# restores /opt/1Password at boot. Any failure stops the image build.
set -euo pipefail

app_dir=/usr/lib/1Password
opt_link=/var/opt/1Password

# Helper programs are setgid to these groups. Fixed IDs keep file ownership valid
# across builds, and are far above IDs given to user accounts. /usr/lib/group is
# read on every machine; /etc/group additions do not reach existing installations.
groups=(onepassword:31001 onepassword-mcp:31002)

case "${1:-}" in
prepare)
    for entry in "${groups[@]}"; do
        name=${entry%:*} gid=${entry#*:}
        if getent group "$name" >/dev/null || getent group "$gid" >/dev/null; then
            echo "Group $name or ID $gid already exists; review configure-1password.sh." >&2
            exit 1
        fi
        printf '%s:x:%s:\n' "$name" "$gid" >> /usr/lib/group
    done
    test ! -e "$app_dir"
    test ! -e "$opt_link"
    mkdir -p "$app_dir" /var/opt
    ln -s "$app_dir" "$opt_link"
    ;;
finish)
    # The RPM adds an enabled copy of our disabled repository definition.
    rm /etc/yum.repos.d/1password.repo
    # Catch upstream installer changes that would leave a broken application.
    test -L "$opt_link"
    test -x "$app_dir/1password"
    test "$(stat -c '%u:%a' "$app_dir/chrome-sandbox")" = 0:4755
    test "$(stat -c '%g:%a' "$app_dir/1Password-BrowserSupport")" = 31001:2755
    test "$(stat -c '%g:%a' "$app_dir/1password-mcp")" = 31002:2755
    test -f /usr/share/polkit-1/actions/com.1password.1Password.policy
    for entry in "${groups[@]}"; do
        # The RPM must have used the groups above instead of creating its own.
        if grep -q "^${entry%:*}:" /etc/group; then
            echo "1Password created its own ${entry%:*} group." >&2
            exit 1
        fi
    done
    # Aurora ships no /var/opt; tmpfiles.d creates it and the link at boot.
    rm "$opt_link"
    rmdir --ignore-fail-on-non-empty /var/opt
    ;;
*)
    echo "Usage: $0 prepare|finish" >&2
    exit 2
    ;;
esac
