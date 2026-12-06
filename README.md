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
| `f2fs-setup` | Installs whatever is missing. The other two run it automatically. |

Run them as your normal user; they call `sudo` themselves.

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
fsck can read them**. Fedora's `fsck.f2fs` fails with "Magic Mismatch". Set
this up on every machine that might need to repair a drive:

```bash
git clone https://github.com/doug445/asahi-f2fs-tools.git ~/src/f2fs-scripts
~/src/f2fs-scripts/install.sh
```

`install.sh` runs `f2fs-setup`, then verifies the result: the three scripts
in `/usr/local/bin` match the clone, and `/opt/f2fs-tools` holds a working
`mkfs.f2fs`/`fsck.f2fs` 1.17.0. `./install.sh --uninstall` removes the
scripts and `/opt/f2fs-tools` (dnf packages are left alone).

`f2fs-setup` installs only what is missing:

- runtime packages via dnf: `jq cryptsetup udisks2 util-linux lzo lz4-libs
  libuuid libselinux pcre2`
- upstream f2fs-tools 1.17.0, cloned from kernel.org and built into
  `/opt/f2fs-tools` (off `PATH`, separate from Fedora's package). The build
  packages are installed only when a build is needed. The `1.17.0` tag must
  resolve to the pinned commit `83fd39a1…` or nothing is built. Build log:
  `~/.cache/f2fs-setup-build.log`
- `f2fsformat`, `f2fsfsck` and `f2fs-setup` into `/usr/local/bin`, when run
  from a clone and they differ

You don't have to remember it: `f2fsformat` and `f2fsfsck` run `f2fs-setup`
themselves whenever something is missing, so copying just the three scripts
to `/usr/local/bin` on a new machine is enough.

## Limits

- 16 KiB-block F2FS mounts only on 16 KiB-page kernels: Asahi yes, x86 no.
- `f2fsfsck` sees encrypted volumes only while they are unlocked.
