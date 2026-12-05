"""Keep the owner's name out of a pull request's title and body.

    python tools/check_pr_text.py                 reads the pull request from
                                                  GITHUB_EVENT_PATH (GitHub)
    python tools/check_pr_text.py --text "..."    checks the words given

The repositories are public. A PR names no person: no "Requested by" line
and not the owner's name. The name itself is not written here either: each
word of the PR is hashed and compared with NAME_HASHES (sha256 of the word in
lower case), so this file can sit in a public repository.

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


def pull_request_text(path):
    try:
        with open(path, encoding="utf-8") as handle:
            event = json.load(handle)
    except (OSError, ValueError):
        return None
    pr = event.get("pull_request")
    if not isinstance(pr, dict):
        return None
    return {"title": pr.get("title") or "", "body": pr.get("body") or ""}


def main(args):
    if "--text" in args:
        parts = {"text": args[args.index("--text") + 1]}
    else:
        path = os.environ.get("GITHUB_EVENT_PATH")
        parts = pull_request_text(path) if path else None
        if parts is None:
            print("PR text: no pull request to read, nothing checked.")
            return 0
    flagged = 0
    for where, text in parts.items():
        for reason in problems(text):
            flagged += 1
            print("%s: %s" % (where, reason))
    if flagged:
        print("PR text: %d to fix. Edit the PR title or body." % flagged)
        return 1
    print("PR text: clean.")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
