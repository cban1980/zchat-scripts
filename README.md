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
| `share.rb` | Screenshots and files to your own web server: `/shot` and `/share` give you a link to post. See below. |
| `previews.rb` | Link previews for about 50 more sites: X, Instagram, TikTok, Vimeo, Twitch, Imgur, SoundCloud, Steam… See below. |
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

## previews.rb

zchat previews pictures, YouTube and Spotify by itself. This script tells it about more sites; it needs a zchat newer than 0.2.18, with **Preferences → Behavior → Link Previews** on.

- `/previews` lists the sites, `/previews off <site>` and `/previews on <site>` choose.
- Nothing is fetched by the script. zchat asks each site directly, without logging in, so a private post shows nothing. The site sees your IP address, or your network's proxy.
- X gives only the text of a post, Facebook and Loom often too. Imgur albums don't work. Reddit, Dribbble, ArtStation, Behance, Unsplash and a few more turn such requests away, so they aren't in the list.

To add a site, see "Link previews" in zchat's [scripting guide](https://github.com/cban1980/zchat/blob/main/docs/scripting.md). Test: `ruby tests/previews_test.rb`.

## share.rb

For a web server whose files you can reach as a folder: a network disk opened in Files, an sshfs or NFS mount, or a local folder. The first `/share` or `/shot` asks for two things, and checks them; `/share setup` asks again:

- `folder`: where the files go, chosen in a file window. In `/share settings` it can also be typed, as a path or `smb://host/share/folder`. The last folder is created if needed; an `smb://` disk is connected when it isn't.
- `url`: the web address of that folder.

Then:

- `/share area` (or just `/shot`) opens [Flameshot](https://flameshot.org): mark an area, draw on it or blur something, press Enter (Esc cancels). `/share screen` takes the whole monitor, `/share area 5` waits five seconds first.
- `/share <path>`, `/share` (choose a file), `/share clip` (the picture or file you copied), `/share last` (newest screenshot or recording).
- Drop files on the chat to share them, or paste a copied picture with Ctrl+V (zchat after 0.2.17; up to 10 files at once).
- The link is copied and shown only to you. `/share send [text]` posts it in the buffer you are in; `/share area send` posts a new screenshot at once.
- `/share list`, `/share delete <number>`, `/share undo`.
- Right-click a channel or query → **Share**.

Links are long and random, and an empty `index.html` keeps visitors from listing the folder. Anyone who has a link can open it. Pictures and videos are copied without location, camera and other metadata, and aren't shared if that fails; other files, such as PDFs, are shared as they are. Hidden files and keys are refused, and web pages and SVGs are shared as text. After a delete, a cache in front of the server (Cloudflare keeps pictures for about four hours) can still have a copy; the script tells you if so.

When your server can't be reached (the disk is away, or the web address doesn't show the file), the script says so. With `fallback` on in `/share settings`, the file goes to a public site instead. Pictures: [BasePic](https://basepic.com), [PixelVault](https://pixelvault.dev), then [envs.sh](https://envs.sh); these links show the picture itself, last 30 days, and `/share undo` deletes them. Other and bigger files: envs.sh (up to 2 MB), [tmpfiles.org](https://tmpfiles.org) (2 days) or [temp.sh](https://temp.sh) (3 days); the last two can't delete early. `fallback` is off by default, because those files leave your own server. The message always says where a file went.

It also works without zchat, for a hotkey: `ruby share.rb shot` copies the link and shows a notification. It uses the same settings.

Needs `flameshot` (or, on Wayland, `grim` and `slurp`: no drawing), `wl-clipboard` (`xclip` on X11), ImageMagick, `ffmpeg` for videos, `zenity` to choose files, and a `ruby` command.

Tests: `ruby tests/share_test.rb` (a local web server, no real screen or clipboard).

The scripting API (`Zchat.register`, hooks, settings, menus) is described
in zchat's README, under "Scripting with Ruby".

## License

GPL-2.0-or-later, like zchat.
