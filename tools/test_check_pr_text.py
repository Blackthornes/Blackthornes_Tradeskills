"""The PR text check finds names and lets plain PRs through.

    python tools/test_check_pr_text.py

The same file lives in all five addons.
"""

import contextlib
import io
import json
import os
import sys
import tempfile

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

import check_pr_text as pr  # noqa: E402

# The name is built here, not written whole, so a search of the repository
# for it finds nothing.
NAME = "".join(["T", "r", "e", "n", "t"])


def main():
    bad = 0
    cases = [
        ("Fix the Sell list sort", 0),
        ("Blackthornes Farmer: the Zone Board keeps its size", 0),
        ("<!-- claude-projects-attribution: {\"github_login\":\"Blackthornes\"} -->", 0),
        ("Built for " + NAME, 1),
        (NAME.lower() + " asked for this", 1),
        (NAME.upper() + "'s idea", 1),
        ("_Requested by **someone**_", 1),
        ("Requested  by a player", 1),
        (NAME + "on and " + NAME + "ham are other words", 0),
        ("", 0),
    ]
    for text, want in cases:
        got = len(pr.problems(text))
        if got != want:
            bad += 1
            print("FAIL: %r found %d, wanted %d" % (text, got, want))

    # Read from a GitHub event file, title and body both.
    with tempfile.TemporaryDirectory() as folder:
        path = os.path.join(folder, "event.json")
        for title, body, want in [
            ("Fix a sort", "Sorts by name.", 0),
            ("Fix a sort for " + NAME, "Sorts by name.", 1),
            ("Fix a sort", "Asked by " + NAME + ".", 1),
            ("Fix a sort", None, 0),
        ]:
            with open(path, "w", encoding="utf-8") as handle:
                json.dump({"pull_request": {"title": title, "body": body}}, handle)
            os.environ["GITHUB_EVENT_PATH"] = path
            with contextlib.redirect_stdout(io.StringIO()):
                got = pr.main([])
            if got != want:
                bad += 1
                print("FAIL: event %r / %r exited %d, wanted %d" % (title, body, got, want))
        # A push has no pull request: nothing to check.
        with open(path, "w", encoding="utf-8") as handle:
            json.dump({"ref": "refs/heads/main"}, handle)
        with contextlib.redirect_stdout(io.StringIO()):
            got = pr.main([])
        if got != 0:
            bad += 1
            print("FAIL: a push event should pass")
        os.environ.pop("GITHUB_EVENT_PATH", None)

    # The name is never written whole in the check itself.
    here = os.path.dirname(os.path.abspath(__file__))
    with open(os.path.join(here, "check_pr_text.py"), encoding="utf-8") as handle:
        if NAME.lower() in handle.read().lower():
            bad += 1
            print("FAIL: check_pr_text.py writes the name out")

    if bad:
        print("%d PR text checks failed" % bad)
        return 1
    print("PR text check: all cases pass")
    return 0


if __name__ == "__main__":
    sys.exit(main())
