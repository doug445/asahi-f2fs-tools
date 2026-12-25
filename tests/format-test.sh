#!/usr/bin/bash
#
# asahi-f2fs-tools — F2FS on ARM64 Linux with 16 KiB pages
# https://github.com/doug445/asahi-f2fs-tools
#
# Copyright (c) 2026 Will MacKinnon
# SPDX-License-Identifier: MIT
#
# Permission is hereby granted, free of charge, to any person obtaining a copy
# of this software and associated documentation files (the "Software"), to deal
# in the Software without restriction, including without limitation the rights
# to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
# copies of the Software, and to permit persons to whom the Software is
# furnished to do so, subject to the following conditions:
#
# The above copyright notice and this permission notice shall be included in all
# copies or substantial portions of the Software.
#
# THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
# IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
# FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
# AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
# LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
# OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
# SOFTWARE.
#
# format-test.sh — run f2fsformat and f2fsfsck for real, on two throwaway disks.
#
#   CI=true tests/format-test.sh [--no-luks] TARGET FIRMWARE
#
# BOTH DISKS ARE ERASED. TARGET is formatted, plain and encrypted. FIRMWARE is
# partitioned like the SD card of a Raspberry Pi whose / has moved to another
# disk: a FAT partition mounted on /boot/firmware and the old root beside it.
# f2fsformat must never offer either. It needs 600 MiB, TARGET 300 MiB.
#
# It refuses to start unless CI=true. Run it only in CI or a throwaway VM, as
# a normal user with passwordless sudo. The encrypted half needs 4 GiB of free
# RAM; --no-luks leaves it out. $F2FSFORMAT and $F2FSFSCK are the scripts under
# test (default: the ones in this clone).
set -euo pipefail

die() { printf 'format-test: %s\n' "$*" >&2; exit 2; }

