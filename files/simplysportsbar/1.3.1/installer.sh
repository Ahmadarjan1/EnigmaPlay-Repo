#!/bin/sh
# SimplySportsBar installer (by reali22)
#   wget -q --no-check-certificate https://raw.githubusercontent.com/Ahmed-Mohammed-Abbas/SimplySportsBar-SSB/main/installer.sh -O - | /bin/sh
REPO="Ahmed-Mohammed-Abbas/SimplySportsBar-SSB"
BRANCH="main"
RAW="https://raw.githubusercontent.com/$REPO/$BRANCH"
DEST="/usr/lib/enigma2/python/Plugins/Extensions/SimplySportsBar"
TMP="/tmp/SimplySportsBar-install"
echo "Installing SimplySportsBar (by reali22) ..."
rm -rf "$TMP"
mkdir -p "$TMP" || exit 1
FILES=$(wget -q --no-check-certificate -O - "$RAW/files.txt" | tr -d '\r')
if [ -z "$FILES" ]; then
    echo "Could not download the file list from GitHub."
    exit 1
fi
for f in $FILES; do
    case "$f" in */*|.*) continue ;; esac
    if ! wget -q --no-check-certificate -O "$TMP/$f" "$RAW/$f"; then
        echo "Download failed: $f"
        rm -rf "$TMP"
        exit 1
    fi
done
mkdir -p "$DEST" && cp -f "$TMP"/* "$DEST"/ && rm -rf "$TMP"
VER=$(wget -q --no-check-certificate -O - "$RAW/version.txt" | head -n 1 | tr -d '\r')
echo "SimplySportsBar $VER installed. Restart the GUI to use it."
exit 0
