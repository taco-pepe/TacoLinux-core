#!/bin/sh
set -eu

# Builds a bootable 5GB TacoLinux raw disk image from rootfs/.
#
# Usage:
#   sudo ./scripts/make-image.sh [output.img] [rootfs_dir] [kernel] [initramfs]
#
# Defaults:
#   output.img  = ./tacolinux.img
#   rootfs_dir  = ./rootfs
#   kernel      = ./bootstrap/bzImage
#   initramfs   = ./bootstrap/initramfs.img
#
# The image is an MBR-partitioned ext4 disk with BIOS GRUB installed.
# It boots in read-write mode (kernel cmdline uses rw).

OUT="${1:-./tacolinux.img}"
ROOTFS="${2:-./rootfs}"
KERNEL="${3:-./bootstrap/bzImage}"
INITRAMFS="${4:-./bootstrap/initramfs.img}"

SIZE_MB=5120
MNT="$(mktemp -d /tmp/tacoimg.XXXXXX)"
LOOP=""

cleanup() {
    set +e
    if mountpoint -q "$MNT/dev"; then umount "$MNT/dev"; fi
    if mountpoint -q "$MNT/proc"; then umount "$MNT/proc"; fi
    if mountpoint -q "$MNT/sys"; then umount "$MNT/sys"; fi
    if mountpoint -q "$MNT"; then umount "$MNT"; fi
    if [ -n "$LOOP" ]; then losetup -d "$LOOP" 2>/dev/null; fi
    rmdir "$MNT" 2>/dev/null
}
trap cleanup EXIT INT TERM

for cmd in truncate sfdisk losetup mkfs.ext4 mount umount cp grub-install blkid openssl; do
    command -v "$cmd" >/dev/null 2>&1 || { echo "missing required command: $cmd" >&2; exit 1; }
done

[ -d "$ROOTFS" ] || { echo "rootfs not found: $ROOTFS" >&2; exit 1; }
[ -f "$KERNEL" ] || { echo "kernel not found: $KERNEL" >&2; exit 1; }
[ -f "$INITRAMFS" ] || { echo "initramfs not found: $INITRAMFS" >&2; exit 1; }

echo "==> creating ${SIZE_MB}MB image: $OUT"
rm -f "$OUT"
truncate -s "${SIZE_MB}M" "$OUT"

echo "==> partitioning (MBR, single bootable ext4)"
printf 'label: dos\n,,L,*\n' | sfdisk "$OUT"

echo "==> attaching loop device"
LOOP="$(losetup --find --show --partscan "$OUT")"
PART="${LOOP}p1"
[ -b "$PART" ] || { echo "partition node not found: $PART" >&2; exit 1; }

echo "==> formatting ext4"
mkfs.ext4 -F -L tacolinux "$PART"

echo "==> mounting"
mount "$PART" "$MNT"

echo "==> copying rootfs"
cp -a -- "$ROOTFS/." "$MNT/"

echo "==> fixing ownership/permissions"
chown -R root:root "$MNT"
[ -d "$MNT/home/taco" ] && chown -R 1000:1000 "$MNT/home/taco"
[ -e "$MNT/usr/bin/sudo" ] && chmod 4755 "$MNT/usr/bin/sudo"
[ -e "$MNT/usr/local/bin/su" ] && chmod 4755 "$MNT/usr/local/bin/su"
[ -e "$MNT/usr/local/bin/passwd" ] && chmod 4755 "$MNT/usr/local/bin/passwd"
[ -e "$MNT/etc/shadow" ] && chmod 640 "$MNT/etc/shadow"

echo "==> installing kernel and initramfs"
mkdir -p "$MNT/boot"
cp -f -- "$KERNEL" "$MNT/boot/bzImage"
cp -f -- "$INITRAMFS" "$MNT/boot/initramfs.img"

echo "==> setting default passwords (root:PASSWD taco:PASSWD) and machine-id"
# SHA-512 hashes for the default accounts.
ROOT_HASH="$(openssl passwd -6 PASSWD)"
TACO_HASH="$(openssl passwd -6 PASSWD)"
awk -F: -v r="$ROOT_HASH" -v t="$TACO_HASH" 'BEGIN{OFS=":"}
  $1=="root"{ $2=r }
  $1=="taco"{ $2=t }
  { print }' "$MNT/etc/shadow" > "$MNT/etc/shadow.new"
cat "$MNT/etc/shadow.new" > "$MNT/etc/shadow"
rm -f "$MNT/etc/shadow.new"
chmod 640 "$MNT/etc/shadow"
: > "$MNT/etc/machine-id"

echo "==> writing fstab"
UUID="$(blkid -s UUID -o value "$PART")"
cat > "$MNT/etc/fstab" <<EOF
UUID=$UUID  /  ext4  defaults,noatime  0 1
EOF

echo "==> installing BIOS GRUB"
mkdir -p "$MNT/boot/grub"
cat > "$MNT/boot/grub/grub.cfg" <<EOF
set timeout=3
set default=0

menuentry "TacoLinux" {
    search --no-floppy --fs-uuid --set=root $UUID
    linux /boot/bzImage root=UUID=$UUID rw rootfstype=ext4 console=ttyS0,115200 console=tty0
    initrd /boot/initramfs.img
}
EOF
grub-install --target=i386-pc --boot-directory="$MNT/boot" "$LOOP"

echo "==> generating locale data (en_US.UTF-8)"
if command -v localedef >/dev/null 2>&1 && [ -d /usr/share/i18n/locales ]; then
    mkdir -p "$MNT/usr/lib/locale"
    TMPLOC="$(mktemp -d /tmp/tacolocale.XXXXXX)"
    mkdir -p "$TMPLOC/usr/lib/locale" "$TMPLOC/usr/lib64/locale"
    I18NPATH=/usr/share/i18n localedef --prefix="$TMPLOC" -i en_US -f UTF-8 en_US.UTF-8 || true
    I18NPATH=/usr/share/i18n localedef --prefix="$TMPLOC" -f UTF-8 -i POSIX C.UTF-8 2>/dev/null || true
    # Copy compiled locales/archives from either lib or lib64.
    for d in "$TMPLOC/usr/lib/locale" "$TMPLOC/usr/lib64/locale"; do
        if [ -d "$d" ]; then
            cp -a "$d/." "$MNT/usr/lib/locale/" 2>/dev/null || true
        fi
    done
    rm -rf "$TMPLOC"
    if [ ! -e "$MNT/usr/lib/locale/locale-archive" ] && [ ! -d "$MNT/usr/lib/locale/en_US.utf8" ]; then
        echo "    (warning: locale generation failed; C/POSIX fallback will be used)"
    fi
else
    echo "    (skipped: localedef or host i18n data not available)"
fi

sync
echo "==> unmounting"
umount "$MNT"
losetup -d "$LOOP"
LOOP=""

echo "==> done: $OUT"
echo "    boot (BIOS, fast): qemu-system-x86_64 -enable-kvm -cpu host -smp 2 -m 1024 -drive file=$OUT,format=raw,if=virtio -display gtk"
echo "    boot (BIOS, compat): qemu-system-x86_64 -m 1024 -drive file=$OUT,format=raw -display gtk"
