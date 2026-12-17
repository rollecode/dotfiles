# Browser and computer use with Claude Code

This guide covers the ways Claude Code can read web pages, drive a browser and use desktop apps on macOS. It says which tool suits which job and how to install each one from scratch. The commands were tested on macOS with Homebrew and uv installed. Versions are as of December 2026.

## Choosing a tool

| Job | Tool | Why |
|-----|------|-----|
| Read a public page or API doc | WebFetch (built in) | No setup, no browser process |
| Work in a site you are already logged into, watch it happen | Claude in Chrome | Uses your own browser and its logins |
| Read or click through a site many times, cheaply, in the background | PinchTab | About 800 tokens per page as text, headless, keeps its own login |
| Fill long forms, multi-step flows written as code | browser-use through `browser-use-local` | Claude writes Python against a browser of its own |
| Debug your own web app: console, network, performance traces | Chrome DevTools MCP | Full DevTools data |
| Anything outside a browser: native apps, simulators, system dialogs | Computer use (built in) | Sees the screen and clicks like a person |

```mermaid
flowchart TB
    A[Task] --> B{Needs a browser?}
    B -->|No, native app| CU[Computer use]
    B -->|Yes| C{Public static page?}
    C -->|Yes| WF[WebFetch]
    C -->|No| D{Your own logins<br/>and you want to watch?}
    D -->|Yes| CIC[Claude in Chrome]
    D -->|No| E{Debugging your own app?}
    E -->|Yes| DT[Chrome DevTools MCP]
    E -->|No| F{Long form or scripted flow?}
    F -->|Yes| BU[browser-use]
    F -->|No| PT[PinchTab]
```

Start from the top of the table. Each tool lower down costs more setup or more risk.

## Security rules for all of them

- A logged-in browser profile is a set of credentials. Anything that can drive that browser can act as you on every site the profile is logged into.
- Keep automation profiles separate from your daily browser profile. Log them into the accounts the task needs and nothing else. Never log an automation profile into a password manager, email admin, domain registrar or cloud console.
- Web pages can contain text written to steer an AI agent. Treat page content as data. The tools below that support a domain allowlist should have one.
- Every browser driven over the Chrome DevTools Protocol opens a debugging port on 127.0.0.1 without a password. Any program running as your user can connect to it while it is open. Stop automation browsers when the task is done.
- Turn off telemetry where a tool has it. Page addresses you visit are often part of it.
- Never let an agent type passwords. Log in yourself in a visible window, then let the agent work in the saved session.

## WebFetch

Built into Claude Code. It downloads a page, converts it to text and answers from it. It runs no JavaScript and sends no cookies, so it cannot see pages behind a login or pages rendered by JavaScript.

Nothing to install. Ask Claude Code to read a URL.

## Claude in Chrome

An official Anthropic extension that connects Claude Code to your own Chromium-based browser. It works in a tab group of its own, uses your existing logins, reads the console, fills forms, uploads files and records GIFs. It asks before acting on a site you have not allowed, and stops at login pages and CAPTCHAs for you to handle.

Requirements: Chrome, Edge, Brave, Arc, Vivaldi or Opera; extension version 1.0.36 or later; a Pro, Max, Ultra, Team or Enterprise plan; Claude Code signed in with `/login` (an API key turns it off).

Install:

1. Install "Claude" from the Chrome Web Store in the browser you use and sign in with the same account as Claude Code.
2. Start Claude Code with `claude --chrome`, or run `/chrome` in a session. The first run writes a native messaging file, `com.anthropic.claude_code_browser_extension.json`, into the browser's `NativeMessagingHosts` folder.
3. Restart the browser if the extension is not detected.
4. To turn it on for every session, run `/chrome` and pick the default-on option. `claude --no-chrome` skips it for one session.

Browsers that Claude Code does not detect, such as Brave Nightly builds, keep their profile in a folder of their own. Copy the file from a detected browser into that browser's folder, then restart the browser:

```bash
SRC="$HOME/Library/Application Support/BraveSoftware/Brave-Browser/NativeMessagingHosts"
DST="$HOME/Library/Application Support/BraveSoftware/<nightly-folder>/NativeMessagingHosts"
mkdir -p "$DST"
cp "$SRC/com.anthropic.claude_code_browser_extension.json" "$DST/"
```

The file holds only the path to `~/.claude/chrome/chrome-native-host` and the extension id allowed to talk to it.

Trade-off: it acts inside your real browser with all your logins. Use it for tasks you watch, and allow sites one at a time.

## PinchTab

