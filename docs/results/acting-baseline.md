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
