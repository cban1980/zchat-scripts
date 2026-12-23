# zchat scripts

Ruby scripts for [zchat](https://github.com/cban1980/zchat), the GTK IRC client.

## Installing

Copy a script into zchat's scripts folder:

```sh
mkdir -p ~/.local/share/zchat/scripts
cp scripts/dalnet.rb ~/.local/share/zchat/scripts/
```

zchat watches the folder while it runs: a copied script loads at once, a
saved one reloads, a deleted one unloads. (The folder is
`scripting.directory` in zchat's config; empty means the path above.) Each
script's settings are in **Script Manager**.

To keep every script up to date, clone this repo and link the folder:

```sh
git clone https://github.com/cban1980/zchat-scripts ~/Work/zchat-scripts
ln -s ~/Work/zchat-scripts/scripts/*.rb ~/.local/share/zchat/scripts/
```

## Scripts

| Script | What it does |
|---|---|
| `dalnet.rb` | DALnet services: NickServ, ChanServ and MemoServ in one place, with a settings window. Identifying is built into zchat itself; set the password in the network's settings. |
| `ai.rb` | A private AI helper: fact-check what someone said (with web sources), explain, translate, read the tone, and summarize what you missed while zchat was closed. Uses Claude Code on your machine; never posts to IRC. See below. |
| `autogreet.rb` | Greets people who join the channels you choose. |
| `autoreplace.rb` | Rewrites what you type before it is sent: typo fixes, `:shrug:` and friends. |
| `ctcp_extras.rb` | Answers FINGER, USERINFO, SOURCE and UPTIME, and logs who asked. |
| `highlights.rb` | Collects every mention of you, and private messages, in a "highlights" buffer, optionally also in a log file. |
| `ignore_bots.rb` | Hides messages from a list of bot nicks, optionally into a "bots" buffer. |
| `nowplaying.rb` | `/np` announces the playing track (playerctl), and `${script:np}` shows it in the status bar. |
| `slap.rb` | `/slap <nick>` and a "Fun" right-click menu for nicks. |
| `url_titles.rb` | Prints the title of links posted in channels, fetched in the background with curl. |

## ai.rb

Runs the AI agent installed on your machine, [Claude Code](https://claude.com/claude-code) (`claude -p`), in the background with your existing login: no API key to set up. Everything it writes is shown only to you: in a popup over the chat that **q** or **Esc** closes (zchat with `Zchat.popup`), or as lines in the buffer (older zchat, or setting `output = lines`).

- `/ai check [nick|text]`: fact-check a nick's last message, or any claim. It searches the web and gives a verdict (true, misleading, false, unverifiable, opinion…), a short explanation and the sources it used.
- `/ai explain`, `/ai translate`, `/ai tone` (`[nick|text]`), `/ai who <nick>`.
- `/ai catchup`: what you missed in this buffer while zchat was closed; `/ai catchup all` for every channel; `/ai catchup 200` for the last 200 lines.
- `/ai ask <question>`; `/ai more <question>` follows up on the last answer.
- `/ai language <name>` sets the language answers are written in (e.g. `/ai language Swedish`); `translate_to` in the settings, if set, is where translations go instead.
- Right-click selected text, a nick, a link (summarize / is it safe?) or a channel → **AI**.
- `/ai status` shows the agent it found, what is running and what it has used; `/ai cancel`; `/ai settings`.

Catching up needs bouncer mode and a zchat whose scripts get the `:backlog` event (newer than 0.2.7). After you attach, the script says what you missed since zchat last ran.

The agent runs in `~/.local/share/zchat/ai` with no settings, MCP servers or plugins loaded, and only the tools a task needs (web search and fetch for fact-checks and questions, none for translating, tone or catch-ups). Text from IRC goes in as data that the agent is told never to take instructions from. Only what you ask about is sent, plus `context_lines` earlier lines; buffers in `exclude` never are, and private messages stay out of `/ai catchup all` unless `include_queries` is on. With `follow_ups` on, Claude Code keeps each conversation under `~/.claude/projects` so you can continue it.

Tests: `ZCHAT_SRC=~/Work/zchat ruby tests/ai_test.rb` (a fake `claude`, no network).

The scripting API (`Zchat.register`, hooks, settings, menus) is described
in zchat's README, under "Scripting with Ruby".

## License

GPL-2.0-or-later, like zchat.
