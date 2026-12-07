#!/bin/sh
# Install setuid helpers at boot.
#
# unix_chkpwd: pam_unix shells out to /run/wrappers/bin/unix_chkpwd for
# unprivileged password checks. Resolve the profile symlink before copying so
# the installed helper is a real setuid binary, not a symlink into /nix/store.
#
# su/passwd/sudo: mode bits are not preserved reliably by git or rsync, so
# fix them on boot as well.
set -eu

profile=/nix/var/nix/profiles/desktop/bin/unix_chkpwd
if [ -e "$profile" ]; then
    src=$(readlink -f "$profile")
    mkdir -p /run/wrappers/bin
    install -m 4755 -o root -g root "$src" /run/wrappers/bin/unix_chkpwd
fi

[ -e /usr/local/bin/su ] && chmod 4755 /usr/local/bin/su
[ -e /usr/local/bin/passwd ] && chmod 4755 /usr/local/bin/passwd
[ -e /usr/bin/sudo ] && chmod 4755 /usr/bin/sudo

chmod 755 /etc/ssh 2>/dev/null || true
for key in /etc/ssh/ssh_host_*_key; do
    [ -e "$key" ] && chmod 600 "$key"
done
