#!/bin/bash
##setup command=wget -q "--no-check-certificate" https://raw.githubusercontent.com/ciefp/CiefpYouTube/main/installer.sh -O - | /bin/sh

######### Only This 2 lines to edit with new version ######
version='3.0'
changelog='\nNEW in v3.0: Native 4K UHD (3840x2160) DASH streaming (VP9), Fast stream extraction via Taapat/Warder YouTube engine (~3s), Automatic FHD fallback when 4K VP9 unavailable, Single Play 4K + Playlist Player 4K, 4K UHD icon on mini skin, Remaining time display in playlist, Watchdog timeout with auto-skip, DASH cache for faster repeat playback, AV1 filtering (no black screen), Reworked playback menu (1.Single 2.Playlist 3-6.Download), Live channels (video + audio), Improved stability and speed.'
##############################################################

# Check if we should skip restart (for batch installations)
SKIP_REBOOT="${SKIP_REBOOT:-0}"

TMPPATH=/tmp/CiefpYouTube

if [ ! -d /usr/lib64 ]; then
	PLUGINPATH=/usr/lib/enigma2/python/Plugins/Extensions/CiefpYouTube
else
	PLUGINPATH=/usr/lib64/enigma2/python/Plugins/Extensions/CiefpYouTube
fi

# Check package manager status
if [ -f /var/lib/dpkg/status ]; then
	STATUS=/var/lib/dpkg/status
	OSTYPE=DreamOs
else
	STATUS=/var/lib/opkg/status
	OSTYPE=Dream
fi

echo "========================================"
echo " CiefpYouTube v3.0"
echo "========================================"
echo " • 4K UHD DASH streaming (VP9)"
echo " • Fast Taapat/Warder engine (~3s)"
echo " • Playlist Player 4K auto-next"
echo " • Live channels (video + audio)"
echo " • FHD fallback + AV1 filtering"
echo "========================================"
echo " Credits:"
echo "  • Taapat/enigma2-plugin-youtube (GPL-2.0)"
echo "  • WarderYouTube (GPL-2.0)"
echo "  • Created by Ciefp © 2026"
echo "========================================"

# ============ DETEKCIJA OPENATV VERZIJE ============
get_openatv_version() {
	if [ -f /etc/image-version ]; then
		grep -i "version=" /etc/image-version 2>/dev/null | cut -d'=' -f2 | cut -d'.' -f1,2
	else
		echo ""
	fi
}

# ============ INSTALACIJA ffmpeg (obavezno za spajanje video/audio) ============
install_ffmpeg() {
	echo "[CiefpYouTube] Installing ffmpeg (required for video/audio merging)..."
	
	if [ "$OSTYPE" = "DreamOs" ]; then
		apt-get update && apt-get install ffmpeg -y
	else
		opkg update && opkg install ffmpeg
	fi
	
	if command -v ffmpeg >/dev/null 2>&1; then
		echo "[CiefpYouTube] ffmpeg installed successfully: $(ffmpeg -version | head -1)"
	else
		echo "[CiefpYouTube] WARNING: ffmpeg installation failed - FHD/4K may not work!"
	fi
}

# ============ FALLBACK: yt-dlp Python modul ============
install_ytdlp_python() {
	echo "[CiefpYouTube] Installing yt-dlp Python module..."
	
	# Prvo probaj opkg (OpenATV 8.x ima python3-yt-dlp)
	if opkg list-installed 2>/dev/null | grep -q "python3-yt-dlp"; then
		echo "[CiefpYouTube] python3-yt-dlp already installed via opkg"
		return 0
	fi
	
	if [ "$OSTYPE" = "DreamOs" ]; then
		apt-get update && apt-get install -y python3-yt-dlp 2>/dev/null || true
	else
		opkg update && opkg install python3-yt-dlp 2>/dev/null || true
	fi
	
	if python3 -c "import yt_dlp" >/dev/null 2>&1; then
		echo "[CiefpYouTube] yt-dlp Python module installed successfully (opkg)"
		return 0
	fi
	
	# Fallback na pip3 (ako postoji)
	if command -v pip3 >/dev/null 2>&1; then
		echo "[CiefpYouTube] Trying pip3 fallback..."
		pip3 install --upgrade yt-dlp
		if python3 -c "import yt_dlp" >/dev/null 2>&1; then
			echo "[CiefpYouTube] yt-dlp Python module installed successfully (pip3)"
			return 0
		fi
	fi
	
	echo "[CiefpYouTube] WARNING: yt-dlp Python module not installed (opkg/pip3 failed)"
	return 1
}

