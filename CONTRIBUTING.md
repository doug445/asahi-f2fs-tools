# Contributing

Bug reports and patches are welcome, and so are reports that it works, above
all from machines other than Apple Silicon.

Security problems go through the private form in [SECURITY.md](SECURITY.md),
not a public issue.

## Reporting a problem

Use the [bug report form](https://github.com/doug445/asahi-f2fs-tools/issues/new?template=bug_report.yml).
These commands collect what it asks for. They only read:

```bash
{ git -C ~/src/f2fs-scripts describe --tags --always --dirty; \
  grep PRETTY_NAME /etc/os-release; uname -mr; getconf PAGESIZE; \
  /opt/f2fs-tools/sbin/mkfs.f2fs -V; /usr/sbin/cryptsetup --version; \
  lsblk -o NAME,SIZE,TYPE,RM,HOTPLUG,TRAN,FSTYPE,MOUNTPOINTS; } 2>&1
```

Never post a passphrase or a LUKS header backup.

## Sending a patch

1. Check the scripts:

   ```bash
   shellcheck -x -o all f2fsformat f2fsfsck f2fs-setup install.sh tests/format-test.sh && echo clean
   ```

2. Run the test. **It erases both disks you name**, so use a throwaway virtual
   machine, never your own system. `TARGET` needs 300 MiB, `FIRMWARE` 600 MiB,
   and the encrypted half 4 GiB of free RAM:

   ```bash
   CI=true tests/format-test.sh /dev/TARGET /dev/FIRMWARE
   ```

   GitHub runs it on every push and pull request, on two disks in RAM.

3. Open a pull request that says what changes and how you tested it.

## Rules for changes

- **Nothing is written before the device name is typed.**
- **Fail closed.** If a script cannot work out which disk the system is on, it
  stops. It never guesses.
- **The encryption only gets stronger.** The LUKS2 parameters are spelled out in
  `LUKS_ARGS`, in the check after formatting, in the messages, in the test, in
  the README and on the website. Change all of them together: when one was
  missed, every encrypted format failed.
- **Every script carries the MIT header**, because people copy them one by one.

By contributing you agree that your work is released under the
[MIT License](LICENSE).
