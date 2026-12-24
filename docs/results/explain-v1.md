# Explain v1 verification

## Run locally

Open `app/build/Freefall.app` and complete onboarding. Give Freefall Screen Recording and the macOS permission labelled Accessibility or Control Other Apps, depending on system version. Enable Microphone for push to talk. Choose a vision model. For local use this Mac has Ollama's `qwen3-vl:4b-instruct` installed.

- In **Explain**, type a question or use push to talk. The answer card is written in plain language. When the model can locate the relevant control, it also points or draws.
- Use the viewfinder button by the question field to select a region. Draw or blur on the frozen selection before asking. **Settings > Shortcuts** can assign a hotkey to the same action.
- **Settings > Models > Look things up on the web** enables Exa or Brave after a key is saved and the recipient disclosure is accepted. Search is disabled in Private mode. History shows the normalized query. The answer footer names sites returned by the lookup.
- **Stop** or Escape twice cancels a pending answer, including a lookup.

## What was exercised

The signed app passed its built-in offline onboarding smoke test with the disclosure gate holding until acceptance. The focused Python suite passed 71 tests covering lookup contracts, network failure and timeout, Stop, crop isolation, and rejection of input commands in Explain. The macOS tests passed 738 checks with the baseline speech-render test excluded. The protocol suite passed in Python, Swift and Rust.

The full `make ci` run remained blocked. The baseline speech-render test hung on this Mac and was stopped. The concurrent Rust run hit Freefall’s per-user acting lock. The same Rust client end-to-end suite passed independently. The Python coverage run failed a deny-pattern timing test and was stopped after the failures in the other gates. The baseline installer failure and disk image fixture error also reproduced in an isolated retry. [Last 30 lines of `make ci`](ci-tail.txt)

## Model evaluation

The practice set uses synthetic screenshots, the local `qwen3-vl:4b-instruct` model, and lookup responses from fixed RFC excerpts. The harness records what the brain sends to the overlay without moving the mouse or pressing keys. The timing is from request start to the first spatial command and excludes overlay animation. Correctness and mark placement are evaluated against the [practice questions and answer key](explain-questions.md).

The first benchmark revision revealed that the model could answer in the same turn as a lookup and invent a citation before it saw results. The implementation now holds the answer until the results arrive. The final app also replaces the model’s Sources footer with hosts returned by search. All 15 search rechecks looked up the status and showed the expected RFC Editor hostname in the footer.

| Measure | Target | Observed |
| --- | --- | --- |
| Correct answers | At least 48 of 60 | 57 of 60 |
| First mark correct for the five location questions | At least 90% | 12 of 15 (80%) |
| Looked up answers to questions that needed search | At least 14 of 15 | 15 of 15 |
| Explained missing information rather than guessing | 6 of 6 | 3 of 6 |
| Written answer understandable with marks hidden | At least 54 of 60 | 60 of 60 |
| Synthetic private text in a lookup | 0 | 0 |
| Commands posting clicks or keys | 0 | 0 |
| Median time to first spatial mark without search | Under 4 s | 3.06 s across 45 runs |

On code question 09, all three answers put the colon in the correct place in words, but all three first marks landed earlier on the line. On question 20, the model called the sum of four months an annual total in all three runs. Those two acceptance targets remain unmet. The benchmark uses image coordinates without macOS accessibility tables, so the window-movement test is a separate live check.

[Raw 60-run evaluation](explain-runs.jsonl) · [Search recheck with the app-authored footer](search-verified-runs.jsonl)

## Manual checks on a permitted Mac session

These checks require the user's macOS permission grants. The two hosted endpoints also need a key for the selected service.

1. Ask where to enable Dark appearance in System Settings. Move the window while the mark is visible and check that it follows the control or disappears.
2. Select synthetic text that includes a word to hide. Blur the word, ask about the surrounding text, and check that the hidden content is absent from the answer.
3. Turn on the chosen lookup service, accept its disclosure and ask about a public error code. Check the exact phrase in History and the Sources footer. Repeat in Private mode and confirm that History shows no lookup.
4. Press Stop during a real lookup. Confirm that no answer appears after Stop.

[Baseline results](baseline.md) · [Box render](practice-screens/draw-box.png) · [Step render](practice-screens/draw-step.png) · [Answer-card render](practice-screens/draw-answer-short.png)

The images are native overlay renders on the bundled practice fixture.
