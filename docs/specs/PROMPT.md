# The prompt

Paste everything in the box into a new session on `nathanieluriri/all4one`. If a session ends early, paste it again in a new one: it goes on where the last one stopped.

```text
Build everything described in the specifications of this repo, from beginning to end, using the gauntlet loop (/gauntlet-loop:gauntlet-loop).

START
1. The specifications are on the branch claude/nice-hamilton-e27ppr, in docs/specs. Fetch that branch and start your own work from it, so the specs, artwork and code in it are part of your branch.
2. If GAUNTLET.md exists at the repo root of that branch or of a newer work branch, read it first and go on from where it stopped. Do not redo parts that passed.
3. Read docs/specs/README.md, then files 1 to 6, completely. Watch the two films in docs/specs/art/splash and look at every picture in docs/specs/art/sheets before you write code.

HOW TO WORK
- Follow the parts and the order in docs/specs/6-checks.md. For each part: build it, test it, use it for real, then give it to a fresh critic that sees only the spec, the bar, the app and the evidence. Fix everything it confirms, add a lasting test for each bug, then use a new critic. Repeat until it passes.
- There is no time budget, no limit on rounds and no limit on agents. This replaces the limits in the gauntlet-loop skill. Do not stop after three rounds, do not hand over half-done parts, do not leave a "next steps" list instead of doing the steps.
- You are finished only when every row of the acceptance list is proven, every part passed, and two fresh critics in a row find nothing to fix in the whole app.
- Do not ask me anything. Every answer is in docs/specs/1-decisions.md. If something is missing, choose what feels warmest and simplest for a first-time reader, costs nothing to run and is easy to undo, write it in GAUNTLET.md, and go on.
- If one thing is blocked, note it, work on the next part, and come back to it.
- After every round update GAUNTLET.md, commit and push, so nothing is lost if the session ends.

WHAT I ALLOW
- Pushing to your work branch as often as you like, and running the workflows in this repo.
- One public prerelease named voices-1 on this repo, with the voice packs and their licence files, exactly as docs/specs/1-decisions.md describes. No other release.
- Cloning the five public animation libraries named in docs/specs/4-motion.md for reading.
- No pull request, unless I ask for one.

MY RULES
- No sign of AI anywhere: no co-author lines, no "generated with", no session links, in commits, code, docs or releases.
- Never use em dashes in anything you write.
- Almost no code comments: only a reason the code cannot show.
- Free and open source only, no new running costs, no new dependency unless it clearly pays for itself. Simple beats clever.
- Never skip, weaken or delete a test to get green. Never claim something you did not see working.

THE FEELING
The app must feel alive and make readers feel at home. Every tap answers. The splash makes people smile. The buddy is somebody. The animations look at least as good as the originals, in our colours and in the reader's language, and all of them are on by default with an easy way to turn each one off. When you are unsure whether something is good enough, it is not: make it better and show it to a new critic.

At the very end tell me in plain words: what is new, what the critics kept finding, the numbers before and after, anything you could not do and why, and how to install the test build on my phone.
```