# ============ INSTALACIJA yt-dlp (NIGHTLY sa GitHub-a) ============
install_ytdlp() {
	echo "[CiefpYouTube] Installing yt-dlp NIGHTLY from GitHub..."
	
	# Ukloni postojeći iz opkg-a (ako postoji) da ne pravi konflikt
	if [ "$OSTYPE" = "DreamOs" ]; then
		apt-get remove -y python3-yt-dlp 2>/dev/null || true
	else
		opkg remove python3-yt-dlp 2>/dev/null || true
	fi
	
	# Ukloni stari binary
	[ -f /usr/bin/yt-dlp ] && rm -f /usr/bin/yt-dlp
	
	# Preuzmi nightly binary sa GitHub-a
	echo "[CiefpYouTube] Downloading yt-dlp nightly..."
	wget --no-check-certificate \
		https://github.com/yt-dlp/yt-dlp-nightly-builds/releases/latest/download/yt-dlp \
		-O /usr/bin/yt-dlp
	
	if [ ! -s /usr/bin/yt-dlp ]; then
		echo "[CiefpYouTube] ERROR: Failed to download yt-dlp binary!"
		install_ytdlp_python
		return
	fi
	
	chmod +x /usr/bin/yt-dlp
	
	# Test da li binary radi
	if /usr/bin/yt-dlp --version >/dev/null 2>&1; then
		echo "[CiefpYouTube] yt-dlp nightly installed: $(/usr/bin/yt-dlp --version)"
		# DODATO: Uvek instaliraj i Python modul za import yt_dlp
		install_ytdlp_python
	else
		echo "[CiefpYouTube] Binary not working, trying Python version..."
		install_ytdlp_python
	fi
}

# ============ INSTALACIJA Node.js (JavaScript runtime za yt-dlp) ============
install_nodejs() {
	echo "[CiefpYouTube] Checking for Node.js (required for YouTube JS challenges)..."
	
	if command -v node >/dev/null 2>&1; then
		echo "[CiefpYouTube] Node.js already installed: $(node --version)"
		return 0
	fi
	
	echo "[CiefpYouTube] Installing Node.js..."
	if [ "$OSTYPE" = "DreamOs" ]; then
		apt-get update && apt-get install nodejs -y
	else
		opkg update && opkg install nodejs
	fi
	
	if command -v node >/dev/null 2>&1; then
		echo "[CiefpYouTube] Node.js installed: $(node --version)"
	else
		echo "[CiefpYouTube] WARNING: Node.js installation failed - trying alternative..."
		install_deno
	fi
}

# ============ INSTALACIJA Deno (alternativa za Node.js) ============
install_deno() {
	echo "[CiefpYouTube] Installing Deno as Node.js alternative..."
	
	ARCH=$(uname -m)
	case "$ARCH" in
		aarch64)
			DENO_URL="https://github.com/denoland/deno/releases/download/v1.40.0/deno-aarch64-unknown-linux-gnu.zip"
			;;
		armv7l)
			DENO_URL="https://github.com/denoland/deno/releases/download/v1.40.0/deno-armv7-unknown-linux-gnueabihf.zip"
			;;
		*)
			DENO_URL="https://github.com/denoland/deno/releases/download/v1.40.0/deno-x86_64-unknown-linux-gnu.zip"
			;;
	esac
	
	cd /tmp
	wget --no-check-certificate "$DENO_URL" -O deno.zip
	unzip -o deno.zip
	chmod +x deno
	cp deno /usr/bin/
	rm -f deno.zip deno
	
	if command -v deno >/dev/null 2>&1; then
		echo "[CiefpYouTube] Deno installed successfully: $(deno --version | head -1)"
		DENO_INSTALLED=true
	else
		echo "[CiefpYouTube] WARNING: Deno installation failed!"
		DENO_INSTALLED=false
	fi
}

