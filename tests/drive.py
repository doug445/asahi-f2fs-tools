#!/usr/bin/env python3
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
"""Run f2fsformat on a pseudo-terminal and answer its prompts, for the tests.

  drive.py menu
      Print what the menu offers, one "DEVICE<TAB>MOUNTED" line each, then
      leave with an invalid choice. Nothing is formatted.

  drive.py format DEVICE [--confirm TEXT]... [--label TEXT] [--luks PASSPHRASE]
      Choose DEVICE and answer the rest. --confirm is what to type when asked
      for the device name, in order; the default is the right answer.
      Exits with f2fsformat's own status.

The transcript goes to stderr. $F2FSFORMAT is the script to run.
"""
import argparse
import codecs
import os
import pty
import re
import select
import sys
import time

NOT_OFFERED = 90   # exit statuses f2fsformat itself never uses
NO_ANSWER = 91


class Terminal:
    def __init__(self, command):
        self.pid, self.fd = pty.fork()
        if self.pid == 0:
            os.execvp(command, [command])
        self.decode = codecs.getincrementaldecoder("utf-8")("replace").decode
        self.text = ""
        self.seen = 0

    def read(self):
        """Read what is there. False when the script has closed the terminal."""
        try:
            data = os.read(self.fd, 65536)
        except OSError:
            data = b""
        new = self.decode(data)
        sys.stderr.write(new)
        sys.stderr.flush()
        self.text += new
        return bool(data)

    def wait_for(self, prompt, seconds=180):
        """True once prompt appears; False if the script ends first."""
        deadline = time.monotonic() + seconds
        while True:
            at = self.text.find(prompt, self.seen)
            if at >= 0:
                self.seen = at + len(prompt)
                return True
            if time.monotonic() > deadline:
                print(f"\ndrive.py: no {prompt!r} after {seconds} s", file=sys.stderr)
                sys.exit(NO_ANSWER)
            if select.select([self.fd], [], [], 1)[0] and not self.read():
                return False
            # sudo or polkit; f2fsformat itself says "passphrase"
            if re.search(r"password[^\n]*: ?$", self.text[self.seen:], re.I):
                print("\ndrive.py: something asks for a password; the test user must not need one", file=sys.stderr)
                sys.exit(NO_ANSWER)

    def type(self, line):
        os.write(self.fd, line.encode() + b"\n")

    def finish(self):
        while self.wait_for("\0"):   # never printed: reads until the script ends
            pass
        return os.waitstatus_to_exitcode(os.waitpid(self.pid, 0)[1])

    def offered(self):
        """{device: (menu number, where it is mounted)}"""
        plain = re.sub(r"\x1b\[[0-9;]*m", "", self.text)
        rows = re.findall(r"^[* ](\d+) +(/dev/\S+) .*?(\S+)\r?$", plain, re.M)
        return {device: (number, mounted) for number, device, mounted in rows}


def main():
    parser = argparse.ArgumentParser()
    commands = parser.add_subparsers(dest="command", required=True)
    commands.add_parser("menu")
    fmt = commands.add_parser("format")
    fmt.add_argument("device")
    fmt.add_argument("--confirm", action="append")
    fmt.add_argument("--label", default="")
    fmt.add_argument("--luks")
    args = parser.parse_args()

    term = Terminal(os.environ.get("F2FSFORMAT", "f2fsformat"))
    if not term.wait_for("Format which? [1] "):
        term.finish()
        return NOT_OFFERED
    offered = term.offered()

    if args.command == "menu":
        term.type("none")
        term.finish()
        for device, (_, mounted) in offered.items():
            print(f"{device}\t{mounted}")
        return 0

    if args.device not in offered:
        term.type("none")
        term.finish()
        return NOT_OFFERED
    term.type(offered[args.device][0])
    term.wait_for("Label [")
    term.type(args.label)
    term.wait_for("Encrypt with LUKS2? [y/N] ")
    term.type("y" if args.luks else "n")
    for answer in args.confirm or [os.path.basename(args.device)]:
        if not term.wait_for("in lower case to proceed: "):
            return term.finish()
        term.type(answer)
    if args.luks and term.wait_for("New passphrase: "):
        term.type(args.luks)
        term.wait_for("Repeat passphrase: ")
        term.type(args.luks)
    return term.finish()


if __name__ == "__main__":
    sys.exit(main())
