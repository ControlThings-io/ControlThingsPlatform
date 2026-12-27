#!/bin/bash
# Fail if the login screen or Plasma desktop cannot resolve its library symbols.
# RPM dependencies do not detect mismatched KDE Frameworks versions because the
# libraries share one soname. Read-only; run in the image after package changes.
# This covers linked libraries, not QML content or graphical startup.
set -euo pipefail

libdir=$(rpm --eval '%{_libdir}')
# Match any Qt/KDE Frameworks major version; an unmatched pattern fails below.
targets=(
    /usr/libexec/plasma-login-greeter
    /usr/bin/plasma-login-wallpaper
    /usr/bin/plasmashell
    /usr/bin/kwin_wayland
    "$libdir"/qt[0-9]*/qml/org/kde/plasma/core/libcorebindingsplugin.so
    "$libdir"/libKF[0-9]*.so.[0-9]*
)

failed=0
for target in "${targets[@]}"; do
    # A missing target means the base layout changed and this check needs review.
    if [[ ! -e "$target" ]]; then
        echo "Desktop library check: missing $target" >&2
        failed=1
        continue
    fi
    # ldd reports unresolved symbols without a dependable exit status.
    output=$(ldd -r "$target" 2>&1) || failed=1
    if problems=$(grep -E 'undefined symbol|symbol lookup error|not found' <<< "$output"); then
        printf 'Desktop library check: %s\n%s\n' "$target" "$problems" >&2
        failed=1
    fi
done

if (( failed )); then
    echo "Desktop libraries are mismatched; refusing to continue." >&2
    exit 1
fi
echo "Desktop library check passed (${#targets[@]} files)."
