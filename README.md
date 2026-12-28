<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="assets/showmark/banner-dark.png">
    <img src="assets/showmark/banner-light.png" alt="Showmark. Ask about anything on your screen. It marks it and explains it." width="100%">
  </picture>
</p>

<p align="center">
  <img src="https://img.shields.io/badge/macOS-14%2B-12141a?logo=apple&logoColor=white" alt="macOS 14 or later">
  <img src="https://img.shields.io/badge/Apple%20silicon-only-12141a" alt="Apple silicon only">
  <img src="https://img.shields.io/badge/status-beta-2f54eb" alt="Beta">
  <a href="LICENSE"><img src="https://img.shields.io/badge/license-MIT-ffe14d" alt="MIT license"></a>
</p>

<p align="center">
  <a href="#install"><b>Install</b></a> &nbsp;·&nbsp;
  <a href="#use-it"><b>Use it</b></a> &nbsp;·&nbsp;
  <a href="#pick-your-ai"><b>Pick your AI</b></a> &nbsp;·&nbsp;
  <a href="#your-privacy"><b>Privacy</b></a> &nbsp;·&nbsp;
  <a href="#good-to-know"><b>Limits</b></a>
</p>

Stuck on a page, an error or a setting? Ask Showmark. It circles the right spot on **your real screen**, says what it means in plain words, and looks it up on the web when the answer is not in front of you. Nothing to copy, paste or switch to.

<p align="center">
  <img src="assets/showmark/demo.gif" alt="Someone asks what matters on an invoice page. Showmark boxes two overdue invoices, the Export CSV button and the total, and explains each one." width="860">
</p>
<p align="center"><sub>An example on a sample page. The marks and the window are drawn by Showmark's own code.</sub></p>

## What it does

<table>
  <tr>
    <td width="50%" valign="top">
      <img src="assets/showmark/explain.png" alt="Two overdue rows boxed and the total circled">
      <h3>Explain</h3>
      It boxes, circles and numbers things on your screen, with a short answer beside them. It never clicks or types.
    </td>
    <td width="50%" valign="top">
      <img src="assets/showmark/do-it-for-me.png" alt="A task with its steps ticked off, waiting for an OK before the last one">
      <h3>Do it for me <sub>Beta</sub></h3>
      It clicks and types in your apps, step by step. It asks before it sends, buys, deletes or quits something.
    </td>
  </tr>
</table>

- **Looks it up.** Add your own Exa or Brave Search key, and answers from the web come with their sources.
- **Talk or type.** Your voice can be turned into text on your Mac.
- **Any AI.** A plan you already pay for, an API key, or a model on your own Mac.
- **Always yours to stop.** Press <kbd>Esc</kbd> twice and everything stops.

## Install

There is no ready-made download yet, so your Mac builds it. You need an Apple silicon Mac with macOS 14 or later, Python 3.12 or 3.13, and Apple's Command Line Tools with Swift 6 (`xcode-select --install`).

```bash
git clone https://github.com/NITHESH2303/showmark.git
cd showmark
make app     # build it
make open    # open it
```

The app then helps you pick an AI and turn on the Mac permissions it needs. If something is wrong, `make doctor` tells you what and how to fix it.

**To update:** `git pull`, then `make app`.

## Use it

1. Click the pen in your menu bar, or hold <kbd>Control</kbd> + <kbd>Space</kbd> and talk.
2. Ask about what you see.
3. Read the marks and the answer. Press **Do it for me** if you want it done.

| Try asking | What you get |
| --- | --- |
| "What does this error mean?" | The error marked, the cause, and what to try |
| "Where do I turn on dark mode?" | An arrow to the right setting |
| "What matters on this page?" | The important parts, numbered |
| "Look up what HTTP 429 means" | A short answer with its sources |

## Pick your AI

| Choice | What you need |
| --- | --- |
| ChatGPT plan | The Codex command-line app, signed in to your plan |
| OpenAI, Anthropic, Google Gemini, OpenRouter | An API key |
| On your Mac | [Ollama](https://ollama.com) with a model that can see pictures |

Change it any time in **Settings > Models**.

## Your privacy

- **When you ask,** your question, a picture of your screen and some text from the app in front go to the AI you picked. With a model on your Mac, they stay there.
- **When it searches,** the search words go to Exa or Brave.
- **Hidden from the picture:** password fields and common password managers are blacked out. That is a safety net, not a promise, so close anything private first.
- **Your keys** stay in your Mac's Keychain.

More detail is in [SECURITY.md](SECURITY.md).

## Good to know

- **Do it for me** is a beta. It can miss, and it often cannot check its own work, so it ends with "Done. Please check it."
- It works on Apple silicon Macs only.
- There are no automatic updates yet.
- Do not run it at the same time as Freefall: the two share saved data and keys.

## Help out

Found a problem or have an idea? [Open an issue](https://github.com/NITHESH2303/showmark/issues). To change the code, read [CONTRIBUTING.md](CONTRIBUTING.md) first.

## Credits and license

Showmark is built on [Freefall](https://github.com/walidboulanouar/freefall), an open-source project by Walid Boulanouar and its contributors. It is a separate project, not made or endorsed by them. Released under the [MIT License](LICENSE).
