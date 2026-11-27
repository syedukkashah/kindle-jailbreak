# CLAUDE.md

Guide for an AI coding agent helping someone use this repo on **their own** Kindle. Read README.md for what each part does.

## First, establish the device
Ask before doing anything Kindle-related, don't guess:
- **Model and firmware** (Settings → Device info, or `system/version.txt` on the USB drive).
- **Float ABI:** firmware ≤ 5.16.2.1.1 is **soft-float** → `kindlepw2` packages; 5.16.3+ is hard-float → `kindlehf`. Mixing them breaks things.
- **Jailbroken yet? OTA blocked yet?** Which of the pieces below do they want?
- This repo was only tested on a **Kindle Paperwhite 3 (7th gen, 1072 × 1448) @ 5.16.2.1.1**. On anything else, say so and check the [KindleModding](https://kindlemodding.org/) guide for that model first. Screen-size-specific values: `tools/manga.sh` (KCC profile `KPW34`), `slideshow/prepare.py` (resolution).

## Hard rules
1. **Root filesystem:** never run `mntroot rw` or write outside `/mnt/us` unless the user explicitly asks after you've explained the risk (a broken file there can stop the Kindle booting normally). The only root-fs file in this repo is `kindle-root/etc/upstart/koreader-autostart.conf`. Back up anything you replace, verify with md5, and put it back to `mntroot ro`.
2. **Airplane mode stays on** until OTA updates are blocked (renameotabin; verify with `kindle-root/extensions/otacheck`). An update can undo the jailbreak.
3. Before each step on the device, check the Kindle's root (`/mnt/us`) for unexpected `*.bin` or `update.bin.tmp.partial` files: that's a downloaded update. Stop and tell the user.
4. **Never commit personal data:** serial numbers, MAC/IP addresses, Wi-Fi credentials, tokens/API keys, `~/.ssh/config`, or user media (stills, manga, books). Logs like `usbnet/usbnetwork_install.log` and `KPPMainApp*crash*` reports contain the serial and MAC. `vendor/`, `backups/`, `media/` are gitignored; keep it that way.
5. Third-party tools are downloaded into `vendor/`, never committed. Use official release pages and verify hashes when the project publishes them.
6. Don't restart the Kindle framework remotely while it's plugged into USB: it breaks the sleep-screen hack until a reboot.

## Getting at the device
- **USB:** the Kindle's `/mnt/us` mounts as a drive. Scripts default to `E:\` (`/e` in Git Bash); override with `KINDLE_ROOT=/f` etc. Eject before unplugging.
- **SSH:** scripts use aliases from the user's `~/.ssh/config`: `kindle` (USBNetwork's sshd) or `kindle-ko` (KOReader's SSH plugin, port 2222). Override with `KINDLE_SSH=`. Key auth only; keep IPs out of the repo.
- The Kindle drops Wi-Fi while asleep: SSH only works while it's awake. Wait with a retry loop rather than failing.
- The shell is **BusyBox**: no `grep --include`, limited `find`/`sed`. KOReader's SSH session lacks `/sbin` in `PATH` (prefix `PATH=/usr/sbin:/sbin:$PATH` for `mntroot`, `start`, `stop`).
- When KOReader runs with the framework stopped, USB mass storage doesn't work: transfer over SFTP (KOReader ships `sftp-server`).

## KOReader specifics
- Install a plugin: copy `kindle-root/koreader/plugins/<name>.koplugin/` to `/mnt/us/koreader/plugins/`, restart KOReader.
- `koreader/settings.reader.lua` is rewritten when KOReader exits: edit it **only with KOReader closed**, back it up first, then validate with `cd /mnt/us/koreader && ./luajit -e 'dofile("settings.reader.lua")'`.
- `koreader/settings/gestures.lua` is rewritten only when gestures change in the menu, so it can be edited while KOReader runs (restart afterwards).
- `koreader/settings/{filemanager,reader}_menu_order.lua` are user overrides KOReader never rewrites (`tools/menu-hide.lua` writes them; delete to undo).
- Plugins initialise before the file manager's `file_chooser` exists; detect the file manager with `ui.document == nil`.
- Logs: `/mnt/us/koreader/crash.log`.

## Tools
- `bash tools/manga.sh [--preset manga|comic|webtoon] [--spreads split|rotate|both] [--push] INPUT...`: needs the KCC CLI in `vendor/kcc/` or `KCC=`.
- `python -I slideshow/prepare.py SRC [--mode auto|fit|crop|rotate] [--push]`, and `--check DIR` before anything goes on the device (one bad PNG stops the stock sleep screens until a reboot).
- `bash tools/lb-copy.sh` / `bash tools/ko-copy.sh [--eject]`: copy staged LanguageBreak / KOReader from `vendor/stage/` to the mounted Kindle and verify.
- `cat tools/menu-hide.lua | ssh kindle-ko 'cd /mnt/us/koreader && ./luajit - [ids...]'`.
- `docs/jailbreak-log.md` records what happened on the tested device, including failures. Check it when a step misbehaves.

## Working style
- Explain what a device step does before running it, and let the user do physical steps (cable, buttons, reboots).
- Prefer reversible changes: back up device files to `backups/` before overwriting them.
- Shell scripts that run on the Kindle must stay LF and POSIX `sh` (BusyBox ash). Lint: `shellcheck`, `ruff`.
