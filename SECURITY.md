# Security Policy

## Supported versions

Only the newest release is supported. Fixes land on `main` and go out in the
next release; older tags do not get patches.

| Version | Supported |
| ------- | --------- |
| Newest release | :white_check_mark: |
| Anything older | :x: update first |

## Reporting a vulnerability

Please do not open a public issue. Use GitHub's private form instead:
**[Report a vulnerability](https://github.com/doug445/asahi-f2fs-tools/security/advisories/new)**.
Only you and the maintainer can see it.

You will get a first answer within 72 hours. If the report is accepted, the fix
goes out in a new release and you are credited, unless you would rather not be.
If it is declined, you will be told why.

Include what you ran, on what, and what happened. The commands in
[CONTRIBUTING.md](CONTRIBUTING.md#reporting-a-problem) collect the useful facts.

**Never send a passphrase or a LUKS header backup.** A header backup is enough
to start guessing your passphrase offline. Plain `cryptsetup luksDump` output is
safe to share.

## What counts

These scripts erase disks and set up encryption, so the serious bugs are:

- **The wrong disk.** `f2fsformat` offering a disk that holds `/`, `/boot`,
  `/boot/efi`, `/boot/firmware`, `/home`, `/usr`, `/var` or swap, or writing
  anything before you have typed the device name.
- **Weaker encryption than promised.** A LUKS2 header with anything less than
  the parameters in the README, or the check after formatting passing when it
  should not.
- **A leaked passphrase**: on a command line, in a log, in a file.
- **Building something else.** `f2fs-setup` building f2fs-tools from any commit
  other than the pinned one.

## What does not

- Bugs in F2FS, f2fs-tools, cryptsetup or the kernel. Report those upstream.
- A disk mounted anywhere else being offered. The menu shows where it is
  mounted, and that is by design.
- A weak or forgotten passphrase. There is no way back in.