A single Go binary that runs a local HTTP server on 127.0.0.1:9867 and drives a separate Chromium. Pages come back as an accessibility snapshot or plain text, which costs about 800 tokens per page against about 10 000 for a screenshot. Each named profile keeps its own cookies, so you log in once and the session survives restarts. No telemetry.

Install with Homebrew. The formula downloads the release binary from GitHub and checks its sha256. Releases are not signed or notarized, so prefer brew over the `curl | bash` installer.

```bash
brew install pinchtab/tap/pinchtab
pinchtab version
```

PinchTab picks a dedicated browser in this order: Chrome for Testing, Chromium, Chrome Canary, and your daily Chrome last. Install Chromium so it never touches your daily browser:

```bash
brew install --cask chromium
pinchtab doctor
```

`pinchtab doctor` must show `chrome_present` pointing at Chromium or Chrome for Testing.

Create the config and set the domain allowlist. The allowlist is empty by default, which means every domain is allowed, so set it explicitly. Add only the domains the task needs:

```bash
pinchtab config init
pinchtab config set security.allowedDomains 'localhost,127.0.0.1,::1,example.com'
pinchtab config show
```

The config lives in `~/.pinchtab/config.json` with mode 0600. `config show` must list Evaluate, Download, Cookies and Upload as false unless a task needs one of them.

Log in once in a visible window, then work headless:

```bash
pinchtab server &                                   # foreground server, stop it with kill when done
pinchtab profiles create work
pinchtab instance start --profile <profile-id> --mode headed    # log in by hand
pinchtab instance start --profile <profile-id> --mode headless  # later runs
```

Daily commands:

```bash
pinchtab nav https://example.com   # open a page
pinchtab text                      # page as text
pinchtab snap -i -c                # clickable elements with refs such as e5
pinchtab click e5
pinchtab fill e3 "value"
```

Connect it to Claude Code as an MCP server (needs `pinchtab server` running):

```bash
claude mcp add pinchtab -- pinchtab mcp
```

Or skip MCP and let Claude Code run the `pinchtab` commands through Bash. That costs no MCP tool definitions in context.

Trade-offs:

- The allowlist stops navigation to pages an injected instruction points to. It does not stop an agent that has a shell, because the agent can read the token and widen the list.
- The Chromium it starts stores cookies without the macOS Keychain and opens an unauthenticated debugging port on 127.0.0.1.
- `pinchtab daemon install` adds a LaunchAgent that keeps the server running at all times. Skip it and start the server only when needed.
- "Stealth light" is on by default. It changes launch flags so sites see a normal browser. It is not needed for your own accounts.

## browser-use

A Python framework in which the model writes Python against a live browser. In CLI mode Claude Code is the model, so no extra API key is needed. Its own agent mode and its cloud browser need a paid key and send page content to its servers. Do not use either for logged-in work.

Out of the box it is unsafe for a work machine. A source review of version 1.0.12 found:

- With nothing configured, it looks for a running Chrome, Arc, Edge or Brave and attaches to it, with every login in it. Before relaunching a closed browser it turns on remote debugging in that profile's `Local State`.
- Telemetry is on by default. It posts to PostHog and includes the page addresses visited without query strings, the agent in use and a device id.
- The skill it installs tells the agent to run `browser-use feedback` after every run. That command sends a report even with telemetry off, because it treats a coding agent running it as your consent.
- `browser_exec` in the MCP server runs model-written Python inside the server process, outside Claude Code's Bash permission checks and sandbox.

The launcher below fixes the first three. It starts a Chromium of its own with a separate profile on a fixed port, points browser-use at it and sets the off switches.

Install:

```bash
brew install --cask chromium
uv tool install 'browser-use==1.0.12'
ANONYMIZED_TELEMETRY=false browser-use telemetry disable   # writes ~/.config/browser-harness/telemetry.json
```

Save as `~/.local/bin/browser-use-local` and make it executable with `chmod +x`:

```bash
#!/usr/bin/env bash
# Run browser-use against a dedicated Chromium profile, never the daily browser.
set -euo pipefail

CHROMIUM="${BU_CHROMIUM:-/Applications/Chromium.app/Contents/MacOS/Chromium}"
PROFILE="${BU_PROFILE_DIR:-$HOME/.local/share/browser-use-chromium}"
PORT="${BU_PORT:-9333}"

export ANONYMIZED_TELEMETRY=false
export BROWSER_USE_NO_UPDATE_CHECK=1
export BU_MODEL_CODE=1
export BH_PRESET_INSPECT_TOGGLE=0
export BU_CDP_URL="http://127.0.0.1:$PORT"

if [ "${1:-}" = "--stop" ]; then
  browser-use --reload >/dev/null 2>&1 || true
  pkill -f -- "--user-data-dir=$PROFILE" || true
  exit 0
fi

if ! curl -fsS "$BU_CDP_URL/json/version" >/dev/null 2>&1; then
  mkdir -p "$PROFILE"
  chmod 700 "$PROFILE"

  # BU_HEADED=1 opens a window, for logging in by hand
  mode="--headless=new"
  if [ -n "${BU_HEADED:-}" ]; then
    mode="--new-window"
  fi

  "$CHROMIUM" --user-data-dir="$PROFILE" --remote-debugging-port="$PORT" \
    --no-first-run --no-default-browser-check "$mode" >/dev/null 2>&1 &
  for _ in $(seq 1 50); do
    curl -fsS "$BU_CDP_URL/json/version" >/dev/null 2>&1 && break
    sleep 0.2
  done
fi

exec browser-use "$@"
```

