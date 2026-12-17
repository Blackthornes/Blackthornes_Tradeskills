"""Keep the owner's name out of a pull request's title and body, and make
sure our own PRs say how the fresh review went.

    python tools/check_pr_text.py                 reads the pull request from
                                                  GITHUB_EVENT_PATH (GitHub)
    python tools/check_pr_text.py --text "..."    checks the words given

The repositories are public. A PR names no person: no "Requested by" line
and not the owner's name. The name itself is not written here either: each
word of the PR is hashed and compared with NAME_HASHES (sha256 of the word in
lower case), so this file can sit in a public repository.

Our own PRs (not from a fork, not a release or announce PR) end with a
"Reviewed:" line: step 5 of .claude/skills/verify/SKILL.md has a reviewer
that has not seen the work read the diff before it merges.

Exit code 1 when anything is found, 0 otherwise (and 0 when there is no pull
request to read, as on a push).

The same file lives in all five addons; a fix belongs in all.
"""

import hashlib
import json
import os
import re
import sys

NAME_HASHES = {
    "c71758a30a821e220d7f441eec57f6d7347183186cacb7f41f55a33a522dc64e",
}

PHRASES = (
    re.compile(r"requested\s+by", re.I),
)

REVIEWED = re.compile(r"^[ \t]*Reviewed:[ \t]*[^\s]", re.M)
NO_REVIEW_TITLE = re.compile(r"^\s*(Changelog for|Announce) \d+\.\d+\.\d+\s*$")

WORD = re.compile(r"[A-Za-z][A-Za-z'\-]*")


def problems(text):
    """Short reasons for each slip in text."""
    found = []
    for phrase in PHRASES:
        if phrase.search(text or ""):
            found.append('a "%s" line; PRs name no person' % phrase.pattern.replace("\\s+", " "))
    seen = set()
    for match in WORD.finditer(text or ""):
        word = match.group(0).strip("'-").lower()
        if word.endswith("'s"):
            word = word[:-2]
        digest = hashlib.sha256(word.encode("utf-8")).hexdigest()
        if digest in NAME_HASHES and digest not in seen:
            seen.add(digest)
            found.append("the owner's name at character %d; PRs name no person" % (match.start() + 1))
    return found


def needs_review_line(pr):
    """True for our own PR: not from a fork, not a release or announce PR."""
    if NO_REVIEW_TITLE.search(pr.get("title") or ""):
        return False
    head = pr.get("head")
    if isinstance(head, dict) and "repo" in head and not head["repo"]:
        return False  # a fork that was deleted
    head = ((head or {}).get("repo") or {}).get("full_name")
    base = ((pr.get("base") or {}).get("repo") or {}).get("full_name")
    if head and base and head != base:
        return False
    return True


def review_problems(pr):
    if needs_review_line(pr) and not REVIEWED.search(pr.get("body") or ""):
        return ['no "Reviewed:" line; see step 5 of .claude/skills/verify/SKILL.md']
    return []


def pull_request_text(path):
    try:
        with open(path, encoding="utf-8") as handle:
            event = json.load(handle)
    except (OSError, ValueError):
        return None
    pr = event.get("pull_request")
    if not isinstance(pr, dict):
        return None
    return pr


def main(args):
    pr = None
    if "--text" in args:
        parts = {"text": args[args.index("--text") + 1]}
    else:
        path = os.environ.get("GITHUB_EVENT_PATH")
        pr = pull_request_text(path) if path else None
        if pr is None:
            print("PR text: no pull request to read, nothing checked.")
            return 0
        parts = {"title": pr.get("title") or "", "body": pr.get("body") or ""}
    flagged = 0
    for where, text in parts.items():
        for reason in problems(text):
            flagged += 1
            print("%s: %s" % (where, reason))
    for reason in review_problems(pr) if pr is not None else []:
        flagged += 1
        print("body: %s" % reason)
    if flagged:
        print("PR text: %d to fix. Edit the PR title or body." % flagged)
        return 1
    print("PR text: clean.")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
