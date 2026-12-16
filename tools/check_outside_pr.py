"""Turn down an outside PR that touches the files that steer this repo.

An outside PR is one sent from someone else's copy of the repo (a fork).
It may change the addon's code, art and tests, but never the files that
tell Claude and GitHub what to do, the release steps, or the scripts that
run on the owner's PC. See "Outside PRs" in CLAUDE.md.

Reads the PR's changed file names, one a line, on stdin (or as
arguments) and fails, naming each one, if any is steering.

    git diff --name-only --no-renames BASE HEAD | python tools/check_outside_pr.py
    gh api 'repos/OWNER/REPO/pulls/N/files?per_page=100' \
        --jq '.[] | .filename, (.previous_filename // empty)' \
        | python tools/check_outside_pr.py

The same file is in all six addons; a fix belongs in all.
"""

import fnmatch
import sys

FILE_VERSION = 1

# Whole folders an outside PR may not touch.
STEERING_DIRS = (".claude/", ".github/", "Docs/", "docs/")

# Single files (by full path), wherever the pattern matches.
STEERING_FILES = (
    "CLAUDE.md", "*/CLAUDE.md", "AGENTS.md", "*/AGENTS.md",
    ".pkgmeta", ".gitattributes", ".gitignore",
    "LICENSE", "CHANGELOG.md", "NEWS.md",
    # Scripts that run on the owner's PC.
    "*.ps1", "*.bat", "*.cmd", "*.sh",
)


def steering(path):
    path = path.strip().replace("\\", "/")
    while path.startswith("./"):
        path = path[2:]
    if not path:
        return False
    if path.startswith(STEERING_DIRS):
        return True
    # Every script in tools/ is ours; only the .lua tests may change.
    if path.startswith("tools/") and not path.endswith(".lua"):
        return True
    return any(fnmatch.fnmatchcase(path, pat) for pat in STEERING_FILES)


def main(argv):
    names = argv[1:] or sys.stdin.read().splitlines()
    bad = sorted({n.strip() for n in names if steering(n)})
    if bad:
        print("This outside PR changes files only the owner's own work may change:")
        for name in bad:
            print("  " + name)
        print("See .github/CONTRIBUTING.md. A PR like this is closed, not merged.")
        return 1
    print("Outside PR: no steering files changed (%d files)." % len([n for n in names if n.strip()]))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
