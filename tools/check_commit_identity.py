#!/usr/bin/env python3
"""Fail if any commit in BASE..HEAD has an author or committer outside the allowed identities.

Usage: check_commit_identity.py BASE HEAD
BASE may be empty or all zeros (new branch); then every commit reachable from HEAD is checked.
"""
import subprocess
import sys

ALLOWED = {
    "334561011+KatInBroek@users.noreply.github.com",  # project account (noreply)
    "noreply@github.com",                              # committer of web merges/edits
}


def main() -> int:
    base, head = (sys.argv[1:3] + ["", ""])[:2]
    head = head or "HEAD"
    revs = head if not base or set(base) == {"0"} else f"{base}..{head}"
    log = subprocess.run(["git", "log", "--format=%h%x00%ae%x00%ce", revs],
                         check=True, capture_output=True, text=True).stdout
    bad = []
    for line in filter(None, log.splitlines()):
        sha, author, committer = line.split("\0")
        for role, email in (("author", author), ("committer", committer)):
            if email not in ALLOWED:
                bad.append(f"{sha}: {role} e-mail is not an allowed project identity")
    if bad:
        print("Commits with disallowed identities (fix with `git commit --amend --reset-author` or a rebase):")
        print("\n".join(bad))
        return 1
    print(f"Commit identities OK ({len(log.splitlines())} commits checked)")
    return 0


if __name__ == "__main__":
    sys.exit(main())
