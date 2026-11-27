# Jailbreak log

What actually happened, step by step. This becomes the guide for others.

## Phase 0: Prep
- 2026-11-26: Firmware 5.16.2.1.1 confirmed. No pending update files on the drive.
- 2026-11-26: Model confirmed: Kindle Paperwhite 3 (7th gen).
- 2026-11-26: Downloaded LanguageBreak 1.0.2.1, KOReader kindlepw2 v2026.07.1, PEKI v1.0 into vendor/. MRPI and renameotabin still to fetch.
- 2026-11-26: Fetched MRPI (r19303 = soft-float PW2 toolchain; khf zip only adds a >= 5.16.3 branch) and renameotabin. KOReader hash verified. Details in vendor/SOURCES.md.

## Phase 1: LanguageBreak
- Skipped the factory reset (Resell resets anyway).
- Demo setup ended on "This demonstration device is either missing content..." screen. Secret gesture needed two fingers *together* in the bottom-right corner, then a fast one-finger swipe right→left. Taps in the middle of the screen don't work.
- **Attempt 1 failed:** after the sideload copy I ejected and the cable was **unplugged**. At "press power button" the cable was replugged, but Windows showed `Kindle Internal Storage: No Media` for 60 s, so the second copy never happened. Picking 简体中文 then just finished a normal reset into Chinese OOBE (Wi-Fi scanning, since the reset turns airplane mode off → "Set up later"). Proof the exploit didn't run: no `LanguageBreakRan` / `languagebreak_log` on the drive (jb creates both and switches the locale back to en-US).
- Fix from LanguageBreak issues #43 and #31: after the sideload copy, **eject but keep the cable plugged in**. Start the copy script before confirming Resell so it catches the drive the moment it reappears.
- **Attempt 2 failed:** after the sideload copy I ejected with the cable **left in**. The script polled from before Resell to after the power prompt and the storage never came back ("No Media"). Ended in Chinese OOBE again.
- Attempt 3 plan (issue #31, PW3 success on the 7th try): eject + **unplug** before Resell, plug back in **immediately after tapping the Resell confirmation**, not when the power prompt appears.
- **Attempt 3 failed**, and found a likely culprit in our own copy script: it treated the Kindle as mounted only once `E:\documents\` existed. Right after Resell the volume is freshly wiped, so `documents/` doesn't exist yet (the Kindle recreates it at boot). The drive may well have been mounted and empty during attempts 1–3 while the script kept waiting. Every "No Media" check was made after the window had passed, so it doesn't rule this out. Fixed: the script now waits only for the drive root to be listable.
- **Attempt 4 failed** with the fixed script (unplug before Resell, replug right at confirm). The script polled the whole time and the storage never came back ("No Media" through the prompt and the gray screen). So on this unit, a replugged cable gets no storage after Resell. Not yet tested with the fixed script: cable left in, eject only (the approach in issues #43 and #59).
- **Attempt 5 failed** (cable left in, eject only, fixed script). Same result: the storage never came back between the Resell confirmation and the gray screen. Afterwards the PC didn't see a USB device at all. Every cable arrangement (replug at prompt, replug at confirm, never unplugged) has now failed on this unit.
- Next: reinstall stock 5.16.2.1.1 (`vendor/fw/update_kindle_all_new_paperwhite_5.16.2.1.1.bin`, from Amazon's S3, 270,243,071 bytes, `SP01` header, sha256 `e72dc88d…d869`), then retry. That's the LanguageBreak README troubleshooting step, also suggested in issue #59.
- Reinstalled stock 5.16.2.1.1 via 所有设置 → ⋮ → 更新您的 Kindle (offline, airplane mode on). It installed fine. Afterwards `system/version.txt` = `Kindle 5.16.2.1.1 (409747 002)`, the `.bin` had been removed, and there were no other update files.
- **Attempt 6** (fresh firmware, README method: unplug after Sideload, plug in at the prompt): **the post-Resell copy landed for the first time** (14:41:56, 4 s after the Kindle recreated `.demo/`). It still failed: the menus stayed Chinese, there was no log, and the Kindle came back in demo mode. On the drive afterwards, only `.demo/boot.flag` from our copy was left. `jb`, `patchedUks.sqsh`, `DONT_CHECK_BATTERY` and the dictionaries trigger were deleted. `documents/` itself dates from the first reset, so the reset deletes files rather than reformatting. Pressing Resell again without `DONT_CHECK_BATTERY` gave "出厂模式错误" (battery too high for shipping mode, issue #30).
- Possible cause: I had told the user to *press* power 1–2 s (from an issue comment). The README says "**Hold** the power button as instructed on screen", and the on-screen instruction was in Chinese.
- In demo mode, storage is only shared after `;uzb`. That explains the "No Media" after attempt 6. Re-copied the payload via `;uzb` for attempt 7, which starts from the existing demo mode.
- Attempt 7: after copying the payload via `;uzb` (not via 导入内容/Sideload), Resell still gave the battery error (出厂模式错误), even though `DONT_CHECK_BATTERY` was on the drive. So the file seems to be picked up only via the Sideload flow or after a restart (issue #30: "Solved it by restarting the kindle"). Next: do 导入内容 properly before Resell.
- Battery error persisted even after a proper 导入内容 copy and a restart, but only in the demo mode the device fell into via the leftover `.demo/boot.flag`. Got out with the guide's "Resetting whilst in Demo Mode": `;uzb`, delete `.demo/boot.flag`, create an empty `DO_FACTORY_RESTORE`, reboot. Picked 简体中文 (no jailbreak, storage fully wiped this time), then switched the UI to English in Settings. Attempt 8 is a clean run from normal mode.
- **Attempt 8 SUCCEEDED.** Clean run from normal mode with English UI: `;enter_demo` → Restart → standard demo → gesture → `;demo` → Sideload (copy 16:05:48) → Done → **unplug** → started `WAIT=900 bash tools/lb-copy.sh --eject` → Resell Device → Yes/Resell → plugged in at the press-power prompt → copy landed 16:06:47 → **held** power → 简体中文. The screen showed the full LanguageBreak log ending in "Added developer key :)", "Enabled developer flag", "Enabled mntus exec flag", "Finished installing jailbreak".
- What made the difference: (1) start from a clean normal-mode reset, not from a leftover demo state; (2) the README cable method (unplug after Sideload, replug at the prompt); (3) the fixed copy script (don't wait for `documents/`); (4) **holding** power rather than a short press.
- After the jailbreak, the demo app crashed with "Collecting Debug Info" (core dump of KPPMainAppV2) → CLOSE. Harmless, as in issue #48. Redid demo registration with fake values, then `;uzb`.
- Hotfix #1 (`Update_hotfix_languagebreak-en-US.bin`, via `;dsts` → ⋮ → Update Your Kindle) installed. It left the Kindle in **managed mode** (Airplane Mode / Bluetooth "feature locked"). Fix for an unregistered device: `;demo` → right-most button / Yes → reboot into normal English mode. Then `;log` showed text, but **`mkk/` was missing** (and `.demo/boot.flag` was still there), so I copied the hotfix again for a second install (issue #48).
- The core-dump log tarball `all_logs_as_of_*.tar.gz` appeared on the drive root. It may contain device identifiers, so never commit it.
- Hotfix #2 installed. Now `mkk/` (bridge.sh, developer.keystore, updater_keys.sqsh…), `libkh/` and `rp/` are present, `.demo/` is gone, the `.bin` was consumed, and there are no stray update files. `;log` works. **Phase 1 complete (2026-11-27).**

### Phase 1 lessons for the guide
- PW3 @ 5.16.2.1.1 took 8 attempts. What finally worked: a clean normal-mode start, English UI, the README cable method, a copy script that starts **before** Resell and accepts an empty drive, and **holding** power at the prompt.
- Don't let the Kindle boot into demo mode from a leftover `.demo/boot.flag`. In that state Resell ignores `DONT_CHECK_BATTERY`. Escape with `DO_FACTORY_RESTORE`.
- Expect "Collecting Debug Info", then managed mode, then a missing `mkk`. The fixes, in order: CLOSE; `;demo` → right-most button; install the hotfix again.

## Phase 2: MRPI, KUAL, OTA block
- Pre-check: no `*.bin` / `*.partial` on `E:\`.
- Copied (verified with `diff -r` / `cmp`): `extensions/MRInstaller/` from `kual-mrinstaller-1.7.N-r19303.zip`, empty `mrpackages/`, `KUAL.sh` + `KUAL.jar` (PEKI) into `documents/`, and `extensions/renameotabin/` (staged only, not run yet). `rename.sh` = `mntroot rw` → mv `/usr/bin/otaupd`, `otav3` to `.bck` → `mntroot ro` → reboot.
- `;log mrpi` works (cube icon, then back to the library; nothing to install). But PEKI's `KUAL.sh` never showed in Library → Downloaded, not even after a restart. PEKI targets "Universal Hotfix 2.3.7 MAX"; LanguageBreak's hotfix doesn't make `.sh` scriptlets visible on 5.16.2.
- Fix: downloaded NiLuJe's KUAL 2.7.37 and put `Update_KUALBooklet_v2.7.37_install.bin` in `mrpackages/` for MRPI. Deleted the crash-log tarball (user OK).
- KUAL booklet installed via `;log mrpi`: a "KUAL" item now shows in Library → Downloaded.
- KUAL v2.7.37 opens (detected as PW3). Menu: KUAL, Helper (MRPI), Rename OTA binaries, Quit. Step 1 done.
- KUAL → Rename OTA binaries → Rename ran (user OK given after the mntroot rw risk was explained). The Kindle rebooted, airplane mode is still on, KUAL still opens. Wrote a read-only check extension `kindle-root/extensions/otacheck/` (lists `/usr/bin/ota*`, writes `/mnt/us/ota-check.txt`) to verify before Wi-Fi.
- **Verified OTA disabled (2026-11-27):** the otacheck output showed only `/usr/bin/otaupd.bck` and `/usr/bin/otav3.bck`, with `RESULT: OTA DISABLED`. Firmware is still 5.16.2.1.1. Wi-Fi is now allowed.

### Phase 2 lessons for the guide
- On 5.16.2 + LanguageBreak's hotfix, PEKI's `KUAL.sh` scriptlet doesn't show in the library. Use NiLuJe's `Update_KUALBooklet_v*_install.bin` via MRPI (`mrpackages/` + `;log mrpi`).
- You can't see `/usr/bin` over USB, so verify the OTA rename with a tiny read-only KUAL extension that writes `ls -l /usr/bin/ota*` to `/mnt/us`.
- Downloaded USBNetwork 0.22.N (K5/PW3) and put `Update_usbnet_0.22.N_install_pw2_and_up.bin` in `mrpackages/`. Plan: SSH over Wi-Fi with `USE_WIFI="true"` and key auth (`usbnet/etc/authorized_keys`), because root is locked over Wi-Fi.
- `;log mrpi` installed USBNetwork. `usbnet/usbnetwork_install.log` ends in `Done!`. The main UI crashed about 11 s before the install ran (MRPI stopping the UI) and left a `KPPMainAppV2_*crash*` report in `documents/`, which I moved to `backups/crash/` (gitignored). Note: the install log contains the serial number, so never copy it into the repo.
- Wi-Fi on (user), airplane mode off. No `update.bin.tmp.partial` or `*.bin` appeared afterwards. The USBNetwork KUAL menu is present.
- SSH setup: new PC key `~/.ssh/kindle_ed25519` (no passphrase); its `.pub` → `usbnet/etc/authorized_keys`. In `usbnet/etc/config`: `USE_WIFI="true"`, `USE_WIFI_SSHD_ONLY="true"` (SSH over Wi-Fi only, USB stays mass storage). Note: the installed dropbear host keys are the ones shipped in the public tarball, so regenerate them on the device after the first login.
- KUAL → USBNetwork → Toggle started dropbear (Wi-Fi SSHD-only mode). `ssh root@<kindle-ip>` with the key works (`uid=0`). Got the IP from `;711` → "4- Interface".
- Replaced the shipped (public) dropbear host keys: moved them to `usbnet/etc/shipped_keys/`, generated new ed25519, ecdsa-256 and rsa-3072 keys with `dropbearmulti dropbearkey`, restarted `/usr/bin/dropbear -P /mnt/us/usbnet/run/sshd.pid -K 15`, and pinned the new ed25519 key in the PC's `known_hosts` after checking its fingerprint. Added PC alias `ssh kindle` in `~/.ssh/config` (not in the repo, holds the IP).
- **Phase 2 complete (2026-11-27).** Not done yet: SSH isn't started at boot (KUAL → USBNetwork → Enable SSH at boot, if wanted); the DHCP IP may change (consider a router reservation).
- Lesson: USBNetwork's install log and `;711` show the serial and MAC. Keep them out of the repo and screenshots.

## Phase 3: KOReader
- Re-checked the hash of `koreader-kindlepw2-v2026.07.1.zip` (soft-float, matches `vendor/SOURCES.md`) and pre-extracted it to `vendor/stage/koreader/`.
- New script `tools/ko-copy.sh [--eject]` waits for E:, refuses to run if there's an unexpected `*.bin` on root, merges `koreader/` + `extensions/koreader/` (leaves the other extensions alone), diff-verifies, then ejects. About 85 MB, roughly a minute over USB. Copied and verified, and the first eject worked.
- KUAL → KOReader → Start KOReader opened KOReader's file browser at `/mnt/us` on the first try. **Phase 3 done (2026-11-27).**

### Phase 3 lessons for the guide
- On FW 5.16.2.x (soft-float) use the `kindlepw2` build. Copy over USB, launch from KUAL; nothing to install through MRPI.

## Phase 4: Manga
- E: wasn't mounted (USB charge-only), so everything went over SSH. No stray `*.bin` on root.
- KCC 13.0.4 CLI downloaded to `vendor/kcc/`, hash verified against the GitHub asset digest. It has a `KPW34` profile (1072×1448).
- New `tools/manga.sh`: presets `manga` (default, `-m`), `comic`, `webtoon`; base flags `-p KPW34 -f CBZ -u -c 2`; `--spreads split|rotate|both`; `--push` copies to `documents/manga/` via E: or, if E: isn't mounted, via `scp` with a size check. Output goes to `media/manga/out/` (gitignored).
- Smoke test on a synthetic 4-page folder with a double spread: 5 pages, all 1072×1448 grayscale; the spread split right half first (correct RTL). About 20 s. Pushed over SSH.
- Dynamic Panel Zoom 1.7.0 copied to `/mnt/us/koreader/plugins/dynamic_panelzoom.koplugin/`.
- Rakuyomi v1.43.9 (`kindlea9` build from the maintained yuuki-kagura fork) copied over SSH to `/mnt/us/koreader/plugins/rakuyomi.koplugin/` (~42 MB, 65 s). All 127 files' md5 match. A default `settings.json` gets created on first start in `koreader/rakuyomi/`. Not launched yet.
- Lesson: when comparing `md5sum` lists between Git Bash and BusyBox, strip the ` *` binary marker and sort with `LC_ALL=C`. The two use different sort orders.
- Rakuyomi works: opened from KOReader's 🔍 menu (not File search), default `settings.json` created, user added the Weeb Central source. **Phase 4 done (2026-11-27)** per the user.

## Phase 5: Film-still sleep screens (route B, linkss)
- No ads: unregistered since the LanguageBreak reset, no `/var/local/adunits`. The user keeps it unregistered, so route B (linkss) is safe. The user wants one still per sleep (cycle mode), not a timed slideshow.
- Read linkss 0.25.N `install.sh` first: one root-fs write (`/etc/upstart/linkss.conf`). The user approved it (rule 3).
- `scp` the `pw2_and_up` install bin to `mrpackages/` (hash checked), then the user ran `;log mrpi` from the stock search bar. It installed on 5.16.2.1.1 with no firmware check; the sleep screen showed linkss's "successfully installed" image. Verified over SSH: upstart job present, the bind mount over `/usr/share/blanket/screensaver` active, MRPI removed the bin, no crash report.
- linkss renames pool files to `bg_ss##.png` itself.
- New `slideshow/prepare.py`: fit/crop/rotate → grayscale → autocontrast → Floyd-Steinberg to 16 grays → 8-bit L PNG without ICC. `--check DIR` validates; `--push` replaces `linkss/screensavers/` over SSH. Captions come from `Title (Year) - Director.ext` names or `captions.csv`.
- First push (3 user stills) → linkss accepted them (renamed `bg_ss00..02`, nothing discarded), but sleep showed **stock** images. Cause: I restarted the framework over SSH while the Kindle was **plugged into the PC by USB**, which the linkss README warns breaks screensavers until a clean reboot. Fix: unplug → Settings → Restart. Then the stills cycled correctly. **Stills work (2026-11-27).**
- Lessons: (1) the SSH PATH is `/usr/bin:/bin`. Upstart's `stop`/`start` live in `/sbin`, so call `PATH=/usr/sbin:/sbin:$PATH ./bin/linkss.sh framework_restart`, otherwise it fails silently. (2) `framework_restart` hangs in `splash_init` while powerd is in "Screen Saver"; `lipc-set-prop com.lab126.powerd wakeUp 1` unsticks it. (3) `lipc-set-prop [-i] com.lab126.powerd powerButton 1` did NOT put the device to sleep (USB plugged). (4) A remote restart can leave the splash on screen; the UI is fine underneath. (5) After new stills, have the user restart unplugged, not over SSH while on USB.
- `prepare.py` fix: crop mode kept a source JPEG's ICC profile (`--check` caught it). It now converts through ImageCms to sRGB and clears `info`. New default `--mode auto` (portrait→crop, landscape→fit).

## Phase 5b: Boot into KOReader (no framework)
- The user wants KOReader as the only UI. Added `kindle-root/etc/upstart/koreader-autostart.conf` (based on SuleMareVientu's gist, tested on PW3 5.16.2.1.1): `start on framework_ready and started lab126_gui and started kppmainapp`, waits for `appmgrd appStarted`, then `exec koreader.sh --kual [--framework_stop]`.
  - Kill switch on userstore: needs `/mnt/us/ENABLE_KOREADER_AUTOSTART`. `/mnt/us/KOREADER_AUTOSTART_NOFRAMEWORK` adds `--framework_stop`.
  - **Once-per-boot guard** `/tmp/koreader-autostart.done` (`/tmp` → `/var/tmp`, tmpfs). Without it, exiting KOReader in no-framework mode restarts the framework, which re-fires the start events and relaunches KOReader, so you could never leave. The gist's env-var guard doesn't work (resets every run).
- User approved the root-fs write (rule 3). Installed via `mntroot rw` → `cp` → `chmod 644` → `mntroot ro`. md5 verified, `initctl list` shows `koreader-autostart stop/waiting`, `/dev/root` back to ro. Uninstall: `mntroot rw; rm /etc/upstart/koreader-autostart.conf; mntroot ro`.
- Lesson: in Git Bash, `grep -c $'\r'` counts *lines* (it reported 41 on a pure-LF file). Count CRs with Python (`open(p,'rb').read().count(b'\r')`).
- KOReader sleep screen now uses the same stills: `screensaver_type=random_image`, `screensaver_dir=/mnt/us/linkss/screensavers`, `screensaver_cycle_images_alphabetically=true`, `screensaver_show_message=false`. KOReader's SSH plugin: `SSH_autostart=true`, `SSH_key_only_auth=true`, port 2222, `koreader/settings/SSH/authorized_keys` = our key. PC alias `ssh kindle-ko`. Settings edited with KOReader closed, then validated with `./luajit -e 'dofile(...)'`. Backups: device `settings.reader.lua.before-autostart`, PC `backups/koreader/`.
- 5 user stills pushed (dune, eternal-sunshine, fight-club, interstellar, spidey).
- **Reboot test (unplugged) passed:** log `koreader-autostart:start:: starting KOReader (no framework)` ~45 s after boot. Guard file created, no `cvm` (framework stopped), ~200 MB RAM free + 170 MB cache. KOReader's dropbear started on 2222 by itself; `ssh kindle-ko` works with key auth. Host key accepted TOFU (ED25519).
- Stills tweak: crop mode cut ~8% of the width on 0.80-aspect posters (Eternal Sunshine, Fight Club, Interstellar), clipping edge lettering. New `--max-crop PCT` / per-image `media/stills/src/crop.csv` ("filename,0"): trim at most PCT, pad the rest with the edge's median tone. The padding goes to the plainer edge (stddev rule), so Fight Club's padding sits on its white top, invisibly. `--push --host kindle-ko` (default) works in no-framework mode.
- Wi-Fi drops while the Kindle sleeps, so SSH is only reachable while it's awake.

## Customisation: ZenOS + our KOReader plugins
- ZenOS v4.3.2 (`koreader/plugins/zenos.koplugin`) is the home UI. Home dir `/mnt/base-us/books`. The navbar Manga tab opens Rakuyomi. Finished books are marked automatically (`end_document_auto_mark`, already on). ZenOS can show them as a navbar tab: ZenOS → Interface → Navbar → Tabs → Add → Tab → Finished (Reading works the same way). The status lists only scan the home dir, so Rakuyomi chapters (in `koreader/rakuyomi/downloads/`) don't show up there.
- Our plugins (`kindle-root/koreader/plugins/`):
  - `storagebar`: a ZenOS status-bar item ("Storage ██░░ 9% · 2.7G free", from `df -k /mnt/us`, 60 s cache).
  - `pagecounter`: a corner "Ch N · p/total" label, drawn as a ReaderView view module (no extra refresh). The chapter comes from the TOC, or else from ComicInfo.xml.
  - `rakuyomitweaks`:
    - Asks before jumping to the previous chapter. An RTL backward swipe on page 1 had silently opened "Prologue 16", which is the previous chapter in WeebCentral's order.
    - The Manga tab reopens the last chapter list.
    - Shows a "Library · N free" title.
  - `photoframe` (2026-11-28): on the charger and idle for 2 min, cycles `/mnt/us/linkss/screensavers` full-screen (10 min per picture, full refresh, shuffled). Tap, power or unplug exits. Keeps the Kindle awake like KOReader's KeepAlive plugin (`PluginShare.pause_auto_suspend` + `lipc-set-prop com.lab126.powerd preventScreenSaver 1`) and resets both on exit. Plugging in while the Kindle is asleep doesn't wake it. Manual and auto start confirmed on the device; picture changes not yet watched.
    - `tools/menu-hide.lua`'s override files replace the Tools list, so new plugins show up as "NEW: …" orphans. `photoframe` was added to the `tools` list in both `*_menu_order.lua` files.
    - Under ZenOS the KOReader menu looks different: Tools is the advanced-settings tab, and ZenOS's app launcher lists plugins too.
- A Books/Manga folder auto-sorter was tried and dropped: it skipped folders and .zip files, and ZenOS's own library works better. `storagebar` reverted the layout once.
- Lessons:
  - Plugins initialise before FileManager's `file_chooser` exists. Detect the file manager with `ui.document == nil`.
  - `settings.reader.lua` is rewritten on exit, so edit it only with KOReader closed. `settings/gestures.lua` is rewritten only when gestures change in the menu, so it's safe to edit live.
  - The Rakuyomi DB uses STRICT tables, which the Kindle's sqlite3 can't open. Copy it to the PC.
- Gesture: reader `hold_bottom_right_corner` → night mode. A long-press, so it doesn't steal page turns.
- Books over Wi-Fi: WinSCP (SFTP, port 2222, key converted to `.ppk`) → `/mnt/us/books/`. USB mass storage doesn't work while KOReader runs in no-framework mode.
- Menus: `tools/menu-hide.lua` writes KOReader's user override files `settings/{filemanager,reader}_menu_order.lua`, which KOReader never rewrites. It hides cloud storage, Wallabag, the news downloader, Calibre, QR clipboard and developer options. The hidden ids go under `KOMenu:disabled`; just removing them would re-attach them via `sorting_hint`. Undo: delete the two files.