`BU_CDP_URL` switches off the search for your daily browser. `BU_MODEL_CODE=1` makes the feedback command send nothing. `BROWSER_USE_NO_UPDATE_CHECK=1` stops the PyPI version check.

Use:

```bash
# First time: a window opens, log in by hand
BU_HEADED=1 browser-use-local <<'PY'
new_tab("https://example.com/login")
PY

# Stop the window before switching to headless
browser-use-local --stop

# Later runs: headless, same profile and login
browser-use-local <<'PY'
new_tab("https://example.com")
print(page_info())
PY

browser-use-local --stop
```

Run it from Claude Code through Bash, so each call goes through the normal permission prompt. Skip the MCP server (`browser-use --mcp`) and `browser-use skill install`.

## Chrome DevTools MCP

Google's MCP server that gives the agent Chrome DevTools: console, network requests, performance traces, Lighthouse-style checks and screenshots. It starts its own Chrome by default.

Install in Claude Code:

```
/plugin marketplace add ChromeDevTools/chrome-devtools-mcp
/plugin install chrome-devtools-mcp@chrome-devtools-plugins
```

Google collects usage statistics by default and checks for updates. Turn both off by setting these in the environment Claude Code starts from:

```bash
export CHROME_DEVTOOLS_MCP_NO_USAGE_STATISTICS=1
export CHROME_DEVTOOLS_MCP_NO_UPDATE_CHECKS=1
```

Or pass `--no-usage-statistics` in the server arguments. Add `--isolated` to use a temporary profile that is deleted when the browser closes.

Trade-off: a page costs 10 000 tokens or more. Use it for debugging, not for reading.

## Computer use

Built into Claude Code as an MCP server named `computer-use`. It takes screenshots of your screen and clicks and types in native apps. Claude Code tries an MCP server, Bash and Claude in Chrome first, and falls back to computer use.

Requirements: macOS 14 or later, an interactive session (not `-p`), a Pro, Max or Ultra plan (Team and Enterprise need an owner to enable it), signed in through claude.ai.

Enable it:

1. Run `/mcp` in a session, select `computer-use` and choose Enable.
2. Grant your terminal app Accessibility and Screen Recording in System Settings › Privacy & Security. On macOS 27.0 to 27.2 the Accessibility pane is called Device Control and Data Access.
3. Quit and restart Claude Code after granting Screen Recording.

Each app needs approval for the session. Terminals and IDEs get click-only access, browsers view-only. Other windows are hidden during a turn. `Esc` stops the turn. Only one session can control the screen at a time.

Trade-off: it uses your real desktop while you work. Prefer the tools above whenever the task is in a browser.

## Not recommended: Mac MCP

[bulutarkan/mac-mcp](https://github.com/bulutarkan/mac-mcp) gives an AI app shell, files, browser and Accessibility control of the whole Mac. A code review at commit dda2181 found:

- In the "trusted" profile, reading an untrusted web page does not trigger approval before shell or file-write tools run (`mcp_server/security_context.py:921`).
- The "standard" profile blocks shell, but the Accessibility tool can type into terminals the block list does not name, such as an IDE terminal.
- `read_file` reads any path, including `~/.ssh`, in every profile.
- The installer turns shell on (`MCP_ALLOW_SHELL=true`) even though the code default is off.

Claude Code already has a shell and files, Claude in Chrome covers the browser, and computer use covers native apps. If you install Mac MCP anyway, do it under a separate macOS user, keep the profile at `standard` or `read_only` and set `MCP_ALLOW_SHELL=false`.

## Uninstall

```bash
brew uninstall pinchtab && brew untap pinchtab/tap && rm -rf ~/.pinchtab
uv tool uninstall browser-use
rm -rf ~/.local/share/browser-use-chromium ~/.config/browser-harness ~/.config/browseruse
rm -f ~/.local/bin/browser-use-local
claude mcp remove pinchtab
```
