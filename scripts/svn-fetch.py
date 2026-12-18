#!/usr/bin/env python3
"""Copies a directory of ooRexx's SVN at a revision, with no svn client:
each file is asked from SourceForge's server over HTTP.

  scripts/svn-fetch.py [--immediates] <path> <revision> <directory>
  path: main/trunk, test/trunk/framework...
  --immediates: the files of that directory only, and its subdirectories
                empty (as svn's --depth immediates)

For the CI's Macs, where Homebrew has no built Subversion for Intel any more
and builds it, with all it needs, for an hour (18/12/2026). What it writes is
what "svn export" writes (main/trunk r14149: the same files, in a third of the
time), but that svn:executable is not told over HTTP: a file that begins
with "#!" is made executable. Not a working copy: ooRexx's build needs
-DORX_BLD_LVL=<revision>.
"""
import html
import os
import re
import sys
import time
import urllib.parse
import urllib.request
from concurrent.futures import FIRST_COMPLETED, ThreadPoolExecutor, wait

ROOT = "https://svn.code.sf.net/p/oorexx/code-0/!svn/bc/"


def get(url):
    for i in range(6):
        try:
            with urllib.request.urlopen(url, timeout=60) as r:
                body = r.read()
                want = r.headers.get("Content-Length")
                if want is not None and len(body) != int(want):
                    raise OSError("%d bytes of %s" % (len(body), want))
                return body
        except OSError as e:          # URLError and timeouts are OSErrors
            if i == 5 or getattr(e, "code", 0) == 404:
                raise SystemExit("cannot get %s: %s" % (url, e))
            time.sleep(2 * (i + 1))


def entries(url):
    """The names in a directory, a subdirectory's with a "/" at its end."""
    page = get(url).decode("utf-8")
    if "</html>" not in page:
        raise SystemExit("not a whole listing: " + url)
    names = re.findall(r'<li><a href="([^"]+)"', page)
    return [html.unescape(n) for n in names if n != "../"]


def fetch(url, path, deep):
    """Writes a file, or makes a directory and returns what is in it."""
    if not url.endswith("/"):
        body = get(url)
        with open(path, "wb") as f:
            f.write(body)
        if body.startswith(b"#!"):
            os.chmod(path, 0o755)
        return []
    os.makedirs(path, exist_ok=True)
    if not deep:
        return []
    found = []
    for name in entries(url):
        plain = urllib.parse.unquote(name.rstrip("/"))
        if "/" in plain or plain in ("", ".", ".."):
            raise SystemExit("a strange name in %s: %s" % (url, name))
        found.append((url + name, os.path.join(path, plain)))
    return found


def main():
    args = sys.argv[1:]
    immediates = "--immediates" in args
    args = [a for a in args if a != "--immediates"]
    if len(args) != 3 or not args[1].isdigit():
        raise SystemExit(__doc__)
    where, rev, dest = args
    files = 0
    with ThreadPoolExecutor(12) as pool:
        top = ROOT + rev + "/" + where.strip("/") + "/"
        todo = {pool.submit(fetch, u, p, not immediates)
                for u, p in fetch(top, dest, True)}
        while todo:
            done, todo = wait(todo, return_when=FIRST_COMPLETED)
            for d in done:
                files += 1
                for u, p in d.result():
                    todo.add(pool.submit(fetch, u, p, True))
    print("%s r%s: %d files and directories in %s" % (where, rev, files, dest),
          file=sys.stderr)


main()
