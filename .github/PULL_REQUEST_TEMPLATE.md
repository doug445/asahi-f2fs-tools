## What changes, and why

## How it was tested

Machine, distribution, kernel, page size:

- [ ] `shellcheck -x -o all` is clean on every script I touched
- [ ] `tests/format-test.sh` passes (CI runs it too)
- [ ] Nothing is written before the device name is typed
- [ ] The encryption is not weaker, and any new parameter is changed everywhere it appears
- [ ] README updated, if what users see has changed