[[ ${CI:-} == true ]] || die "this erases two disks — only in CI or a throwaway VM, with CI=true"
[[ ${EUID} -ne 0 ]] || die "run as a normal user"
sudo -n true || die "needs passwordless sudo"
sudo -n -v || die "sudo -v asks for a password: every sudo rule for this user must be NOPASSWD"
self=$(readlink -f "$0")
here=${self%/*}
export F2FSFORMAT=${F2FSFORMAT:-${here%/*}/f2fsformat}
F2FSFSCK=${F2FSFSCK:-${here%/*}/f2fsfsck}

luks=1
if [[ ${1:-} == --no-luks ]]; then luks=0; shift; fi
[[ $# -eq 2 && $1 != "$2" ]] || die "usage: CI=true $0 [--no-luks] TARGET FIRMWARE"
target=$1 firmware=$2
for d in "${target}" "${firmware}"; do
    [[ -b ${d} ]] || die "${d} is not a block device"
    tree=$(lsblk -nro TYPE "${d}")
    [[ ${tree} == disk ]] || die "${d} is not a whole, unpartitioned, unused disk"
    if findmnt -S "${d}" >/dev/null; then die "${d} is mounted"; fi
done

gid=$(id -g)
work=$(mktemp -d)
mnt=${work}/mnt log=${work}/transcript
mkdir "${mnt}"
map=""
cleanup() {
    local rc=$?
    sudo umount -q "${mnt}" || true
    sudo umount -q /boot/firmware || true
    sudo wipefs -aqf "${firmware}" || true   # no partitions, ready for another run
    if [[ -n ${map} && -e /dev/mapper/${map} ]]; then sudo cryptsetup close "${map}" || true; fi
    if (( rc != 0 )); then echo "--- transcript"; cat "${log}"; fi
    rm -rf --one-file-system "${work}"
}
trap cleanup EXIT

passed=0 failed=0
is() {   # is WHAT GOT WANTED
    if [[ $2 == "$3" ]]; then
        printf 'ok    %s\n' "$1"; passed=$(( passed + 1 ))
    else
        printf 'FAIL  %s: got "%s", wanted "%s"\n' "$1" "$2" "$3"; failed=$(( failed + 1 ))
    fi
}
status() { local rc=0; "$@" >>"${log}" 2>&1 || rc=$?; echo "${rc}"; }
drive() { "${here}/drive.py" "$@" 2>>"${log}"; }
# where the menu says $1 is mounted ("-" = not mounted), or "not offered"
menu() {
    local list
    list=$(drive menu)
    awk -F'\t' -v d="$1" '$1 == d {print $2; found=1} END {if (!found) print "not offered"}' <<<"${list}"
}
# f2fsformat as far as the confirmation, when TARGET is a USB disk with a FAT file
# system, in a port that does not say it is removable. $1 = whether the disk itself
# says so (true, false)
usb_warning() {
    local t=${work}/usb
    RM=$1 PATH=${work}/bin:${PATH} "${here}/drive.py" format "${target}" --confirm wrong 2>"${t}" || true
    cat "${t}" >>"${log}"
    if ! grep -qF "This ERASES everything on ${target}" "${t}"; then echo "never asked"
    elif grep -qF "does NOT look like removable media" "${t}"; then echo "warned"
    else echo "not warned"; fi
}
checksum() { sudo sha256sum "$1" | cut -d' ' -f1; }
# F2FS superblock at 1024: magic at +0, log2 of the block size at +16
block_size() { local n; n=$(sudo od -An -tu4 -j 1040 -N 4 "$1"); echo $(( 1 << n )); }
probe() { sudo blkid -p -s "$1" -o value "$2" || true; }
# mount the new file system, use it as this user, and check it. $1 = block device
use_volume() {
    local got want
    if findmnt -S "$1" >/dev/null; then sudo umount -A "$1"; fi   # mounted by the desktop
    got=$(probe TYPE "$1");  is "  file system" "${got}" f2fs
    got=$(probe LABEL "$1"); is "  label" "${got}" CITEST
    got=$(block_size "$1"); is "  block size = page size" "${got}" "${pagesize}"
    sudo mount -t f2fs "$1" "${mnt}"
    got=$(stat -c %u:%g "${mnt}"); is "  root directory is ours" "${got}" "${UID}:${gid}"
    head -c 20M /dev/urandom > "${mnt}/data"
    want=$(checksum "${mnt}/data")
    got=$(status "${F2FSFSCK}" "$1"); is "  f2fsfsck finds it clean" "${got}" 0
    got=$(findmnt -rno TARGET -S "$1" || true); is "  f2fsfsck mounted it again" "${got}" "${mnt}"
    got=$("${F2FSFSCK}" -n 2>&1 | tee -a "${log}" | grep -c "^  $1  clean, remounted at ${mnt}$" || true)
    is "  f2fsfsck -n finds it without being told" "${got}" 1
    got=$(checksum "${mnt}/data"); is "  a file survives" "${got}" "${want}"
    sudo umount "${mnt}"
}

kernel=$(uname -mr)
pagesize=$(getconf PAGESIZE)
echo "== ${kernel}, ${pagesize}-byte pages: formatting ${target}, firmware on ${firmware}"

echo "== /boot/firmware on another disk"
printf 'label: dos\nsize=280MiB, type=c\ntype=83\n' | sudo sfdisk -q "${firmware}"
sudo udevadm settle
parts=$(lsblk -nrpo NAME,TYPE "${firmware}" | awk '$2 == "part" {print $1}')
{ read -r boot; read -r oldroot; } <<<"${parts}"
sudo mkfs.vfat "${boot}" >/dev/null
sudo mkdir -p /boot/firmware
got=$(menu "${boot}"); is "${boot} is offered while it is an ordinary partition" "${got}" "-"
sudo mount "${boot}" "${mnt}"
got=$(menu "${boot}"); is "${boot} is offered, with its mount point, when mounted elsewhere" "${got}" "${mnt}"
sudo umount "${mnt}"
sudo mount "${boot}" /boot/firmware
echo "do not lose me" | sudo tee /boot/firmware/config.txt >/dev/null
got=$(menu "${boot}"); is "${boot} is never offered when mounted on /boot/firmware" "${got}" "not offered"
got=$(menu "${oldroot}"); is "nor is ${oldroot}, on the same disk" "${got}" "not offered"
got=$(menu "${target}"); is "${target} still is" "${got}" "-"
got=$(status "${F2FSFSCK}" "${boot}"); is "f2fsfsck refuses ${boot}, which is not F2FS" "${got}" 8

echo "== nothing is written before the device name is typed"
name=${target##*/}
before=$(checksum "${target}")
got=$(status drive format "${target}" --confirm wrong); is "wrong name: refused" "${got}" 1
got=$(status drive format "${target}" --confirm "${name^^}" --confirm wrong); is "Caps Lock, then wrong name: refused" "${got}" 1
got=$(grep -c "Caps Lock is ON" "${log}" || true); is "Caps Lock was pointed out" "${got}" 1

