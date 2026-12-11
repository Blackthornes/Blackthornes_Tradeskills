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
      tag_for("Changelog for 1.42.1") == ("v1.42.1", None))
check("spaces around the title are fine",
      tag_for(" Changelog for 2.0.0 ")[0] == "v2.0.0")

for title, name in [
    ("Fix the fishing panel", "another title"),
    ("Changelog for 1.2", "a short version"),
    ("Changelog for 1.2.3-beta1", "a beta"),
    ("Changelog for 1.2.3 and more", "words after the version"),
    ("Draft: Changelog for 1.2.3", "words before"),
    ("changelog for 1.2.3", "another case"),
    ("Changelog for 1.2.3; echo hi", "a command in the title"),
    ("Changelog for 1.2.3\nChangelog for 9.9.9", "two lines"),
    ("Changelog for 1.2.3\n", "a line break after"),
    ("", "nothing at all"),
    (None, "no value"),
]:
    tag, why = tag_for(title)
    check("refuses " + name, tag is None and bool(why))

check("main prints the tag", release_tag.main(["x", "Changelog for 1.0.0"]) == 0)
check("main refuses with 1", release_tag.main(["x", "Fix a bug"]) == 1)
check("main wants one value", release_tag.main(["x"]) == 2)

# The workflows: the guards that keep a tag, and so an upload, to a merged
# release PR from this repository, with every check still in front of it.
tagging = read(".github", "workflows", "tag-release.yml")
release = read(".github", "workflows", "release.yml")

check("tags only when the PR merged",
      "github.event.pull_request.merged == true" in tagging)
check("tags only a PR titled as a release",
      "startsWith(github.event.pull_request.title, 'Changelog for ')" in tagging)
check("tags only from this repository's own branch",
      "github.event.pull_request.head.repo.full_name == github.repository" in tagging)
check("tags only merges into main", "branches: [main]" in tagging)
check("the title reaches the script as a value, not as script text",
      "${{ github.event.pull_request.title }}" not in tagging.split("steps:")[1].replace(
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

# A quiet release: [no-announce] in the tagged commit's message skips the
# Discord post. A run started by tag-release.yml is a workflow_dispatch run,
# which has no github.event.head_commit, so the message has to come from git.
check("the quiet check does not lean on the pushed commit",
      "github.event.head_commit" not in release)


def announce_script(text):
    """The run block of the Announce on Discord step, as bash text."""
    lines = text.splitlines()
    start = next(i for i, line in enumerate(lines)
                 if line.strip() == "- name: Announce on Discord")
    run = next(i for i in range(start, len(lines))
               if lines[i].strip() == "run: |")
    indent = len(lines[run]) - len(lines[run].lstrip()) + 2
    body = []
    for line in lines[run + 1:]:
        if line.strip() and len(line) - len(line.lstrip()) < indent:
            break
        body.append(line[indent:])
    return "\n".join(body) + "\n"


def run_announce(message):
    """Runs the step's script in a scratch repo whose last commit has this
    message (None: not a repo at all). True when it would have posted."""
    import shutil
    import subprocess
    import tempfile
    folder = tempfile.mkdtemp()
    try:
        os.makedirs(os.path.join(folder, "tools"))
        with open(os.path.join(folder, "tools", "announce_discord.py"), "w") as handle:
            handle.write("open('posted', 'w').write('yes')\n")
        quiet = {"stdout": subprocess.DEVNULL, "stderr": subprocess.DEVNULL}
        env = dict(os.environ, TAG="v1.0.0", GIT_CEILING_DIRECTORIES=folder,
                   GIT_AUTHOR_NAME="t", GIT_AUTHOR_EMAIL="t@t", GIT_COMMITTER_NAME="t",
                   GIT_COMMITTER_EMAIL="t@t")
        if message is not None:
            subprocess.run(["git", "init", "-q", folder], check=True, env=env, **quiet)
            subprocess.run(["git", "-C", folder, "commit", "-q", "--allow-empty",
                            "-m", message], check=True, env=env, **quiet)
        script = announce_script(release).replace("python ", sys.executable + " ")
        code = subprocess.run(["bash", "-c", script], cwd=folder, env=env, **quiet).returncode
        return os.path.exists(os.path.join(folder, "posted")), code
    finally:
        shutil.rmtree(folder, ignore_errors=True)


if os.name != "nt":
    posted, code = run_announce("Merge pull request #1\n\nChangelog for 1.0.0")
    check("a plain release posts", posted and code == 0)
    posted, code = run_announce("Merge pull request #1\n\nChangelog for 1.0.0 [no-announce]")
    check("a quiet release posts nothing", not posted and code == 0)
    posted, code = run_announce("[no-announce] Changelog for 1.0.0")
    check("a quiet mark at the start counts", not posted and code == 0)
    posted, code = run_announce(None)
    check("an unreadable message posts nothing", not posted and code != 0)

print("%d failed" % len(failures) if failures else "release_tag: all passed")
sys.exit(1 if failures else 0)
