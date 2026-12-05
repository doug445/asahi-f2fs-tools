# asahi-f2fs-tools

F2FS for removable drives on Asahi Linux (Apple Silicon, 16 KiB pages).

F2FS block size must equal the kernel page size. Asahi kernels use 16 KiB
pages, but Fedora's f2fs-tools 1.16 always writes 4 KiB blocks, so every
volume it makes fails to mount:

```
F2FS-fs (sda1): Invalid log_blocksize (12), supports only 14
```

Upstream f2fs-tools 1.17.0 adds `mkfs.f2fs -b`. These two scripts drive it.

| Command | What it does |
|---|---|
| `f2fsformat` | Lists non-system volumes, removable media ranked first (best one is the default), formats F2FS with block size = page size. Optional LUKS2. |
| `f2fsfsck [-n] [dev...]` | Finds F2FS volumes, unmounts, full fsck, remounts where they were. `-n` = dry run. |

Run both as your normal user; they call `sudo` themselves.

## f2fsformat safety

- Never lists a disk that shares a controller with `/`, `/boot`, `/boot/efi`,
  `/home`, `/usr`, `/var` or swap (this covers every namespace of the internal
  Apple SSD and the macOS partitions), virtual devices, volumes with an open
  LUKS/LVM layer, active swap, or anything under 256 MiB.
- Score: removable +40, hotplug +30, USB/SD +20, unmounted +5, empty or F2FS +5.
  Below 70 it warns that the target does not look like removable media.
- You type the device name to proceed. It is always lower case, so it doubles
  as a Caps Lock gate before the passphrase.
- The root directory is owned by you, so the drive is writable without sudo.

## Encryption (optional)

LUKS2, AES-XTS 512-bit, `sha512`, argon2id **4 GiB memory, 8 passes,
parallel 4**, sector size 4096. These are pinned. Every passphrase guess costs
an attacker 4 GiB of RAM and seconds of work; unlocking takes several seconds
(6.6 s on an M2 Max) and needs 4 GiB of free RAM.

After writing the header the script reads it back and checks every keyslot and
digest against those values. On any mismatch it erases the header and aborts,
so it never leaves a weaker volume behind.

The passphrase is read once (plus a repeat) and piped to cryptsetup, never put
on a command line. The volume opens as `luks-<UUID>`, so ejecting in Nemo
unmounts and locks it.

## Setup (each Asahi machine)

16 KiB-block F2FS volumes mount on any Asahi kernel, but **only the upstream
fsck can read them**. Fedora's `fsck.f2fs` fails with "Magic Mismatch". Install
this on every machine that might need to repair a drive.

Build f2fs-tools 1.17.0 into `/opt/f2fs-tools` (kept off `PATH`, separate from
Fedora's package):

```bash
sudo dnf install -y git autoconf automake libtool gcc make pkgconf-pkg-config \
    libuuid-devel libblkid-devel libselinux-devel lz4-devel lzo-devel jq
git clone https://git.kernel.org/pub/scm/linux/kernel/git/jaegeuk/f2fs-tools.git ~/src/f2fs-tools
cd ~/src/f2fs-tools && git checkout 1.17.0
./autogen.sh && ./configure --prefix=/opt/f2fs-tools --disable-shared --enable-static
make -j"$(nproc)" && sudo make install
/opt/f2fs-tools/sbin/fsck.f2fs -V        # 1.17.0
```

Install the scripts:

```bash
sudo /usr/bin/install -m 0755 f2fsformat f2fsfsck /usr/local/bin/
```

Or copy a working setup from another Asahi box instead of building: copy
`/opt/f2fs-tools` and the two scripts. libf2fs is built in, but the binaries
still need `lzo`, `lz4-libs`, `libuuid`, `libselinux` and `pcre2`, and
`f2fsformat` needs `jq`.

## Limits

- 16 KiB-block F2FS mounts only on 16 KiB-page kernels: Asahi yes, x86 no.
- `f2fsfsck` sees encrypted volumes only while they are unlocked.