echo "== the warning about media that is not removable"
mkdir "${work}/bin"
cat >"${work}/bin/lsblk" <<'EOF'
#!/usr/bin/bash
# lsblk with a FAT drive, on a computer whose USB ports do not say that they are removable
set -o pipefail
if [[ " $* " == *" -J "* ]]; then
    /usr/bin/lsblk "$@" | jq --argjson rm "${RM}" '.blockdevices[] |= (.rm = $rm | .hotplug = false | .tran = "usb" | .fstype = "vfat")'
else
    exec /usr/bin/lsblk "$@"
fi
EOF
chmod 755 "${work}/bin/lsblk"
got=$(usb_warning true); is "a USB stick: no warning" "${got}" "not warned"
got=$(usb_warning false); is "a USB disk that is not removable media: a warning" "${got}" "warned"
got=$(checksum "${target}"); is "the disk is untouched" "${got}" "${before}"

echo "== plain F2FS"
got=$(status drive format "${target}" --label CITEST); is "f2fsformat succeeds" "${got}" 0
use_volume "${target}"

if (( luks )); then
    echo "== LUKS2 + F2FS"
    pass="correct horse battery staple"
    got=$(status drive format "${target}" --label CITEST --luks "${pass}"); is "f2fsformat succeeds" "${got}" 0
    header=$(sudo cryptsetup luksDump --dump-json-metadata "${target}" || echo '{}')
    got=$(jq -c '[.keyslots[]?.kdf | .type, .memory, .time, .cpus]' <<<"${header}")
    is "  argon2id, 4 GiB, 10 passes, 4 lanes" "${got}" '["argon2id",4194304,10,4]'
    got=$(jq -c '[(.keyslots[]? | .af.hash, .key_size), (.segments[]? | .encryption, .sector_size), .digests[]?.hash]' <<<"${header}")
    is "  AES-XTS 512-bit, sha512, 4096-byte sectors" "${got}" '["sha512",64,"aes-xts-plain64",4096,"sha512"]'
    uuid=$(sudo cryptsetup luksUUID "${target}" || echo none)
    map=luks-${uuid}
    got=$(status test -b "/dev/mapper/${map}"); is "  open as luks-<UUID>" "${got}" 0
    if [[ ${got} == 0 ]]; then
        got=$(menu "${target}"); is "  not offered while it is open" "${got}" "not offered"
        use_volume "/dev/mapper/${map}"
        sudo cryptsetup close "${map}"
        got=$(printf wrong | status sudo cryptsetup open --test-passphrase --key-file - "${target}")
        is "  a wrong passphrase is refused" "${got}" 2
        got=$(printf '%s' "${pass}" | status sudo cryptsetup open --test-passphrase --key-file - "${target}")
        is "  the right one opens it" "${got}" 0
    fi
fi

echo "== after all that"
got=$(cat /boot/firmware/config.txt); is "/boot/firmware is intact" "${got}" "do not lose me"

printf '\n%d passed, %d failed\n' "${passed}" "${failed}"
(( failed == 0 ))
