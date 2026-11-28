# kindle-jailbreak

Turning a 2015 Kindle Paperwhite 3 into a customised e-ink device: KOReader as the only UI, a manga setup, and film stills as sleep screens.

> **Tested on:** Kindle Paperwhite 3 (7th gen, 1072 × 1448) @ firmware **5.16.2.1.1** (soft-float), KOReader v2026.07.1 `kindlepw2`, from a Windows 11 PC with Git Bash. Nothing else has been tested, so don't assume it works on other models or firmware.

## What's here

| Part | What it does | Where |
|---|---|---|
| Jailbreak log | Every step as it actually happened (LanguageBreak, hotfix, MRPI, KUAL, OTA block, SSH), with mistakes and lessons | [docs/jailbreak-log.md](docs/jailbreak-log.md) |
| OTA check | KUAL extension that confirms firmware updates are blocked (read-only) | `kindle-root/extensions/otacheck/` |
| Boot into KOReader | Upstart job that starts KOReader at boot, optionally with the stock framework stopped (frees ~100 MB RAM). Has an on/off marker file and a once-per-boot guard, so you can always get back to the stock UI | `kindle-root/etc/upstart/koreader-autostart.conf` |
| Manga | KCC wrapper with presets for this screen (`manga`, `comic`, `webtoon`), split/rotate spreads, push over USB or SSH | `tools/manga.sh` |
| Sleep screens | Prepares film stills for e-ink (exact resolution, 16-level dither, smart crop/fit/pad, captions) and validates them before they reach the device | `slideshow/prepare.py` |
| KOReader plugins | `storagebar`: storage meter in the ZenOS status bar · `pagecounter`: tiny "Ch 12 · 45/312" in the corner, reads chapter numbers from the TOC or ComicInfo.xml · `rakuyomitweaks`: asks before jumping to the previous chapter, Manga tab reopens your last chapter list · `photoframe`: on the charger and idle for 2 min, cycles your stills full-screen (one every 10 min, tap to exit; Tools → Photo frame) | `kindle-root/koreader/plugins/` |
| Menu tidy | Hides unused KOReader menu items through KOReader's own override files (undo = delete them) | `tools/menu-hide.lua` |
| Install helpers | Copy staged LanguageBreak / KOReader to the mounted Kindle and verify | `tools/lb-copy.sh`, `tools/ko-copy.sh` |

Using an AI coding agent? [CLAUDE.md](CLAUDE.md) gives it the device facts, safety rules and tool usage.

## Before you start

- **Read the official [KindleModding](https://kindlemodding.org/) guide for your exact model and firmware.** This repo is a log of one device, not a guide.
- Firmware ≤ 5.16.2.1.1 is soft-float: use `kindlepw2` packages, never `kindlehf`.
- Keep the Kindle in airplane mode until OTA updates are blocked, or an update can undo the jailbreak.
- `koreader-autostart.conf` is the only file here that goes on the Kindle's **root filesystem** (`mntroot rw`). A mistake there can stop the device booting normally. Read the file and the Phase 5b notes in the log before installing it.

## Using the pieces

```bash
# Manga: convert and push to the Kindle's books/ folder (USB if E:\ is mounted, else SSH)
bash tools/manga.sh --preset manga --push "One Piece v01.cbz"

# Sleep screens: prepare, check, push
python -I slideshow/prepare.py media/stills/src --push
python -I slideshow/prepare.py --check media/stills/out

# KOReader plugins: copy kindle-root/koreader/plugins/<name>.koplugin to /mnt/us/koreader/plugins/, restart KOReader
# (or unzip kindle-root-*.zip from the latest release onto the Kindle's USB drive: plugins + OTA check only)

# Hide menu items (runs on the Kindle, KOReader's luajit)
cat tools/menu-hide.lua | ssh kindle-ko 'cd /mnt/us/koreader && ./luajit -'
```

The scripts expect the Kindle at `E:\` (USB) or an SSH alias (`kindle` for USBNetwork, `kindle-ko` for KOReader's SSH plugin on port 2222) in `~/.ssh/config`. Third-party tools go in `vendor/` (gitignored); each script says what it needs.

## Disclaimer

Jailbreaking can void warranties and, if done wrong, soft-brick a device. You do this at your own risk. This repo contains only our own scripts and notes; third-party tools are linked, not redistributed.

## Credits

- [KindleModding](https://kindlemodding.org/) community and wiki
- notmarek: [LanguageBreak](https://github.com/notmarek/LanguageBreak)
- NiLuJe: KUAL Booklet, MRPI, USBNetwork, linkss, FBInk, the hotfix
- [KOReader](https://github.com/koreader/koreader)
- [ZenOS](https://github.com/xZenLabs/zen-os) (KOReader UI), [Rakuyomi](https://github.com/yuuki-kagura/rakuyomi) (yuuki-kagura fork), [Dynamic Panel Zoom](https://github.com/JorgeTheFox/koreader-dynamic-panelzoom)
- [KCC](https://github.com/ciromattia/kcc) (Kindle Comic Converter)
- SuleMareVientu: the KOReader autostart gist our upstart job is based on

## License

MIT, see [LICENSE](LICENSE). Covers this repo's own code and notes only.