# ============ INSTALACIJA yt-dlp-ejs (EJS challenge solver) ============
install_ytdlp_ejs() {
	echo "[CiefpYouTube] Installing yt-dlp-ejs (EJS challenge solver)..."
	
	# Prvo probaj opkg (OpenATV 8.x ima python3-yt-dlp-ejs)
	if opkg list-installed 2>/dev/null | grep -q "python3-yt-dlp-ejs"; then
		echo "[CiefpYouTube] python3-yt-dlp-ejs already installed via opkg"
		return 0
	fi
	
	if [ "$OSTYPE" = "DreamOs" ]; then
		apt-get update && apt-get install -y python3-yt-dlp-ejs 2>/dev/null || true
	else
		opkg update && opkg install python3-yt-dlp-ejs 2>/dev/null || true
	fi
	
	if python3 -c "import yt_dlp_ejs" >/dev/null 2>&1; then
		echo "[CiefpYouTube] yt-dlp-ejs installed successfully (opkg)"
		return 0
	fi
	
	# Fallback na pip3 (ako postoji)
	if command -v pip3 >/dev/null 2>&1; then
		echo "[CiefpYouTube] Trying pip3 fallback..."
		pip3 install yt-dlp-ejs --upgrade
		if python3 -c "import yt_dlp_ejs" >/dev/null 2>&1; then
			echo "[CiefpYouTube] yt-dlp-ejs installed successfully (pip3)"
			return 0
		fi
	fi
	
	echo "[CiefpYouTube] WARNING: yt-dlp-ejs not installed (opkg/pip3 failed)"
	return 1
}

# ============ KREIRANJE yt-dlp CONFIG FAJLA (KLJUČNO ZA FHD/4K) ============
create_ytdlp_config() {
	echo "[CiefpYouTube] Creating yt-dlp configuration file..."
	
	mkdir -p /home/root/.config/yt-dlp
	
	# Osnovni config
	cat > /home/root/.config/yt-dlp/config << 'EOF'
# FHD/4K format - best video + best audio merged
-f bestvideo[height<=1080][ext=mp4]+bestaudio[ext=m4a]/best[height<=1080][ext=mp4]/best

# Tihi rad
--no-warnings

# Koristi samo kompatibilne formate
--no-check-formats

# Preuzmi EJS sa GitHub-a
--remote-components ejs:github

# Spajanje streamova
--merge-output-format mp4
EOF

	# Dodaj JS runtime (node ili deno)
	if command -v node >/dev/null 2>&1; then
		echo "--js-runtimes node" >> /home/root/.config/yt-dlp/config
		echo "[CiefpYouTube] yt-dlp configured to use Node.js"
	elif command -v deno >/dev/null 2>&1; then
		echo "--js-runtimes deno" >> /home/root/.config/yt-dlp/config
		echo "[CiefpYouTube] yt-dlp configured to use Deno"
	fi
	
	# Dodaj format sort za bolji odabir
	echo "--format-sort res:1080,codec:av1:mp4" >> /home/root/.config/yt-dlp/config
	
	echo "[CiefpYouTube] yt-dlp configuration created successfully"
}

# ============ INSTALACIJA python3-requests ============
if grep -qs "Package: python3-requests" $STATUS ; then
	echo "[CiefpYouTube] python3-requests is already installed."
else
	echo "[CiefpYouTube] python3-requests is missing! Installing..."
	if [ "$OSTYPE" = "DreamOs" ]; then
		apt-get update && apt-get install python3-requests -y
	else
		opkg update && opkg install python3-requests
	fi
fi

# ============ INSTALACIJA python3-json ============
if [ "$OSTYPE" != "DreamOs" ]; then
	if ! opkg list-installed | grep -q "python3-json"; then
		echo "[CiefpYouTube] Installing python3-json..."
		opkg update && opkg install python3-json > /dev/null 2>&1
	fi
fi

echo ""

# ============ INSTALACIJA SVIH KOMPONENTI ZA FHD/4K ============
echo "============================================================="
echo "     Installing FHD/4K required components..."
echo "============================================================="
echo ""

# 1. Instaliraj ffmpeg
install_ffmpeg

# 2. Instaliraj yt-dlp (nightly sa GitHub-a) + Python modul
install_ytdlp

# 3. Instaliraj Node.js (ili Deno)
install_nodejs

# 4. Instaliraj yt-dlp-ejs
install_ytdlp_ejs

# 5. Kreiraj config fajl (NAJVAŽNIJE!)
create_ytdlp_config

echo ""

