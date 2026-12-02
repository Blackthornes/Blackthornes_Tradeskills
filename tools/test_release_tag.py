"""Tests for tools/release_tag.py and the two workflows that lean on it.

    python tools/test_release_tag.py
"""

import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import release_tag  # noqa: E402

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
failures = []


def check(name, ok):
    if not ok:
        failures.append(name)
        print("FAIL " + name)


def read(*parts):
    with open(os.path.join(ROOT, *parts), encoding="utf-8") as handle:
        return handle.read()


tag_for = release_tag.tag_for

check("a release PR names its tag",
      tag_for("release/1.42.1", "Changelog for 1.42.1") == ("v1.42.1", None))
check("spaces around the title are fine",
      tag_for("release/2.0.0", " Changelog for 2.0.0 ")[0] == "v2.0.0")

for branch, title, name in [
    ("claude/project-thread-abc", "Changelog for 1.2.3", "a work branch"),
    ("release/1.2", "Changelog for 1.2", "a short version"),
    ("release/1.2.3-beta1", "Changelog for 1.2.3-beta1", "a beta"),
    ("release/1.2.3", "Fix the fishing panel", "another title"),
    ("release/1.2.3", "Changelog for 1.2.4", "branch and title disagree"),
    ("release/1.2.3", "Changelog for 1.2.3 and more", "words after the version"),
    ("release/1.2.3; echo hi", "Changelog for 1.2.3", "a command in the branch"),
    ("release/1.2.3\nrelease/9.9.9", "Changelog for 1.2.3", "two lines in the branch"),
    ("xrelease/1.2.3", "Changelog for 1.2.3", "words before release/"),
    ("", "", "nothing at all"),
    (None, None, "no values"),
]:
    tag, why = tag_for(branch, title)
    check("refuses " + name, tag is None and bool(why))

check("main prints the tag", release_tag.main(["x", "release/1.0.0", "Changelog for 1.0.0"]) == 0)
check("main refuses with 1", release_tag.main(["x", "main", "Changelog for 1.0.0"]) == 1)
check("main wants two values", release_tag.main(["x", "release/1.0.0"]) == 2)

# The workflows: the guards that keep a tag, and so an upload, to a merged
# release PR from this repository, with every check still in front of it.
tagging = read(".github", "workflows", "tag-release.yml")
release = read(".github", "workflows", "release.yml")

check("tags only when the PR merged",
      "github.event.pull_request.merged == true" in tagging)
check("tags only from a release/ branch",
      "startsWith(github.event.pull_request.head.ref, 'release/')" in tagging)
check("tags only from this repository's own branch",
      "github.event.pull_request.head.repo.full_name == github.repository" in tagging)
check("tags only merges into main", "branches: [main]" in tagging)
check("the branch and title reach the script as values, not as script text",
      "${{ github.event.pull_request.head.ref }}" not in tagging.split("steps:")[1].replace(
          "HEAD_REF: ${{ github.event.pull_request.head.ref }}", "")
      and "${{ github.event.pull_request.title }}" not in tagging.split("steps:")[1].replace(
          "PR_TITLE: ${{ github.event.pull_request.title }}", ""))
check("the release check runs before the tag",
      0 < tagging.find("tools/check_release.py") < tagging.find("git push origin"))
check("the private files check runs before the tag",
      0 < tagging.find("tools/check_private_files.py") < tagging.find("git push origin"))
check("an old tag is never moved",
      "--force" not in tagging and "push -f" not in tagging)
check("the tag starts the Release workflow",
      "gh workflow run release.yml --ref" in tagging)

check("Release still runs on a pushed tag", "tags:\n      - 'v*'" in release)
check("Release can be started for a tag", "workflow_dispatch:" in release)
check("Release runs only for a version tag",
      "if: startsWith(github.ref, 'refs/tags/v')" in release)
check("the clear-to-post check is still in front of the upload",
      0 < release.find("tools/check_package.py .release/") < release.find("args: -c -o"))
check("the tests are still in front of the upload",
      0 < release.find("tools/runtests.py") < release.find("args: -c -o"))

print("%d failed" % len(failures) if failures else "release_tag: all passed")
sys.exit(1 if failures else 0)
