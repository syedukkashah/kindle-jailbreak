#!/bin/sh
# Read-only: reports whether the OTA updaters are renamed. Writes /mnt/us/ota-check.txt.
OUT=/mnt/us/ota-check.txt
{
	echo "date: $(date)"
	echo "firmware: $(cat /etc/prettyversion.txt 2>/dev/null | head -n 1)"
	ls -l /usr/bin/otaupd* /usr/bin/otav3* 2>&1
	if [ ! -e /usr/bin/otaupd ] && [ ! -e /usr/bin/otav3 ] && [ -e /usr/bin/otaupd.bck ] && [ -e /usr/bin/otav3.bck ]; then
		echo "RESULT: OTA DISABLED"
	else
		echo "RESULT: OTA NOT DISABLED"
	fi
} > "$OUT" 2>&1
sync
