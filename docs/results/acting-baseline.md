# Acting baseline: after merging Freefall a85dec9

Date: 25 December 2026. Merged commit: `a85dec96ac00fbbd59b36a1f308a3b57c9a1c16a`.
Our version before it: tag `before-upstream`.

## Simulated Mac (no AI, no screen, no real clicks)

- `scripts/e2e_suite.py --cases 100 --dry-run`: 100 cases valid.
- `scripts/e2e_suite.py --agent scripted --check`: 100 of 100 pass.

This proves the machinery, not the AI's skill.

## Test failures, ours and theirs

| Test | Our merged version | Freefall's own a85dec9 |
| --- | --- | --- |
| `test_install_script.py::test_missing_release_fails` | Fails | Fails the same way. It also failed before the merge. This Mac's curl words the error differently |
| `test_appimage_client_wait.py::test_client_timeout_gives_recovery_without_starting_a_brain` | Fails (10 s limit) | Fails too. It tests the Linux launcher, which this app does not use |

`test_share_personal_data_asks.py::test_long_inputs_stay_fast` and
`test_install_script.py::test_bad_or_missing_hash_installs_nothing[missing]` failed once
while several suites ran together, and passed when run alone.

Swift: `onDeviceVoiceRendersTheReply` is left out, because it hangs on this Mac with or
without our changes.

## Decisions made in the merge

- A new Explain question replaces the open one, as before. While a list of questions runs,
  a new question waits in the list instead: replacing one would have ended the rest.
- A question about a selected region is refused while something else runs. Freefall's
  queue keeps only text, so the selected picture would have been lost.
- A request typed while a "Do it for me" task runs now waits its turn. It used to be
  refused as busy. This is Freefall's new behavior.
- `get_search` loads with Freefall's delayed modules, not at the top of `session.py`:
  at the top it slowed the start their update speeds up.
- With web search on, the "only your voice leaves this Mac" line is not shown, because a
  search also sends text out.

## How far the final code was tested

Swift: all 843 tests pass on the final code. Python: a full run found one real failure (the
`get_search` import), since fixed. The full run after that fix was stopped partway: 4 of 7
parts passed, 3 did not finish, and no failure had shown.

## Typing is confirmed before it counts (Task 4)

Freefall pull request #250 at `047918c5`, plus one fix of ours.

- In "Do it for me", typing that cannot be confirmed now stops the task instead of
  counting as done. `type_not_delivered`: the full text did not arrive.
  `type_unverified`: it could not be checked.
- **The trade-off:** apps with no readable text field, such as Calculator, now stop with
  `type_unverified` even when the typing worked. We keep this: stopping honestly is the
  point of this stage.
- **Our fix:** the pull request accepts text of nearly the right length, to allow for
  autocorrect. That also accepted "Hello from prac" for "Hello from practice". Text
  missing its end no longer counts. A trimmed space or line break at the end still does.
- **Still accepted by mistake:** a few letters lost from the middle look the same as
  autocorrect.
- **Password fields** are never read back, so typing there still counts as done without
  being confirmed.
- Swift: all 880 tests pass (`onDeviceVoiceRendersTheReply` left out).

## Clicking a row selects it (Task 5)

Freefall pull request #1499 at `442aa1d9`, plus one fix of ours.

- In "Do it for me", a click on a sidebar or list row now selects it through macOS. Buttons
  and text fields inside a row still come first.
- **Our fix:** the pull request said done as soon as macOS accepted the request. The row is
  now read back for up to about 0.3 s. If it is not selected, the step fails with
  `row_not_selected`.
- Tried on a real Mac list in a test window, with one row that refuses selection: macOS
  accepted all three requests but selected only the two normal rows. The read-back was right
  for each. Finder and System Settings have not been tried.
- **Not covered:** a row that macOS will not select this way gets a plain click, as before,
  and that click is not confirmed.
- Swift: the full run passed 339 + 406 tests, then the app tests crashed in `KeyPresence`
  (Freefall's code, not changed by this work). The app tests (146) then passed 3 of 3 runs.
  Likely cause, not proven: two tests using its shared memory at the same time.
  `onDeviceVoiceRendersTheReply` was left out.

## "I can't tell" is not "done" (Task 6)

Freefall pull request #408 at `e5526a45`, plus two wording fixes of ours.

- The built-in checker cannot judge a screen and always answers 0.5. That no longer counts as
  done: the task ends `unverified` and the action is not repeated.
- **On this Mac nearly every "Do it for me" task will now end as "Done, but I could not
  confirm it"**, because no OpenAI key is saved for a checker that can judge a screen.
- **Lists stop early:** `unverified` counts as a failure in a list of tasks, so "do A, then B"
  stops after A unless the request says to keep going.
- **Our fixes:** the answer card said `step_done was inconclusive (p=0.5)`; it now says to
  check the result yourself. A follow-up request was told the task was "not finished", which
  invites doing it twice; it is now told the check could not confirm it.
- Python: every test file that uses the checker or the shared session helpers passes (not the
  whole suite). Eight tests relied on 0.5 counting as done and now use a checker that answers.
- Swift: core and client tests pass (340 + 406). The app tests crashed again in `KeyPresence`
  in the full run, then passed 3 of 3 repeat runs (146 tests).

## The "Do it for me" button (Task 7)

- Sits beside Copy and Insert, only in Explain and only under a real answer. It sends
  `Do this for me: <your question>`, never the answer, then the app goes back to Explain
  when the work ends, fails to start, or loses its connection.
- **Beyond the plan:** Explain usually answers on a card drawn on screen, and that text never
  reached the app's box, so the button would rarely have appeared. The box now shows it too.
- One press per answer once the work has started. Requests queued behind it finish first.
- **Known limit:** if the AI ends by asking a question back, the app is in Explain again by
  the time you reply.
- **Lists:** decided on 26 December 2026 that a list stops after a task that could not be
  confirmed. A list means numbered or bulleted lines, or requests typed while one runs. "Do A,
  then B" in one sentence is a single task.
- `KeyPresence` now has a lock; that was the crash noted under Tasks 5 and 6.
- Swift: 902 tests pass in one run (`onDeviceVoiceRendersTheReply` left out). Not yet tried
  in the real app.
