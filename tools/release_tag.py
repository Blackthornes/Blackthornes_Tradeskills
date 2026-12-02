"""Name the tag a merged release PR stands for, or refuse.

Run by .github/workflows/tag-release.yml when a pull request merges:

    python tools/release_tag.py "<PR title>"

A release PR is titled exactly "Changelog for X.Y.Z". Only then does this
print vX.Y.Z and exit 0. Any other title is refused with exit 1, so nothing
is tagged, and nothing is uploaded, by a pull request that only looks like a
release. tools/check_release.py then makes sure CHANGELOG.md and
Core/Init.lua say the same version before the tag is made.

The title is text whoever opens a pull request chooses, so it is matched
whole against a strict pattern and never run or pasted into a command.
"""

import re
import sys

TITLE = re.compile(r"Changelog for (\d+\.\d+\.\d+)")


def tag_for(title):
    """Return (tag, None) for a release PR's title, else (None, why not)."""
    match = TITLE.fullmatch((title or "").strip(" "))
    if not match:
        return None, "title %r is not like 'Changelog for 1.2.3'" % (title,)
    return "v" + match.group(1), None


def main(argv):
    if len(argv) != 2:
        print("usage: release_tag.py <PR title>", file=sys.stderr)
        return 2
    tag, why = tag_for(argv[1])
    if not tag:
        print("Not tagging: " + why, file=sys.stderr)
        return 1
    print(tag)
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
