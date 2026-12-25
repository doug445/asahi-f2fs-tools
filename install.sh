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
# install.sh — full install of asahi-f2fs-tools on this machine.
#
#   ./install.sh              install everything (idempotent, safe to re-run)
#   ./install.sh --uninstall  remove the scripts, man pages and /opt/f2fs-tools
#
# Full install =
#   - runtime packages via dnf (jq cryptsetup udisks2 util-linux ...)
#   - upstream f2fs-tools 1.17.0, built from the pinned commit into
#     /opt/f2fs-tools (build packages installed only if a build is needed)
#   - f2fsformat, f2fsfsck, f2fs-setup into /usr/local/bin, and their man
#     pages into /usr/local/share/man/man8
# then verifies all of it.
#
# Run as your normal user; it calls sudo itself.
set -euo pipefail

BIN=/usr/local/bin
MAN=/usr/local/share/man/man8
PREFIX=/opt/f2fs-tools
VER=1.17.0
SCRIPTS=(f2fsformat f2fsfsck f2fs-setup)

die()  { printf '\e[31minstall:\e[0m %s\n' "$*" >&2; exit 1; }
say()  { printf '\e[1minstall:\e[0m %s\n' "$*"; }
warn() { printf '\e[33minstall:\e[0m %s\n' "$*" >&2; }

[[ ${EUID} -ne 0 ]] || die "run as your user, not root (it uses sudo itself)"
self=$(readlink -f "$0") || die "cannot resolve own path"
here=${self%/*}
for f in "${SCRIPTS[@]}"; do
    [[ -f ${here}/${f} ]] || die "${f} not found next to install.sh — run from a full clone"
    [[ -f ${here}/man/${f}.8 ]] || die "man/${f}.8 not found next to install.sh — run from a full clone"
done

# ---- uninstall ------------------------------------------------------------
if [[ ${1:-} == --uninstall ]]; then
    for f in "${SCRIPTS[@]}"; do
        for path in "${BIN}/${f}" "${MAN}/${f}.8"; do
            if [[ -e ${path} ]]; then sudo /usr/bin/rm -f "${path}"; say "removed ${path}"; fi
        done
    done
    if [[ -d ${PREFIX} ]]; then sudo /usr/bin/rm -rf --one-file-system "${PREFIX}"; say "removed ${PREFIX}"; fi
    say "uninstalled. dnf packages were left in place (other software may use them)."
    exit 0
elif [[ -n ${1:-} ]]; then
    echo "usage: $0 [--uninstall]" >&2; exit 2
fi

# ---- sanity ---------------------------------------------------------------
command -v dnf >/dev/null || die "dnf not found — follow 'Other distributions' in README.md instead"
arch=$(uname -m) || arch=unknown
[[ ${arch} == aarch64 ]] || warn "not aarch64 — 16 KiB-block F2FS only mounts on 16 KiB-page kernels"
pg=$(getconf PAGESIZE)
(( pg == 16384 )) || warn "kernel page size is ${pg}, not 16384 — volumes made here won't mount here"

# ---- install --------------------------------------------------------------
say "running f2fs-setup (packages, f2fs-tools ${VER}, scripts) ..."
"${here}/f2fs-setup" || die "f2fs-setup failed"

# ---- verify ---------------------------------------------------------------
ok=1
for f in "${SCRIPTS[@]}"; do
    if cmp -s "${here}/${f}" "${BIN}/${f}" && [[ -x ${BIN}/${f} ]]; then
        say "ok  ${BIN}/${f}"
    else
        warn "BAD ${BIN}/${f} (missing or differs from repo)"; ok=0
    fi
    if cmp -s "${here}/man/${f}.8" "${MAN}/${f}.8"; then
        say "ok  ${MAN}/${f}.8"
    else
        warn "BAD ${MAN}/${f}.8 (missing or differs from repo)"; ok=0
    fi
done
for b in mkfs.f2fs fsck.f2fs; do
    if [[ -x ${PREFIX}/sbin/${b} ]] && ! ldd "${PREFIX}/sbin/${b}" 2>/dev/null | grep -q 'not found'; then
        say "ok  ${PREFIX}/sbin/${b}"
    else
        warn "BAD ${PREFIX}/sbin/${b}"; ok=0
    fi
done
if "${PREFIX}/sbin/mkfs.f2fs" -V 2>/dev/null | grep -qF "mkfs.f2fs ${VER} "; then
    say "ok  mkfs.f2fs is ${VER}"
else
    warn "BAD mkfs.f2fs is not ${VER}"; ok=0
fi
case ":${PATH}:" in *":${BIN}:"*) ;; *) warn "${BIN} is not on your PATH";; esac

(( ok )) || die "install incomplete — see warnings above"
say "done. Commands: f2fsformat, f2fsfsck [-n] [dev...], f2fs-setup. Each has a man page."
