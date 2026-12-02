"""Name the tag a merged release PR stands for, or refuse.

Run by .github/workflows/tag-release.yml when a pull request merges:

    python tools/release_tag.py "<head branch>" "<PR title>"

A release PR comes from a branch named release/X.Y.Z and is titled
"Changelog for X.Y.Z". Only then does this print vX.Y.Z and exit 0. Any
other branch or title is refused with exit 1, so nothing is tagged, and
nothing is uploaded, by a pull request that only looks like a release.

The branch and title are text anyone opening a pull request can choose, so
they are matched whole against a strict pattern and never run or pasted
into a command.
"""

import re
import sys

BRANCH = re.compile(r"^release/(\d+\.\d+\.\d+)$")
TITLE = re.compile(r"^Changelog for (\d+\.\d+\.\d+)$")


def tag_for(branch, title):
    """Return (tag, None) for a release PR, else (None, why not)."""
    branch_match = BRANCH.match(branch or "")
    if not branch_match:
        return None, "branch %r is not like release/1.2.3" % (branch,)
    title_match = TITLE.match((title or "").strip())
    if not title_match:
        return None, "title %r is not like 'Changelog for 1.2.3'" % (title,)
    if branch_match.group(1) != title_match.group(1):
        return None, ("the branch says %s and the title says %s"
                      % (branch_match.group(1), title_match.group(1)))
    return "v" + branch_match.group(1), None


def main(argv):
    if len(argv) != 3:
        print("usage: release_tag.py <head branch> <PR title>", file=sys.stderr)
        return 2
    tag, why = tag_for(argv[1], argv[2])
    if not tag:
        print("Not tagging: " + why, file=sys.stderr)
        return 1
    print(tag)
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
