<p align="center">
  <img src="assets/logo.png" width="420" alt="A chip marked 16K AArch64, above the words F2FS-tools 16KiB AArch64">
</p>

# asahi-f2fs-tools

[![CI](https://github.com/doug445/asahi-f2fs-tools/actions/workflows/ci.yml/badge.svg)](https://github.com/doug445/asahi-f2fs-tools/actions/workflows/ci.yml)
[![Release](https://img.shields.io/github/v/release/doug445/asahi-f2fs-tools)](https://github.com/doug445/asahi-f2fs-tools/releases/latest)
[![License: MIT](https://img.shields.io/badge/License-MIT-yellow.svg)](LICENSE)

F2FS for removable drives on any AArch64 (ARM64) Linux with a 16 KiB page
kernel: Asahi Linux on Apple Silicon, Raspberry Pi 5, and others.

**Website:** https://doug445.github.io/asahi-f2fs-tools/

F2FS block size must equal the kernel page size. These kernels use 16 KiB
pages, but f2fs-tools 1.16 (Fedora's package, for one) always writes 4 KiB
blocks, so every volume it makes fails to mount:

```
F2FS-fs (sda1): Invalid log_blocksize (12), supports only 14
```

Upstream f2fs-tools 1.17.0 adds `mkfs.f2fs -b`. These two scripts drive it.

| Command | What it does |
|---|---|
| `f2fsformat` | Lists non-system volumes, removable media ranked first (best one is the default), formats F2FS with block size = page size. Optional LUKS2. |
| `f2fsfsck [-n] [dev...]` | Finds F2FS volumes, unmounts, full fsck, remounts where they were. `-n` = dry run. |
| `f2fs-setup` | Installs whatever is missing. The other two run it automatically. |

Run them as your normal user; they call `sudo` themselves. Each has a man page,
for example `man f2fsformat`.

## What it looks like

Formatting a USB drive, with encryption:

<img src="assets/f2fsformat.png" width="800" alt="Terminal: f2fsformat lists two USB drives, takes the label TRAVEL-BACKUP, asks for the device name and a passphrase, then reports the drive encrypted, formatted and mounted.">

Checking it later:

<img src="assets/f2fsfsck.png" width="800" alt="Terminal: f2fsfsck unmounts the encrypted drive TRAVEL-BACKUP, checks it, finds it clean and mounts it again.">

This is real output from test systems, with a made-up user, drives, label and
passphrase. The yellow notes are added: a passphrase never shows as you type it.
Choose your own, this one is public.

## Supported systems

Any AArch64 (ARM64) Linux whose kernel has 16 KiB pages and F2FS, version 6.7
or later (the first with F2FS blocks larger than 4 KiB). To check yours:

```bash
uname -mr && getconf PAGESIZE    # want: aarch64, 6.7 or later, 16384
```

| System | 16 KiB pages | Setup |
|---|---|---|
| Fedora Asahi Remix (Apple Silicon) | yes | `install.sh` |
| Other Asahi distributions | yes | [by hand](#other-distributions) |
| Raspberry Pi 5, 64-bit Raspberry Pi OS | yes, the default Pi 5 kernel (`-v8-16k` / `-2712`) | [by hand](#other-distributions) |
| Any other AArch64 kernel built with `CONFIG_ARM64_16K_PAGES=y` | yes | `install.sh` if it uses dnf, otherwise [by hand](#other-distributions) |

Developed and tested on Fedora Asahi Remix. The by-hand setup is tested on
Debian 13 in an AArch64 virtual machine with a 16 KiB kernel, laid out like a
Raspberry Pi that boots from an SD card with `/` on another disk. It has not
been run on a real Raspberry Pi: if you try it,
[say how it went](https://github.com/doug445/asahi-f2fs-tools/issues/new?template=works_here.yml).

## f2fsformat safety

- Never lists a disk that shares a controller with `/`, `/boot`, `/boot/efi`,
  `/boot/firmware`, `/home`, `/usr`, `/var` or swap (this covers every namespace
  of the internal Apple SSD and the macOS partitions, and the SD card that boots
  a Raspberry Pi with `/` on another disk), virtual devices, volumes with an
  open LUKS/LVM layer, active swap, or anything under 256 MiB.
- A disk mounted anywhere else is offered, and unmounted if you pick it. The
  MOUNTED column shows where it is mounted: check it before you choose.
- Score: removable +40, hotplug +30 (a USB stick always counts), USB/SD +20,
  unmounted +5, empty or F2FS +5. Below 70 it warns that the target does not look
  like removable media.
- You type the device name to proceed. It is always lower case, so it doubles
  as a Caps Lock gate before the passphrase.
- The root directory is owned by you, so the drive is writable without sudo.

## Encryption (optional)

LUKS2, AES-XTS 512-bit, `sha512`, argon2id **4 GiB memory, 10 passes,
parallel 4**, sector size 4096. These are pinned. Extreme high-security,
provided you use a strong password/ passphrase. Nothing can save you from
a weak human password. See (https://github.com/doug445/AsahiLocker/blob/main/docs/CRYPTO.md)
for more details on encryption.

After writing the header the script reads it back and checks every keyslot and
digest against those values. On any mismatch it erases the header and aborts,
so it never leaves a weaker volume behind.

The passphrase is read once (plus a repeat) and piped to cryptsetup, never put
on a command line. The volume opens as `luks-<UUID>`, so ejecting in Nemo
unmounts and locks it.

## Setup (each machine)

16 KiB-block F2FS volumes mount on any 16 KiB-page kernel, 6.7 or later, but
**f2fs-tools 1.16 cannot check them**: its `fsck.f2fs` fails with "Magic
Mismatch". Set this up on every machine that might need to repair a drive.

### Fedora Asahi Remix, and other distributions with dnf

```bash
git clone https://github.com/doug445/asahi-f2fs-tools.git ~/src/f2fs-scripts
~/src/f2fs-scripts/install.sh
```

<img src="assets/setup.png" width="800" alt="Terminal: git clone, then install.sh installs the packages, builds f2fs-tools 1.17.0, installs the three commands with their man pages and reports each one ok.">

`install.sh` runs `f2fs-setup`, then verifies the result: the three scripts
in `/usr/local/bin` and their man pages match the clone, and `/opt/f2fs-tools`
holds a working `mkfs.f2fs`/`fsck.f2fs` 1.17.0. `./install.sh --uninstall`
removes the scripts, the man pages and `/opt/f2fs-tools` (dnf packages are left
alone).

`f2fs-setup` installs only what is missing:

- runtime packages via dnf: `jq cryptsetup udisks2 util-linux lzo lz4-libs
  libuuid libselinux pcre2`
- upstream f2fs-tools 1.17.0, cloned from kernel.org and built into
  `/opt/f2fs-tools` (off `PATH`, separate from Fedora's package). The build
  packages are installed only when a build is needed. The `1.17.0` tag must
  resolve to the pinned commit `83fd39a1…` or nothing is built. Build log:
  `~/.cache/f2fs-setup-build.log`
- `f2fsformat`, `f2fsfsck` and `f2fs-setup` into `/usr/local/bin`, and their man
  pages into `/usr/local/share/man/man8`, when run from a clone and they differ

You don't have to remember it: `f2fsformat` and `f2fsfsck` run `f2fs-setup`
themselves whenever something is missing, so copying just the three scripts
to `/usr/local/bin` on a new machine is enough.

### Other distributions

`install.sh` and `f2fs-setup` need dnf. Elsewhere, do the same three steps by
hand. For Debian, Ubuntu and Raspberry Pi OS:

```bash
# 1. packages
sudo apt install jq cryptsetup udisks2 util-linux git autoconf automake \
  libtool gcc make pkg-config uuid-dev libblkid-dev libselinux1-dev \
  liblz4-dev liblzo2-dev

# 2. upstream f2fs-tools 1.17.0, at the pinned commit, into /opt/f2fs-tools
git clone https://git.kernel.org/pub/scm/linux/kernel/git/jaegeuk/f2fs-tools.git ~/src/f2fs-tools &&
cd ~/src/f2fs-tools &&
git checkout 83fd39a184df96db5def895ddc55bf68e720ef76 &&
./autogen.sh &&
./configure --prefix=/opt/f2fs-tools --disable-shared --enable-static &&
make -j"$(nproc)" && sudo make install

# 3. the scripts
git clone https://github.com/doug445/asahi-f2fs-tools.git ~/src/f2fs-scripts &&
cd ~/src/f2fs-scripts &&
sudo install -m 0755 f2fsformat f2fsfsck /usr/local/bin &&
sudo install -D -m 0644 -t /usr/local/share/man/man8 man/f2fsformat.8 man/f2fsfsck.8
```

Debian leaves `/usr/sbin` off a normal user's `PATH`, and `f2fsformat` needs
`cryptsetup` and `wipefs` from there. If it reports missing dependencies:

```bash
PATH="$PATH:/usr/sbin" f2fsformat
```

On other distributions, install the same tools and libraries under their local
package names; steps 2 and 3 do not change.

## Limits

- 16 KiB-block F2FS mounts only on 16 KiB-page kernels, 6.7 or later. x86 and
  AArch64 kernels with 4 KiB or 64 KiB pages cannot mount it.
- Encryption needs 4 GiB of free RAM, both to format and at every unlock.
- `f2fsfsck` sees encrypted volumes only while they are unlocked.

## Contributing, security, license

- Bugs, patches and test reports: [CONTRIBUTING.md](CONTRIBUTING.md). Everyone
  taking part follows the [code of conduct](CODE_OF_CONDUCT.md).
- Security problems: privately, please. See [SECURITY.md](SECURITY.md).
- License: [MIT](LICENSE).

---

Unofficial. Not affiliated with or endorsed by Apple, Arm, the Asahi Linux
project, Raspberry Pi or the f2fs-tools maintainers. Apple is a trademark of
Apple Inc. Arm is a registered trademark of Arm Limited (or its subsidiaries) in
the US and/or elsewhere.
