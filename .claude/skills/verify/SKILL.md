---
name: verify
description: Check a change to this addon before committing or opening a PR. Proves a bug with a failing test first, runs the touched tests, the house rules and the change checklist, has a fresh reviewer read the diff, and says in the PR how it was checked.
---

# Verify a change to Tradeskills

Run this before every commit you push for review, and always before a PR.
The game itself is on the owner's PC, so most changes can only be run in our
fake game here. The point is to prove what we can, and to say plainly what
only the real game can show.

Keep the output short: every command below prints only failures and a total.

## 1. A bug fix starts with a failing test

Before changing the code, write a test (or add to the suite nearest the
bug) that fails the way the game failed: the same steps, the same wrong
result. Run it and watch it fail:

    python tools/runtests.py -q <suite word>

Then fix the code and watch the same test pass. A test that never failed
has not shown it would catch the bug. If the bug cannot be shown in the
fake game (a drag, a real tooltip, timing in game), say so in the PR
under "Not checked".

When the fake game itself was wrong (it allowed a call Forever refuses, or
answered differently), fix the stubs in the suite you touched to match the game in the same PR, so
the same kind of miss cannot pass again.

## 2. Act it out in the fake game

Tradeskills suites load the modules they need with `loadfile("Core/....lua")("Blackthornes_TS", ns)` and stub the client around them (see `tools/test_onecharacter.lua` or `tools/test_workerstart.lua`). Load every module the player's steps pass through, not only the one you changed. Write the steps as a suite in `tools/test_<topic>.lua`.

Walk the player's steps, not only the function you changed: open the
window, click the button, fire the event twice in a row, log in with an
old save.

## 3. Run the quick checks

    python tools/runtests.py -q <words for the suites you touched>
    python tools/syntaxcheck.py -q
    python tools/check_house_rules.py
    python tools/checklist_for_change.py

`check_house_rules.py` looks only at lines this change adds. Fix what it
flags, or end the line with `-- house-ok` when it is on purpose. It flags
em-dashes, hype words, questions and "..." in player words; short labels
ending in ":" that are not Title Case; color numbers outside `UI/Theme.lua`
(use a Theme key); old row bands; a check box on a Settings page (use a
switch); a sound that never asks `ns.Muted()`; and a new `L["..."]` key with
no line in one of the five translations (`Locale/xxXX.lua`). On GitHub, `check_locale.py --new` fails that
last one too, and `check_pr_text.py` fails a PR whose title or body names a
person.

`checklist_for_change.py` prints the items in Docs/change-checklist.md that
this change touches. Make sure of each one, or say in the PR why it does not
apply.

Then run the whole suite once (`python tools/runtests.py -q`) before the PR.

## 4. Three tries, then ask

If a check still fails after three rounds of fixes, stop. Tell the owner what
fails and what you tried, in plain words. Never skip, delete or loosen a
test, add a wait, or rerun until it passes to get green. A flaky test gets
its cause found; if it cannot be, take it out and write down why in the PR.

## 5. A fresh review

Once the checks pass and before the PR merges, a reviewer that has not
seen the work reads the diff. The one who wrote the code reads it with the
plan in mind and misses what the plan missed.

Start it as a subagent with a fresh context (the Agent tool, or the
`code-review` skill where the session has it). Give it only:

- the diff: `git diff origin/main...HEAD` saved to a file,
- `.claude/REVIEW.md` (what matters here),
- one line on what the change is for, in the player's words.

Not your reasoning, the tests you ran or what you think is fine. Ask it to
read the code each changed line calls or is called from, and to report only
real problems, each with file, line and how sure it is.

For each finding: fix a real one (a bug fix gets its test, as in step 1)
and run the checks again; answer a wrong one in one line in the PR. After
fixes that touch more than a few lines, a new fresh reviewer reads the new
diff once. One review round per fix round, not a loop until silent; three
rounds is the same stop as step 4.

A change that only touches notes (Docs/, CLAUDE.md, NEWS.md) or a
"Refresh shipped data" commit needs no review. A release PR ("Changelog
for X.Y.Z") and an outside PR have their own steps.

## 6. Say how it was checked

Every PR body ends with these lines:

    Checked: tests | fake game | in game | none yet
    Not checked: <what only the real game can show, or "nothing">
    Reviewed: <N> found, <N> fixed | nothing found | not needed (notes only)

Pick every word that is true on the Checked line. The "PR text" check
fails a PR with no `Reviewed:` line. "in game" only when the owner
(or a screenshot from his PC) showed it working.

## 7. When something slips through

A miss the tests did not catch, that could be spotted from a diff, gets an
item in Docs/change-checklist.md in the same PR as its fix.
