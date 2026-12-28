# Contributing

Thanks for helping. Showmark is small, so a clear issue is worth as much as a pull request.

**Reporting a problem.** Say what you asked, what you expected and what happened. In the app, Settings > About > **Copy a report** adds your versions and settings. It holds no keys and nothing from your screen.

**Changing the code**

1. Open an issue first for anything bigger than a small fix.
2. Keep one topic per pull request, with a test that fails before the change and passes after it.
3. Try it on a real Mac and say what you saw.

```bash
make app                                                  # build
.venv/bin/python -m pytest -q tests/test_guide.py         # one part of the Python tests
app/scripts/test.sh --filter OwnLookTests                 # one part of the Mac tests
```

**Safety comes first.** Showmark can click and type, so a change must never make it ask less before it sends, buys, deletes or enters a password.

Clicking, voice, capture and safety come from the project Showmark is built on. A general fix there helps more people if you send it [upstream](https://github.com/walidboulanouar/freefall).
