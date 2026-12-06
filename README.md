# Aide

**Voice assistant for Mac. Hold ⌥ and talk — it sees your screen and does things for you.**

**Website & download: https://whrjsgnl03.github.io/Aide/** · [한국어 설명은 여기 → README.ko.md](README.ko.md)

Aide lives in your menu bar. Ask a question out loud, and an AI answers — and reads the answer back to you.
Ask it to *do* something ("open my last email", "fill this form", "find the cheapest one on this page"),
and it looks at your screen and clicks and types for you.

It runs on the AI subscription you already have (Claude Code, OpenAI Codex or Google Antigravity),
so there are no API keys or per-request costs.

---

## What it can do

| | |
|---|---|
| 🎙 **Talk to it** | Hold **⌥ Option**, speak, let go. Or just say **"Hey Aide"**. |
| ⌨️ **Type to it** | Press **⌥⌘ (Option + Command)** to open a chat window. Press again to close. |
| 👀 **See your screen** | It sends a picture of the window you're looking at, so "what is this?" just works. |
| 🖱 **Do things for you** | Clicks, types and moves through apps in the background, without taking over your mouse. |
| 🌐 **Drive Chrome fast** | With the Aide Chrome extension it reads and clicks web pages directly — much faster than screenshots. |
| ✏️ **Draw on screen** | It can circle, point and number things right on your screen, or sketch a diagram on a board. |
| 🔊 **Read answers aloud** | Mac voices, a built-in offline voice (Supertonic 3), or Gemini / OpenAI voices with your own key. |
| 💧 **Water-drop face** | While you talk, a water drop with the AI's logo floats on screen and ripples with your voice. Click it to open the chat. |
| 🌏 **Korean / English** | The whole app — menus, the AI's answers, speech recognition, voices — switches between Korean and English. |
| 💬 **Remembers conversations** | Each conversation is kept as a room you can go back to. Say "new conversation" to start fresh. |

Press **Esc** any time to stop it.

---

## What you need