# ============ VERIFIKACIJA INSTALACIJE ============
echo "============================================================="
echo "     Installation Verification"
echo "============================================================="
echo "yt-dlp:     $(yt-dlp --version 2>/dev/null || echo 'NOT FOUND')"
echo "yt_dlp py:  $(python3 -c 'import yt_dlp; print(yt_dlp.version.__version__)' 2>/dev/null || echo 'NOT FOUND')"
echo "ffmpeg:     $(ffmpeg -version 2>/dev/null | head -1 | cut -d' ' -f1-3 || echo 'NOT FOUND')"
echo "node:       $(node --version 2>/dev/null || echo 'NOT FOUND')"
echo "deno:       $(deno --version 2>/dev/null | head -1 || echo 'NOT FOUND')"
echo "pip3:       $(pip3 --version 2>/dev/null | cut -d' ' -f1-2 || echo 'NOT FOUND')"
echo "yt-dlp-ejs: $(pip3 show yt-dlp-ejs 2>/dev/null | grep Version || echo 'NOT FOUND')"
echo "config:     $(test -f /home/root/.config/yt-dlp/config && echo 'OK' || echo 'NOT FOUND')"
echo ""

# ============ INSTALACIJA PLUGINA ============
## Remove old tmp directory if exists
[ -d $TMPPATH ] && rm -rf $TMPPATH > /dev/null 2>&1

## Remove old plugin directory before upgrade
[ -d $PLUGINPATH ] && rm -rf $PLUGINPATH

# Download and install plugin
mkdir -p $TMPPATH
cd $TMPPATH
set -e

echo "[CiefpYouTube] Downloading latest plugin package from GitHub..."
wget --no-check-certificate https://github.com/ciefp/CiefpYouTube/archive/refs/heads/main.tar.gz
tar -xzf main.tar.gz
cp -r 'CiefpYouTube-main/usr' '/'

set +e
cd
sleep 2

### Check if plugin installed correctly
if [ ! -d $PLUGINPATH ]; then
	echo "!!! SOMETHING WENT WRONG - CiefpYouTube not installed !!!"
	exit 1
fi

# Clean up installation trash
rm -rf $TMPPATH > /dev/null 2>&1
sync

echo ""
echo "#########################################################"
echo "#           CiefpYouTube v$version INSTALLED            #"
echo "#                                                       #"
echo "#  NEW in v3.0:                                        #"
echo "#  - 4K UHD DASH streaming (VP9)                       #"
echo "#  - Fast Taapat/Warder engine (~3s)                   #"
echo "#  - Auto FHD fallback if 4K VP9 unavailable           #"
echo "#  - Single Play 4K + Playlist Player 4K               #"
echo "#  - 4K UHD icon + remaining time in playlist          #"
echo "#  - Watchdog timeout + DASH cache                     #"
echo "#  - AV1 filtering + Live channels (video+audio)       #"
echo "#  - Reworked menu: 1.Single 2.Playlist 3-6.Download   #"
echo "#                                                       #"
echo "#  Main Features:                                      #"
echo "#  - Search, Shorts, Music, Trailers, News, Gaming     #"
echo "#  - Live streams, Podcasts, User/Live channels        #"
echo "#  - Playlist manager & configurable max results       #"
echo "#  - 4K UHD DASH streaming (VP9)                       #"
echo "#                                                       #"
echo "#  Installed components:                               #"
echo "#  - ffmpeg (video/audio merging)                      #"
echo "#  - yt-dlp NIGHTLY (stream extractor) + Python module #"
echo "#  - Node.js/Deno (JavaScript runtime)                 #"
echo "#  - yt-dlp-ejs (EJS challenge solver)                 #"
echo "#  - yt-dlp config for FHD/4K                          #"
echo "#                                                       #"
echo "#  Credits:                                            #"
echo "#  - Taapat/enigma2-plugin-youtube (GPL-2.0)           #"
echo "#  - WarderYouTube (GPL-2.0)                           #"
echo "#                                                       #"
echo "#                  developed by ciefp                   #"
echo "#                  .::CiefpSettings::.                  #"
echo "#               https://github.com/ciefp                #"
echo "#########################################################"

# Only restart if SKIP_REBOOT is not set to 1
if [ "$SKIP_REBOOT" = "0" ]; then
	echo "#            your Device will RESTART Now               #"
	echo "#########################################################"
	sleep 3
	killall -9 enigma2
else
	echo "#        Restart skipped (batch installation)           #"
	echo "#########################################################"
fi

exit 0