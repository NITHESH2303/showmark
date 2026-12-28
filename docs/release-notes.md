# Showmark 0.3.1 (Beta)

Ask about anything on your screen. Showmark marks it and explains it.

**Explain.** It boxes, circles and numbers what matters on your real screen, with a short answer beside it. When the answer is not on screen, it can search the web and show its sources.

**Do it for me (Beta).** It clicks and types in your apps, and asks before it sends, buys, deletes or quits something. It can miss, so check the result.

**Any AI.** A ChatGPT plan, OpenAI, Anthropic, Google Gemini, OpenRouter, or a model on your own Mac.

### Get it

**Download:** get `Showmark.dmg` below, open it and drag Showmark to Applications. You need an Apple silicon Mac with macOS 14 or later.

This build is not signed with an Apple Developer ID and is not notarized, so macOS blocks it the first time. Try to open it once, then go to **System Settings → Privacy & Security** and choose **Open Anyway**. Only do this if you trust this source.

**New here?** Follow [your first five minutes](https://github.com/NITHESH2303/showmark#your-first-five-minutes).

**Or build it yourself:**

```bash
git clone https://github.com/NITHESH2303/showmark.git
cd showmark
make app && make open
```

Building needs Python 3.12 or 3.13 and Apple's Command Line Tools with Swift 6.

### Known limits

- "Do it for me" often cannot check its own work.
- No automatic updates, and no Windows or Linux version.
- Do not run it at the same time as Freefall: the two share saved data and keys.
