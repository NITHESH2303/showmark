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
  <a href="https://github.com/NITHESH2303/showmark/releases/latest/download/Showmark.dmg"><b>Download for Mac</b></a> &nbsp;·&nbsp;
  <a href="#install"><b>Install</b></a> &nbsp;·&nbsp;
  <a href="#your-first-five-minutes"><b>First steps</b></a> &nbsp;·&nbsp;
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

You need an **Apple silicon Mac** (M1 or newer) with **macOS 14 or later**. Everything else is inside the download.

1. **[Download Showmark.dmg](https://github.com/NITHESH2303/showmark/releases/latest/download/Showmark.dmg)** (73 MB), open it, and drag Showmark to Applications.
2. Open Showmark. **macOS blocks it the first time.** Close the warning, but don't move the app to the Trash.
3. Open **System Settings > Privacy & Security**, scroll down to **Security**, and click **Open Anyway**.

You see that warning because Showmark is free and not signed with a paid Apple developer account, so Apple has not checked it. Click Open Anyway only if you trust this project. The code is all here, and you can [build it yourself](#build-it-yourself) instead.

## Your first five minutes

The app walks you through these steps when it opens.

1. **Choose your AI.** Use an account you already have ([which one?](#pick-your-ai)). None yet? Pick **Just looking? Use the Demo model** to look around. The demo is scripted, so it doesn't answer real questions.
2. **Read what is sent, and to whom.** Nothing leaves your Mac until you agree.
3. **Turn on the permissions.** Each button opens the right page in System Settings. If macOS asks to quit and reopen the app, do it. Setup continues where you left off.

   | Permission | Why |
   | --- | --- |
   | Screen Recording | To see what you ask about |
   | Accessibility (**System & App Protection Override** on macOS 27.3 or later) | To click and type for you |
   | Microphone | Only if you want to talk |

4. **Ask your first question.** Open any web page, click the pen in your menu bar, and choose **Explain what is on my screen**.

### If something goes wrong

| You see | Try this |
| --- | --- |
| "Showmark" can't be opened | Step 3 of [Install](#install). The button shows for about an hour after you try to open the app |
| It can't see your screen | Turn on Showmark under **Privacy & Security > Screen Recording**, then quit and reopen it |
| No answer, or a sign-in or key error | Check your AI in **Settings > Models** |
| macOS asks for permissions again after an update | Turn them on again. This happens because the app isn't signed |
| A mark is in the wrong place, or anything else | [Tell me what happened](https://github.com/NITHESH2303/showmark/issues/new/choose). A screenshot helps, but hide anything private first |

## Use it

1. Click the pen in your menu bar and type, or hold <kbd>Control</kbd> + <kbd>Space</kbd> and talk.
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
| ChatGPT plan | [OpenAI's Codex command-line app](https://github.com/openai/codex). Install it, then press **Sign in with ChatGPT** in Showmark. No API key needed |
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
- There are no automatic updates yet. To update, download the new version and replace the old one.
- Do not run it at the same time as Freefall: the two share saved data and keys.

## Build it yourself

You need Python 3.12 or 3.13 and Apple's Command Line Tools with Swift 6 (`xcode-select --install`).

```bash
git clone https://github.com/NITHESH2303/showmark.git
cd showmark
make app     # build it
make open    # open it
```

If something is wrong, `make doctor` tells you what and how to fix it. To update, run `git pull`, then `make app`.

## Help out

Found a problem or have an idea? [Open an issue](https://github.com/NITHESH2303/showmark/issues/new/choose). To change the code, read [CONTRIBUTING.md](CONTRIBUTING.md) first.

## Credits and license

Showmark is built on [Freefall](https://github.com/walidboulanouar/freefall), an open-source project by Walid Boulanouar and its contributors. It is a separate project, not made or endorsed by them. Released under the [MIT License](LICENSE).
