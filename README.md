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
| `autogreet.rb` | Greets people who join the channels you choose. |
| `autoreplace.rb` | Rewrites what you type before it is sent: typo fixes, `:shrug:` and friends. |
| `ctcp_extras.rb` | Answers FINGER, USERINFO, SOURCE and UPTIME, and logs who asked. |
| `highlights.rb` | Collects every mention of you, and private messages, in a "highlights" buffer, optionally also in a log file. |
| `ignore_bots.rb` | Hides messages from a list of bot nicks, optionally into a "bots" buffer. |
| `nowplaying.rb` | `/np` announces the playing track (playerctl), and `${script:np}` shows it in the status bar. |
| `slap.rb` | `/slap <nick>` and a "Fun" right-click menu for nicks. |
| `url_titles.rb` | Prints the title of links posted in channels, fetched in the background with curl. |

The scripting API (`Zchat.register`, hooks, settings, menus) is described
in zchat's README, under "Scripting with Ruby".

## License

GPL-2.0-or-later, like zchat.