- **A Mac with Apple Silicon** (M1 or later). Intel Macs are not supported yet.
- **macOS** — built and tested on macOS 27. Older versions (from macOS 13) may work but are untested.
- **At least one AI CLI, installed and logged in** (this is what Aide talks to):
  - [Claude Code](https://docs.claude.com/en/docs/claude-code) — `claude`
  - [OpenAI Codex CLI](https://github.com/openai/codex) — `codex`
  - Google Antigravity CLI — `agy`
- **[cua-driver](https://cua.ai)** — the tool that lets the AI see and control apps.
  Aide can install it for you from the menu (*AI Connection › Install cua-driver*).
- **Google Chrome** (optional) — for the fast browser extension.

---

## Install

1. Download **`Aide.dmg`** from the [website](https://whrjsgnl03.github.io/Aide/) or [Releases](https://github.com/whrjsgnl03/Aide/releases) and open it.
2. Drag **Aide** into the **Applications** folder.
3. Open Aide. Because the app is not notarized by Apple yet, macOS will block it the first time:
   open **System Settings › Privacy & Security**, scroll down, and click **Open Anyway**.
4. The Aide icon appears in the menu bar.

### First-time setup

A **Setup Guide** opens the first time you launch Aide and walks you through everything below, one button per step,
with live checkmarks. You can reopen it any time from the menu (*Setup Guide…*). The steps:

1. **Permissions** — turn on each one Aide asks for:
   - **Accessibility** (to see and control apps)
   - **Microphone** (to hear you)
   - **Speech Recognition** (to turn your voice into text)
2. **AI Connection** — check that your CLI is found, then click **Test Connection**.
   If cua-driver is missing, click **Install cua-driver** and follow the terminal window.
3. **Check cua-driver permissions…** — cua-driver needs its own Accessibility and Screen Recording permissions.
4. **Chrome Extension › Install…** (optional) — Chrome's extension page opens with instructions:
   turn on *Developer mode*, click *Load unpacked*, paste the folder path (it's already copied), and select.
   The menu shows **✓ connected** when it works.
5. **Language** — *Same as Mac* by default. Pick **한국어** or **English** to change it.

---

## How to use

| Do this | To |
|---|---|
| Hold **⌥** for a moment, speak, release | Ask by voice |
| Say **"Hey Aide"** (or "하이 에이드"), then your question | Ask hands-free (off by default — turn it on in the Setup Guide or the menu) |
| Press **⌥⌘** | Open / close the chat window |
| Click the **water drop** | Open the chat window |
| Drag the water drop | Move it |
| Press **Esc** | Stop what it's doing |
| Say or type **"new conversation"** | Start a fresh conversation |

Things to try:

- "What's on my screen?"
- "Summarize the page I'm reading in Chrome."
- "Circle the settings button."
- "Rename these files by date."
- "Draw how TCP handshake works."

Aide does most things without asking. It **always asks first** before anything you can't undo —
paying, sending email or messages, permanently deleting files, or submitting forms.

---

## Menu overview

- **AI** — pick Claude, Codex or AGY.
- **Model** / **Thinking level** — faster or smarter. `low` is the default and fastest.
- **Tools** — *Everything* (skills, browser, web search, shell, screen) or *Fast* (screen control only).
- **"Hey Aide" wake word** — on/off.
- **Read answers aloud** — on/off.
- **Voice** — Mac voices, local Supertonic voices (built in, free, offline), Gemini or OpenAI voices (need your own API key, stored in the Mac's Keychain).
- **Language** — Same as Mac / 한국어 / English.
- **New Conversation**
- **AI Connection** — where each CLI is, connection tests, custom paths.
- **Chrome Extension** — install and status.
- **Permissions** — quick links to System Settings.

---

## Updates

Aide checks GitHub for a new version when it starts and once a day.

- When there's a new version, Aide tells you, and the menu shows **Install Aide x.y.z**.
- With **Update Automatically** on (the default), it downloads the update in the background and installs it
  the next time you haven't used Aide for 2 minutes. It restarts by itself.
- Before installing, Aide checks that the new app is **signed with the same certificate** as the one you have.
  If it isn't, the update is refused.
- Turn **Update Automatically** off in the menu if you'd rather update by hand. You can always choose **Check for Updates…**.

## Privacy and security

- Aide has **no server**. Your voice is turned into text **on your Mac** (Apple's on-device speech recognition when available).
- Your question and a screenshot of the target window go **only to the AI CLI you chose** (Claude, Codex or AGY), under that service's own terms.
- The built-in voice runs **fully offline**. Gemini / OpenAI voices send the answer text to that service.
- API keys for voices are kept in the **macOS Keychain**, never in files.
- Update checks only ask GitHub for the latest release; nothing about you is sent.
- The Chrome extension talks to Aide **only on your own Mac** (`127.0.0.1`) and must present a random secret token. Nothing else on your network can reach it.
- Aide only listens to the microphone while you hold ⌥. The "Hey Aide" wake word is **off by default**; if you turn it on, the microphone keeps listening for it (the orange mic dot in the menu bar shows this), and what it hears never leaves your Mac.

---

## Build from source

Requirements: Xcode (Swift 5.9+), Apple Silicon Mac.

```bash
git clone https://github.com/whrjsgnl03/Aide.git
cd Aide

swift build                 # compile
swift test                  # run the tests

scripts/build-app.sh --dev  # test build → build.noindex/Aide Dev.app (separate settings, not installed)
scripts/build-app.sh        # build and install → ~/Applications/Aide.app
scripts/make-dmg.sh         # make the installer → dist/Aide.dmg
```

To publish a new version: raise the number in `VERSION`, commit, then run
`scripts/release.sh "what changed"`. It builds the DMG and creates the GitHub Release (`vX.Y.Z`) that installed copies update from.
It refuses to run without the "Aide Self Sign" certificate, because auto-update only installs apps signed with the same certificate.

The first app build runs `scripts/fetch-supertonic.sh`, which downloads about 450 MB once
(ONNX Runtime from Microsoft's official NuGet package, and the Supertonic 3 voice model from Hugging Face)
into `build.noindex/vendor/`. These are not stored in git.

Signing: if your Keychain has a code-signing certificate named **"Aide Self Sign"**, builds use it, so macOS
permissions survive rebuilds. Otherwise the app is ad-hoc signed and you may need to re-grant permissions after each build.

### Project layout

```
Sources/AideCore/     Logic with no UI — AI backends, prompts, wake word, voice choice, text cleanup (unit-tested)
Sources/Aide/         The app — menu bar, windows, water drop, audio, speech, Chrome bridge, built-in voice engine
Sources/COnnxRuntime/ ONNX Runtime C headers (the library itself is loaded at run time from the app bundle)
site/                 The website (GitHub Pages, published automatically on push)
Resources/            App icon, menu icon, Chrome extension
scripts/              Build, DMG and download scripts
Tests/AideCoreTests/  Tests
```

**Working on Aide with an AI coding agent?** Read [`AGENTS.md`](AGENTS.md) first — it is the full hand-off
document: how every part works, rules that must not be broken, past mistakes, and a log of every change.

---

## License

Aide's own code is released under the [MIT License](LICENSE).

## Credits and licenses

- **Supertonic 3** text-to-speech by [Supertone](https://github.com/supertone-inc/supertonic) —
  inference code adapted from their official Swift example (MIT). The voice model is under the
  **BigScience Open RAIL-M** license, which includes use restrictions that apply to anyone using it;
  the full text ships inside the app at `Aide.app/Contents/Resources/Licenses/`.
- **ONNX Runtime** by Microsoft (MIT) — license and third-party notices ship in the same folder.
- **cua-driver** by [Cua](https://cua.ai) — installed separately.
- AI logos shown in the water drop are taken from the AI apps installed on your own Mac, and belong to their owners.
