#!/usr/bin/env python3
"""console – type a script into the serial console of a lab VM, like somebody at the rack does after an outage.

  console.py <vm>.serial < script      logs in as admin without a password, sends every line after the pause
Options in the environment: PAUSE (seconds per line, 0.1), LOGIN (admin; "admin+cet" = dumb terminal). Prints what the
console shows. Exit code 1 if there is no prompt.
"""
import os
import re
import socket
import sys
import time

PAUSE, LOGIN = float(os.environ.get("PAUSE", "0.1")), os.environ.get("LOGIN", "admin")
PROMPT = re.compile(r"\[[^\]\n]*@[^\]\n]*\] [^\n]*> ?$")


def clean(b):
    t = re.sub(r"\x1b\[[0-9;?]*[ -/]*[@-~]|\x1b[()][0-9A-Za-z]|\x1b[=>78cDMZ]", "", b.decode("utf-8", "replace"))
    return t.replace("\r", "\n")


class Console:
    def __init__(self, path):
        self.s = socket.socket(socket.AF_UNIX)
        self.s.connect(path)
        self.s.settimeout(0.1)
        self.log = b""

    def read(self, sec):
        """Collects sec seconds; answers questions for the cursor position like a terminal"""
        end = time.time() + sec
        while time.time() < end:
            try:
                d = self.s.recv(65536)
            except socket.timeout:
                continue
            self.log += d
            for _ in range(d.count(b"\x1b[6n")):
                self.s.sendall(b"\x1b[24;80R")
            if b"\x1bZ" in d or b"\x1b[c" in d:
                self.s.sendall(b"\x1b[?6c")

    def tail(self):
        return clean(self.log[-3000:]).rstrip("\n ")[-300:] + " "

    def send(self, t):
        self.s.sendall(t.encode())

    def login(self, tries=60):
        seen = 0
        for _ in range(tries):
            self.read(1.5)
            t = self.tail().lower()
            if PROMPT.search(self.tail()):
                return True
            if re.search(r"login: $", t):
                self.send(LOGIN + "\r")
            elif re.search(r"password: $", t):
                self.send("\r")
            elif "[y/n]" in t[-40:]:
                self.send("n")
            elif re.search(r"new password> $", t):
                self.send("\x03")          # Ctrl-C: keep the empty password
            elif re.search(r"\[[^\]]*q quit[^\]]*\] ?$", t):
                self.send("q")             # text of the license
            elif len(self.log) == seen:    # silent: wake it up, but no blind Enter ahead of the next question
                self.send("\r")
            seen = len(self.log)
        return False


def main():
    c = Console(sys.argv[1])
    if not c.login():
        print(clean(c.log)[-2000:])
        return 1
    n = len(c.log)
    for line in sys.stdin.read().splitlines():
        c.send(line + "\r")
        c.read(PAUSE)
    c.read(4)
    print(clean(c.log[n:]))
    c.send("/quit\r")
    c.read(1)
    return 0


if __name__ == "__main__":
    sys.exit(main())
