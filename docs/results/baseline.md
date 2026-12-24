# Pinned Freefall baseline

The baseline is Freefall `9c4912dd4ae3ff9a6736c58af90fafb826fee931` on Apple silicon with macOS 27.3 and Python 3.13.14. It ran in a detached worktree. The `explain` branch includes the original commits from PR #631.

## Automated checks

- Python baseline `make test` reported 7,380 passed, 46 skipped, one failure and one fixture error. `test_missing_release_fails` received a raw curl error rather than the expected installer message. `test_bad_hash_keeps_the_existing_install` failed in the `hdiutil` fixture.
- The baseline Swift runner reached the existing on-device speech test and stalled after reporting a leaked continuation in `render(_:to:)`. The runner was stopped. An isolated VoiceOver test also confirmed that the baseline hard-coded the pre-macOS-27 permission label.
- The baseline was built through the Swift test target. The signed app and onboarding smoke test were built from the Explain branch.

## Five Guide tasks

The same local Ollama model, `qwen3-vl:4b-instruct`, ran on five synthetic practice screenshots. Commands were recorded in memory and no macOS input was posted. Timing was recorded at the first spatial mark, excluding the answer card. The first request included a cold model load. This measured model and brain behavior, outside the live desktop capture and overlay.

| ID | Practice screen | Answer correct | First mark correct | Time to first mark |
| --- | --- | --- | --- | --- |
| 01 | Settings | Yes | Yes | 63.20 s |
| 02 | Spreadsheet | Yes | Yes | 14.47 s |
| 03 | Service status | Yes | Yes | 10.64 s |
| 04 | Code | Yes | No, the mark pointed into the first line before the missing colon | 15.44 s |
| 05 | Sign-ups chart | Yes | Yes | 14.18 s |

[Raw baseline runs](baseline-runs.jsonl) · [Practice questions and answer key](explain-questions.md)
