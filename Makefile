#!/usr/bin/env make -f
# makefile-profile: host
.ONESHELL:
.DEFAULT_GOAL := help
.DELETE_ON_ERROR:
.SUFFIXES:

SHELL = /bin/bash
.SHELLFLAGS := -eu -o pipefail -c
MAKEFLAGS += --no-builtin-rules --no-builtin-variables --warn-undefined-variables
FORCE := $(if $(findstring B,$(firstword -$(MAKEFLAGS))),true)

ifeq ($(shell id -u), 0)
$(error This Makefile MUST NOT be executed as root.)
endif

COLOR_GREEN := \033[0;32m
COLOR_RED := \033[0;31m
COLOR_BLUE := \033[0;34m
COLOR_YELLOW := \033[0;33m
END_COLOR := \033[0m

INFO := $(COLOR_GREEN)
WARN := $(COLOR_YELLOW)
ERR := $(COLOR_RED)

colon := :
$(colon) := :
space := $(subst ,, )
dash := -
slash := /

define NEWLINE :=


endef

export XDG_CONFIG_HOME ?= $(HOME)/.config
export XDG_DATA_HOME ?= $(HOME)/.local/share
export XDG_STATE_HOME ?= $(HOME)/.local/state
export XDG_CACHE_HOME ?= $(HOME)/.cache
export XDG_DOWNLOAD_DIR ?= $(HOME)/Downloads
export XDG_PICTURES_DIR ?= $(HOME)/Pictures
export NVM_DIR ?= $(XDG_DATA_HOME)/nvm
export NOW := $(shell date +%Y-%m-%d_%H:%M:%S)
export TODAY := $(shell date -I)

FEDORA_VERSION := $(shell rpm -E %fedora)
MODEL := $(shell (if [ -r /sys/devices/virtual/dmi/id/product_name ]; then \
	cat /sys/devices/virtual/dmi/id/product_name; \
	elif command -v hostnamectl >/dev/null 2>&1; then \
	hostnamectl | sed -n 's/.*Hardware Model: //p'; \
	fi) | tr "[:upper:]" "[:lower:]" | sed 's/ /-/g')
OS_RELEASE_EOL := $(shell sed -n 's/^SUPPORT_END=//p' /etc/os-release)

DF_MAKEFILE_NAME := $(abspath $(lastword $(MAKEFILE_LIST)))
DF_ROOT := $(abspath $(dir $(DF_MAKEFILE_NAME)))
DF_FSROOT := $(abspath $(DF_ROOT)/fsroot)
DF_FSHOME := $(abspath $(DF_FSROOT)/home/obatiuk)
DF_FSETC := $(abspath $(DF_FSROOT)/etc)
DF_INCLUDE := $(abspath $(DF_ROOT)/include)
DF_DEVICE := $(abspath $(DF_INCLUDE)/device)
DF_GNOME := $(abspath $(DF_INCLUDE)/DE/GNOME)
DF_VIVALDI_CONF := $(DF_FSHOME)/.config/vivaldi/CustomUIModifications
DF_BACKUP_CONF := $(DF_FSHOME)/.home/backup

DOTHOME := $(abspath $(HOME)/.home)
BASHRCD := $(abspath $(HOME)/.bashrc.d)
DOTHOME_BIN := $(abspath $(DOTHOME)/bin)
DOTHOME_OPT := $(abspath $(DOTHOME)/opt)
DOTHOME_BACKUP := $(abspath $(DOTHOME)/backup)
PASS_HOME := $(abspath $(HOME)/.password-store)
PASS_EXT := $(abspath $(PASS_HOME)/.extensions)

ULAUNCHER_EXT := $(XDG_DATA_HOME)/ulauncher/extensions
VIVALDI_CONF := $(XDG_CONFIG_HOME)/vivaldi/CustomUIModifications
BACKUP_CONF := $(DOTHOME_BACKUP)

COPR_DDCUTIL_REPO := /etc/yum.repos.d/_copr\:copr.fedorainfracloud.org\:rockowitz\:ddcutil.repo

# Backup configuration names
CONF_BACKUP := system nebula home

# Backup environment names
ENV_BACKUP := primary secondary cloud

DOCKER_CMD := podman

INSTALL =
FILES =
PATCH =
SETUP =
BACKUP =
UPDATE =
CLEAN =
CHECK =
PKG_RPM =

# Include secrets when unlocked (allow help, print-vars, and systemd *-no-deps targets when locked)
BACKUP_HOST ?=
STEP_CA_URL ?=
HOMELAB_ROOT_CA_SHA256 ?=
ROOT_CA_V2_ANCHOR ?= /etc/pki/ca-trust/source/anchors/homelab-rootca.crt
PRIVATE_MOUNT ?=
HOME_WIFI_SSID ?=
HOME_WIFI_PASSKEY ?=
HOME_WIFI_CLONED_MAC ?=

-include $(DF_INCLUDE)/secrets.mk

ifneq ($(strip $(filter-out help print-vars %-no-deps,$(or $(MAKECMDGOALS),help))),)
$(foreach v,BACKUP_HOST STEP_CA_URL HOMELAB_ROOT_CA_SHA256 ROOT_CA_V2_ANCHOR PRIVATE_MOUNT \
	HOME_WIFI_SSID HOME_WIFI_PASSKEY HOME_WIFI_CLONED_MAC,\
	$(if $(strip $(value $v)),,$(error $v is not set - ensure include/secrets.mk is unlocked via 'git-crypt unlock')))
endif

########################################################################################################################
#
# Functions
#

# Remove all URI components except package name and arch if the package is an URL
# Force package installation if `-B` flag is present
define dnf
	$(eval _DNF_PKGS := $(foreach pkg,$(strip $(1)),\
		$(if $(findstring $(slash),$(pkg)),$(subst .rpm,,$(lastword $(subst $(slash),$(space),$(pkg)))),$(pkg))))
	$(if $(FORCE), \
		sudo dnf -y install $(strip $(1)), \
		rpm -q $(_DNF_PKGS) >/dev/null 2>&1 || sudo dnf -y install $(strip $(1)))
endef

define clone
	install -d $(DOTHOME_OPT)
	if [ ! -d $(DOTHOME_OPT)/$(1) ]; then git clone 'https://github.com/obatiuk/$(1)' $(DOTHOME_OPT)/$(1); fi
	git -C $(DOTHOME_OPT)/$(1) pull
endef

define log
	echo -e "$(subst ",,$(1))$(subst ",,$(2))$(END_COLOR)"
endef

########################################################################################################################
#
# Includes
#

# Include model-specific patches
-include $(DF_DEVICE)/$(MODEL)/$(MODEL).mk
# Include desktop environment configuration
-include $(DF_GNOME)/GNOME.mk

########################################################################################################################
#
# Packages & Services
#

##@ Provisioning

# All RPM packages that do not require manual installation steps
PKG_RPM += rpm dnf5 rpmconf pam-u2f pamu2fcfg audit plymouth-system-theme NetworkManager
PKG_RPM += akmods fwupd bluez mokutil brightnessctl ssh-audit coreutils openssl tuned acpi lm_sensors sysstat thermald
PKG_RPM += make tree usbguard-selinux usbguard-notifier usbguard-dbus cifs-utils sharutils binutils usbutils pciutils
PKG_RPM += iwlwifi-dvm-firmware iwlwifi-mld-firmware iwlwifi-mvm-firmware
PKG_RPM += xdg-utils xdg-user-dirs man-pages fuse fuse-libs gettext-envsubst
PKG_RPM += bash bash-completion screen progress pv tio dialog catimg wget2 wget2-wget bc uuid crudini symlinks
PKG_RPM += fastfetch duf fd-find ydiff gdk-pixbuf2 feh nano htop btop fzf less httpie lynis cheat tldr golang
PKG_RPM += policycoreutils-devel mdns-scan fping nmap iotop-c tcpdump avahi avahi-tools samba-client
PKG_RPM += gnupg2 pinentry-tty pass-otp pass-audit curl jq libnotify libsecret pwgen
PKG_RPM += 7zip-standalone unrar bsdtar cabextract tar odt2txt qrencode moreutils
PKG_RPM += glow micro bat mc git gh diffutils git-lfs git-extras git-credential-libsecret git-crypt lynx whois
PKG_RPM += perl-Image-ExifTool calibre ebook-tools dos2unix graphviz jpegoptim ImageMagick
PKG_RPM += java-25-openjdk java-25-openjdk-devel adoptium-temurin-java-repository
PKG_RPM += python3 python3-pip python3-devel python3-virtualenv shfmt ShellCheck
PKG_RPM += libreoffice-writer libreoffice-calc libreoffice-filters minder firefox xsensors ffmpeg
PKG_RPM += diff-pdf media-player-info steam-devices kernel-modules-extra
PKG_RPM += dracut-squash NetworkManager-config-connectivity-fedora
PKG_RPM += clamav clamav-freshclam clamav-data
PKG_RPM += restic rsync rclone
PKG_RPM += cups hplip hplip-gui

# Legacy Fedora 43 compatibility (remove this block after upgrading to Fedora 44)
ifeq ($(FEDORA_VERSION),43)
PKG_RPM += gstreamer1-vaapi
video-codecs: | gstreamer1-vaapi
endif

# DNF plugins
EXT_DNF := dnf5-plugins remove-retired-packages dracut-config-rescue clean-rpm-gpg-pubkey

# All `snap` packages that do not require manual installation steps
PKG_SNAP := chromium-ffmpeg mqtt-explorer

# All **user** `flatpak` that do not require manual installation steps
PKG_FLATPAK := org.gnupg.GPA be.alexandervanhee.gradia com.core447.StreamController

PKG_APPIMAGE := https://download.live.ledger.com/ledger-live-desktop-4.0.0-linux-x86_64.AppImage
PKG_APPIMAGE += https://github.com/espotek-org/Labrador/releases/download/continuous/Labrador-3ce3d75-x86_64.AppImage
PKG_APPIMAGE += https://files.nordicsemi.com/artifactory/web-assets-com_nordicsemi/external/swtools/ncd/launcher/v5.3.0/nrfconnect-5.3.0-x86_64.AppImage
PKG_APPIMAGE += https://www.mindomo.com/download/11.1/Mindomo_v.11.1.8_x64.AppImage

# Font packages
PKG_FONT := google-droid-sans-fonts google-droid-serif-fonts google-droid-sans-mono-fonts
PKG_FONT += google-roboto-fonts adobe-source-code-pro-fonts dejavu-sans-fonts dejavu-sans-mono-fonts
PKG_FONT += dejavu-serif-fonts liberation-mono-fonts liberation-narrow-fonts liberation-sans-fonts
PKG_FONT += liberation-serif-fonts jetbrains-mono-fonts-all fontawesome-fonts-all fontawesome4-fonts fira-code-fonts

# VSCode extensions
EXT_VSCODE := EditorConfig.EditorConfig jianbingfang.dupchecker mechatroner.rainbow-csv bierner.markdown-mermaid
EXT_VSCODE += bpruitt-goddard.mermaid-markdown-syntax-highlighting eamodio.gitlens ecmel.vscode-html-css
EXT_VSCODE += humao.rest-client jebbs.plantuml moshfeu.compare-folders ms-azuretools.vscode-docker ph-hawkins.arc-plus
EXT_VSCODE += PKief.material-icon-theme redhat.java redhat.vscode-xml redhat.vscode-yaml
EXT_VSCODE += streetsidesoftware.code-spell-checker timonwong.shellcheck usernamehw.errorlens vscjava.vscode-maven
EXT_VSCODE += yzhang.markdown-all-in-one ms-python.python lintangwisesa.arduino ms-vscode.makefile-tools
EXT_VSCODE += keesschollaart.vscode-home-assistant

# IntelliJ extensions
EXT_INTELLIJ := ru.adelf.idea.dotenv lermitage.intellij.battery.status Docker name.kropp.intellij.makefile
EXT_INTELLIJ += com.jetbrains.plugins.ini4idea net.sjrx.intellij.plugins.systemdunitfiles com.intellij.ml.llm
EXT_INTELLIJ += it.casaricci.hass.plugin

# `micro` editor extensions
EXT_MICRO += $(addprefix micro_,editorconfig fzf filemanager)

INSTALL += firewalld
firewalld:
	@$(call dnf, $@)
	@sudo systemctl enable --now $@
	@_reload=false
	@if [ "$$(sudo firewall-cmd --get-default-zone)" != 'public' ]; then
	@	sudo firewall-cmd --set-default-zone='public'
	@	_reload=true
	@fi
	@if sudo firewall-cmd --permanent --zone=public --query-service=ssh 2>/dev/null || \
	    sudo firewall-cmd --permanent --zone=public --query-service=mdns 2>/dev/null || \
	    sudo firewall-cmd --permanent --zone=public --query-forward 2>/dev/null; then
	@		echo "Hardening public zone..."
	@		sudo firewall-cmd --permanent --zone=public --remove-service=ssh 2>/dev/null || true
	@		sudo firewall-cmd --permanent --zone=public --remove-service=mdns 2>/dev/null || true
	@		sudo firewall-cmd --permanent --zone=public --remove-forward 2>/dev/null || true
	@		_reload=true
	@fi
	@if [ "$${_reload}" = "true" ]; then
	@	sudo firewall-cmd --reload
	@fi

INSTALL += network
network: ## Configure firewalld zones and home wired/Wi-Fi profiles
network: /etc/NetworkManager/system-connections/wired-home.nmconnection \
	/etc/NetworkManager/system-connections/wifi-home.nmconnection \
	/etc/firewalld/zones/home-trusted.xml | firewalld
	@# Bring down auto-generated wired connections
	@nmcli -t -f NAME connection show | grep '^Wired connection' | while read -r conn; do
	@	sudo nmcli connection down "$$conn" 2>/dev/null || true
	@done || true

	@# Connect to wired, fallback to wifi using short-circuit evaluation
	@_connected=false
	@if nmcli -t -f NAME,STATE connection show --active | grep -q '^wired-home:activated' || \
	    sudo nmcli connection up wired-home 2>/dev/null; then
	@	echo "wired-home is active and configured."
	@	_connected=true
	@elif nmcli -t -f NAME,STATE connection show --active | grep -q '^wifi-home:activated' || \
	      sudo nmcli connection up wifi-home 2>/dev/null; then
	@	echo "wifi-home is active and configured."
	@	_connected=true
	@else
	@	echo "ERROR: Failed to activate either wired-home or wifi-home."
	@fi

	@# Clean up old connections ONLY if a home network is active
	@if [ "$${_connected}" = "true" ]; then
	@	nmcli -t -f NAME connection show | grep '^Wired connection' | while read -r conn; do
	@		sudo nmcli connection delete "$$conn" 2>/dev/null || true
	@	done || true
	@fi

INSTALL += dnf-plugins
dnf-plugins: $(EXT_DNF)
	@if rpm -q PackageKit-command-not-found >/dev/null 2>&1; then
	@	sudo dnf remove -y PackageKit-command-not-found >/dev/null 2>&1
	@fi

INSTALL += dnf-settings
dnf-settings: /etc/dnf/dnf.conf crudini
	@sudo crudini --ini-options=nospace --set $< main fastestmirror 1
	@sudo crudini --ini-options=nospace --set $< main max_parallel_downloads 10
	@sudo crudini --ini-options=nospace --set $< main ip_resolve 4

INSTALL += fedora-workstation-repositories
fedora-workstation-repositories: | crudini
	@$(call dnf,$@)
	@if [ "$$(crudini --get /etc/yum.repos.d/google-chrome.repo google-chrome enabled 2>/dev/null)" != "1" ]; then
	@	sudo dnf config-manager setopt google-chrome.enabled=1
	@fi

INSTALL += core
core:
	@$(if $(FORCE), \
		sudo dnf -y group install core, \
		dnf group list --installed --hidden | grep -q '^core[[:space:]]' || sudo dnf -y group install core)

INSTALL += ecryptfs-utils
ecryptfs-utils:
	@$(call dnf,$@)
	@sudo modprobe ecryptfs
	@sudo usermod -aG ecryptfs '$(USER)'

INSTALL += fonts-ms
fonts-ms: | curl
	@$(call dnf,xorg-x11-font-utils)
	@if [ -n "$(FORCE)" ] || ! rpm -q msttcore-fonts-installer >/dev/null 2>&1; then
	@	_rpm="/tmp/msttcore-fonts-installer-2.6-1.noarch.rpm"
	@	trap 'rm -f "$${_rpm}"' EXIT
	@	curl -fsSL -o "$${_rpm}" \
			"https://phoenixnap.dl.sourceforge.net/project/mscorefonts2/rpms/msttcore-fonts-installer-2.6-1.noarch.rpm"
	@	sudo rpm -Uvh --replacepkgs --nodigest --nofiledigest "$${_rpm}"
	@fi

INSTALL += fonts
fonts: $(PKG_FONT) fonts-ms fonts-nerd

INSTALL += flatpak
flatpak:
	@$(call dnf,$@)
	@sudo flatpak --system remotes | grep 'flathub' > /dev/null || sudo flatpak --system remote-add --if-not-exists \
		flathub https://dl.flathub.org/repo/flathub.flatpakrepo
	@flatpak --user remotes | grep 'flathub' > /dev/null || flatpak --user remote-add --if-not-exists \
		flathub https://dl.flathub.org/repo/flathub.flatpakrepo
	@sudo flatpak --system remote-modify --no-filter --enable flathub
	@flatpak --user remote-modify --no-filter --enable flathub

INSTALL += snapd
snapd:
	@$(call dnf,$@)
	@if ! sudo test -L /snap; then sudo ln -svnf /var/lib/snapd/snap /snap; fi
	@# A manual fix for the broken snap when `/usr/lib/snapd` link exists
	@# (see https://discussion.fedoraproject.org/t/snap-stopped-working-on-f41/161371 and
	@# https://github.com/canonical/snapd/commit/858801cf47fe5e8dc6307e4cf02191b7157fc0c2)
	@if sudo test -L /usr/lib/snapd; then sudo rm -fv /usr/lib/snapd; fi
	@sudo systemctl daemon-reload
	@sudo systemctl enable --now snapd.socket
	@sudo snap wait system seed.loaded || true
	@sudo snap set system refresh.retain=2

INSTALL += nodejs-lts
nodejs-lts: | $(NVM_DIR)/nvm.sh
	@set +u
	@. $(NVM_DIR)/nvm.sh
	@if ! { nvm ls | grep -v 'N/A' || true; } | grep -Eq 'lts/[a-zA-Z]+'; then
	@	nvm install --lts
	@fi

INSTALL += git-split-diffs
git-split-diffs: | nodejs
	@set +u
	@. $(NVM_DIR)/nvm.sh
	@npm list -g $@ >/dev/null 2>&1 || npm install -g $@

INSTALL += docker
docker: ## Install rootless Podman and Docker Compose compatibility
	@if rpm -q docker docker-client docker-common docker-engine >/dev/null 2>&1; then
	@	sudo dnf -y remove --exclude=container-selinux \
			docker \
			docker-client \
			docker-client-latest \
			docker-common \
			docker-selinux \
			docker-engine-selinux \
			docker-engine >/dev/null 2>&1 || true
	@fi
	@$(call dnf,podman docker-compose)
	@sudo groupadd --force docker
	@sudo usermod -aG docker '$(USER)'
	@systemctl --user enable --now podman.socket

INSTALL += ql700
ql700: | cups
	@$(call dnf,https://download.brother.com/welcome/dlfp002191/ql700pdrv-3.1.5-0.i386.rpm)
	@# Fix QL-700 brother printer access when SELinux is enabled
	@# Source:
	@# - http://support.brother.com/g/s/id/linux/en/faq_prn.html?c=us_ot&lang=en&comple=on&redirect=on#f00115
	@# - http://www.pclinuxos.com/forum/index.php?topic=138727.0
	@sudo restorecon -RFv /usr/lib/cups/filter/*
	@sudo setsebool -P cups_execmem 1
	@sudo setsebool mmap_low_allowed 1

INSTALL += video-codecs
video-codecs: ## Install RPM Fusion multimedia codecs and hardware video drivers
video-codecs: /etc/yum.repos.d/rpmfusion-free.repo \
	/etc/yum.repos.d/rpmfusion-nonfree.repo \
	/etc/yum.repos.d/fedora-cisco-openh264.repo | crudini
	@_openh264_repo=/etc/yum.repos.d/fedora-cisco-openh264.repo
	@if [ "$$(crudini --get "$${_openh264_repo}" fedora-cisco-openh264 enabled 2>/dev/null)" != "1" ]; then
	@	sudo dnf config-manager setopt fedora-cisco-openh264.enabled=1
	@fi
	@if rpm -q ffmpeg-free >/dev/null 2>&1; then
	@	sudo dnf -y swap --allowerasing ffmpeg-free ffmpeg
	@else
	@	$(call dnf,ffmpeg)
	@fi
	@sudo dnf -y --skip-unavailable install \
		gstreamer1-plugin-libav \
		gstreamer1-plugins-good \
		gstreamer1-plugins-ugly \
		gstreamer1-plugins-bad-free \
		gstreamer1-plugins-bad-freeworld \
		gstreamer1-plugins-bad-free-extras \
		openh264 mozilla-openh264 gstreamer1-plugin-openh264
	@$(if $(FORCE), \
		sudo dnf -y group install multimedia --setopt=install_weak_deps=False --exclude=PackageKit-gstreamer-plugin, \
		dnf group list --installed --hidden | grep -q '^multimedia[[:space:]]' || \
			sudo dnf -y group install multimedia --setopt=install_weak_deps=False --exclude=PackageKit-gstreamer-plugin)

INSTALL += google-chrome
google-chrome: /etc/yum.repos.d/google-chrome.repo
	@$(call dnf,google-chrome-stable)

INSTALL += vivaldi-bin
vivaldi-bin: /etc/yum.repos.d/vivaldi-fedora.repo
	@$(call dnf,vivaldi-stable)

INSTALL += opera
opera: /etc/yum.repos.d/opera.repo
	@$(call dnf,opera-stable)

INSTALL += keybase
keybase: /etc/yum.repos.d/keybase.repo
	@$(call dnf,$@)

INSTALL += arduino
arduino: flatpak
	@flatpak -y --user install cc.arduino.IDE2
	@sudo usermod -aG dialout,tty,lock '$(USER)'

INSTALL += code
code: snapd
	@sudo snap install $@ --classic

INSTALL += ddcutil
ddcutil: $(COPR_DDCUTIL_REPO)
	@$(call dnf,$@)

INSTALL += plymouth
plymouth: plymouth-system-theme
	@$(call dnf,$@)
	@sudo plymouth-set-default-theme bgrt -R
	@sudo grub2-mkconfig -o /etc/grub2.cfg

INSTALL += tuned-ppd
tuned-ppd: | tuned
	@$(call dnf,$@)
	@sudo systemctl enable --now tuned
	@sudo systemctl enable --now $@
	@sudo tuned-adm profile "$$(tuned-adm recommend)"

INSTALL += pass
pass: | git
	@$(call dnf,$@)
	@install -d $(HOME)/.password-store

EXT_PASS := symlink.bash age.bash ln.bash file.bash update.bash tessen.bash meta.bash
EXT_PASS_FILES := $(addprefix $(PASS_EXT)/,$(EXT_PASS))
EXT_PASS_COMPLETIONS := $(addprefix $(XDG_DATA_HOME)/bash-completion/completions/pass-,ln update tessen meta)

INSTALL += pass-extensions
pass-extensions: ## Install password-store CLI extensions
pass-extensions: | pass pass-otp pass-audit $(EXT_PASS_FILES) $(EXT_PASS_COMPLETIONS)

AUTHSELECT_FEATURES := with-ecryptfs with-fingerprint with-pam-u2f without-nullok

INSTALL += authselect
authselect: | pam-u2f ecryptfs-utils
	@$(call dnf,$@)
	@if ! authselect check >/dev/null 2>&1; then
	@	$(call log,$(ERR),"Current authselect configuration is NOT valid. Aborting to avoid more damage.")
	@	exit 1
	@fi
	@_profile="$$(authselect current --raw 2>/dev/null | awk '{print $$1}')"
	@if [ "$${_profile}" != "sssd" ]; then
	@	sudo authselect select sssd $(AUTHSELECT_FEATURES) -b
	@else
	@	_changed=false
	@	for _feat in $(AUTHSELECT_FEATURES); do
	@		if ! authselect is-feature-enabled "$${_feat}" >/dev/null 2>&1; then
	@			sudo authselect enable-feature "$${_feat}" -b
	@			_changed=true
	@		fi
	@	done
	@	if [ -n "$(FORCE)" ] && [ "$${_changed}" = false ]; then
	@		sudo authselect apply-changes -b
	@	fi
	@fi

INSTALL += pip
pip: | python3
	@$(call dnf,python3-pip)

INSTALL += smartmontools
smartmontools:
	@$(call dnf,$@)
	@sudo systemctl enable --now smartd

INSTALL += obsidian
obsidian: | flatpak
	@if ! flatpak info --system md.obsidian.Obsidian >/dev/null 2>&1; then
	@	if [ -s "$(OBSIDIAN_BUNDLE_DIR)/obsidian-app.flatpak" ] && \
			[ -s "$(OBSIDIAN_BUNDLE_DIR)/freedesktop-platform-22.08.flatpak" ]; then
	@		for _b in freedesktop-platform-22.08 freedesktop-gl-22.08 freedesktop-gl-22.08-extra \
				freedesktop-vaapi-22.08 freedesktop-openh264-2.2.0 obsidian-app; do
	@			if [ -s "$(OBSIDIAN_BUNDLE_DIR)/$${_b}.flatpak" ]; then
	@				sudo flatpak install -y --system --bundle "$(OBSIDIAN_BUNDLE_DIR)/$${_b}.flatpak"
	@			fi
	@		done
	@	else
	@		$(call log,$(WARN),"[INSTALL ] Obsidian: Offline bundles missing in $(OBSIDIAN_BUNDLE_DIR); skipping.")
	@	fi
	@fi
	@if ! flatpak mask --system | grep -Fxq 'md.obsidian.Obsidian'; then
	@	sudo flatpak mask --system md.obsidian.Obsidian
	@fi

INSTALL += steam
steam: | flatpak steam-devices kernel-modules-extra /etc/yum.repos.d/rpmfusion-nonfree.repo
	@flatpak install -y --user flathub com.valvesoftware.Steam \
		com.valvesoftware.Steam.CompatibilityTool.Proton \
		com.valvesoftware.Steam.Utility.gamescope \
		org.freedesktop.Platform.VulkanLayer.gamescope
	@flatpak override --user --filesystem=/run/udev:ro --device=all com.valvesoftware.Steam

INSTALL += logrotate
logrotate:
	@$(call dnf,$@)
	@sudo systemctl enable --now $@.timer

.PHONY: browserpass-bin
browserpass-bin: | git coreutils golang
	@$(call clone,browserpass-native.git)
	@make -C $(DOTHOME_OPT)/browserpass-native.git browserpass configure
	@sudo make -C $(DOTHOME_OPT)/browserpass-native.git install
	@make -C $(DOTHOME_OPT)/browserpass-native.git hosts-chrome-user hosts-firefox-user hosts-vivaldi-user \
		policies-chrome-user policies-vivaldi-user
	@make -C $(DOTHOME_OPT)/browserpass-native.git clean

INSTALL += browserpass
browserpass: ## Build and configure Browserpass host
browserpass: | pass pass-extensions $(PASS_HOME)/.browserpass.json browserpass-bin

INSTALL += geoclue2
geoclue2: /etc/geoclue/geoclue.conf | crudini
	@$(call dnf,$@)
	@sudo crudini --ini-options=nospace --set $< wifi enable true
	@sudo crudini --ini-options=nospace --set $< wifi url 'https://beacondb.net/v1/geolocate'
	@sudo systemctl restart geoclue

INSTALL += proton-mail-bridge
proton-mail-bridge: $(PASS_HOME)/.gitignore | pass
	@if [ -n "$(FORCE)" ] || ! rpm -q protonmail-bridge >/dev/null 2>&1; then
	@	sudo dnf -y install https://proton.me/download/bridge/protonmail-bridge-3.13.0-1.x86_64.rpm
	@fi
	@if ! grep -q 'protonmail-credentials' $<; then
	@	echo 'protonmail-credentials' >> $<
	@	echo 'docker-credential-helpers' >> $<
	@fi

EDITORS := /usr/bin/vi /usr/bin/nano /usr/bin/micro

INSTALL += editor-alternatives
editor-alternatives: micro
	@$(foreach editor,$(EDITORS),sudo alternatives --install '/usr/bin/editor' editor '$(editor)' 0;$(NEWLINE))
	@sudo alternatives --set editor '/usr/bin/micro'

INSTALL += firewall-profiles
firewall-profiles:
# TODO:
# - public and home profiles
# - find a way to assign firewall profile to an interface

INSTALL += backup-services
backup-services: ## Install Restic user services and enable stats units
backup-services: rclone | $(XDG_CONFIG_HOME)/systemd/user/restic-backup@.service \
	$(XDG_CONFIG_HOME)/systemd/user/restic-stats@.service \
	$(XDG_CONFIG_HOME)/systemd/user/restic-check@.service \
	$(DOTHOME_BACKUP)/.env.restic.primary \
	$(DOTHOME_BACKUP)/.env.restic.secondary \
	$(DOTHOME_BACKUP)/.env.restic.cloud \
	$(DOTHOME_BACKUP)/.conf.backup.home \
	$(DOTHOME_BACKUP)/.conf.backup.nebula \
	$(DOTHOME_BACKUP)/.conf.backup.system
	@$(NEWLINE)# Enable all `restic-stats` services
	@$(foreach conf,$(CONF_BACKUP),\
		$(foreach env,$(ENV_BACKUP),\
			$(NEWLINE)@systemctl enable --user restic-stats@$(conf)-$(env).service))

INSTALL += mosquitto
mosquitto:
	@$(call dnf,$@)
	@if systemctl -q is-enabled $@ > /dev/null; then
		# Disable mosquitto services, we need only mosquitto_pub/sub binaries
	@	sudo systemctl stop $@
	@	sudo systemctl disable $@
	@fi

.PHONY: usbguard-bin
usbguard-bin:
	@$(call dnf,usbguard)

INSTALL += usbguard
usbguard: ## Install and enable USBGuard device policy daemon
usbguard: /etc/usbguard/rules.conf /etc/polkit-1/rules.d/70-allow-usbguard.rules \
	| usbguard-bin usbguard-selinux usbguard-notifier usbguard-dbus
	@if [ ! -s $< ]; then
	@	sudo install -m 600 -ZD $(DF_FSETC)/usbguard/rules.conf $<
	@fi
	@sudo systemctl enable --now usbguard.service
	@sudo systemctl enable --now usbguard-dbus.service
	@systemctl --user enable --now usbguard-notifier.service

INSTALL += rasdaemon
rasdaemon:
	@$(call dnf,$@)
	@sudo systemctl enable --now $@

INSTALL += jre
jre: java-25-openjdk
	@if [ "$$(readlink -f /etc/alternatives/java 2>/dev/null)" != "$$(readlink -f /usr/lib/jvm/$</bin/java)" ]; then
	@	sudo alternatives --set java /usr/lib/jvm/$</bin/java
	@fi

INSTALL += kse
kse: | jre curl jq
	@if [ -n "$(FORCE)" ] || ! rpm -q kse >/dev/null 2>&1; then
	@	_api="https://api.github.com/repos/kaikramer/keystore-explorer/releases/latest"
	@	_url="$$(curl -fsSL "$${_api}" 2>/dev/null | \
			jq -r '.assets[] | select(.name | endswith(".noarch.rpm")) | .browser_download_url' | head -n 1 || true)"
	@	if [ -z "$${_url}" ]; then
	@		_tag="$$(curl -fsSLI -o /dev/null -w '%{url_effective}' \
				https://github.com/kaikramer/keystore-explorer/releases/latest | sed 's#.*/##')"
	@		_ver="$${_tag#v}"
	@		_url="https://github.com/kaikramer/keystore-explorer/releases/download/$${_tag}/kse-$${_ver}-1.noarch.rpm"
	@	fi
	@	sudo dnf -y install "$${_url}"
	@fi

INSTALL += intellij-idea-community
intellij-idea-community: | snapd
	@sudo snap install $@ --classic

INSTALL += vlc
vlc:
	@$(if $(FORCE), \
		sudo dnf -y install @vlc 'vlc-plugin*', \
		dnf group list --installed --hidden | grep -q '^vlc[[:space:]]' || sudo dnf -y install @vlc 'vlc-plugin*')

INSTALL += syncthing
syncthing: ## Install and enable Syncthing bound to ~/Private
syncthing: $(XDG_CONFIG_HOME)/systemd/user/syncthing.service.d/override.conf
	@$(call dnf,$@)
	@systemctl --user -q enable $@
	@if systemctl --user -q is-active "$(PRIVATE_MOUNT)"; then
	@	systemctl --user start $@
	@fi

.PHONY: dnf-upgrade
dnf-upgrade: dnf-plugins dnf-settings
	@sudo dnf -y upgrade --refresh

# Speed up the initial run by installing all RPM packages in one go
.PHONY: install-all-rpm-packages
install-all-rpm-packages: dnf-upgrade ## Batch-install all configured DNF, plugin, and font packages
	@sudo dnf -y install $(PKG_RPM) $(EXT_DNF) $(PKG_FONT)

# Bulk package and extension installers
INSTALL += $(EXT_DNF)
$(EXT_DNF):
	@$(call dnf,$@)

INSTALL += $(PKG_RPM)
$(PKG_RPM):
	@$(call dnf,$@)

INSTALL += $(PKG_FONT)
$(PKG_FONT):
	@$(call dnf,$@)

INSTALL += $(PKG_SNAP)
$(PKG_SNAP): | snapd
	@sudo snap install $@

INSTALL += $(PKG_FLATPAK)
$(PKG_FLATPAK): | flatpak
	@flatpak install -y --user $@

INSTALL += install-appimage
install-appimage: | $(DOTHOME_BIN)/appimage ## Download and integrate configured AppImage applications
	@for app in $(PKG_APPIMAGE); do
	@	_base="$${app##*/}"
	@	_stem="$${_base%%[-_.]*}"
	@	_installed="$$(find "$(HOME)/.local/bin/appimage" -maxdepth 1 -type f -iname "*$${_stem}*.appimage" 2>/dev/null)"
	@	if [ -n "$(FORCE)" ] || [ -z "$${_installed}" ]; then
	@		$(DOTHOME_BIN)/appimage install --force "$${app}"
	@	fi
	@done

INSTALL += $(EXT_VSCODE)
$(EXT_VSCODE): code
	@snap run $< --force --install-extension '$@'

INSTALL += $(EXT_INTELLIJ)
$(EXT_INTELLIJ): intellij-idea-community | acpi
	@snap run $< installPlugins $@

INSTALL += $(EXT_MICRO)
$(EXT_MICRO): | micro fzf
	@micro -plugin install $(subst micro_,,$@)

########################################################################################################################
#
# Files
#

#
# /etc
#

FILES += /etc/yum.repos.d/google-chrome.repo
/etc/yum.repos.d/google-chrome.repo: | fedora-workstation-repositories

FILES += /etc/yum.repos.d/vivaldi-fedora.repo
/etc/yum.repos.d/vivaldi-fedora.repo: | dnf-plugins
	@sudo dnf config-manager addrepo --overwrite --from-repofile=https://repo.vivaldi.com/stable/vivaldi-fedora.repo

FILES += /etc/yum.repos.d/opera.repo
/etc/yum.repos.d/opera.repo: $(DF_FSETC)/yum.repos.d/opera.repo.template | gettext-envsubst
	@sudo rpm --import https://rpm.opera.com/rpmrepo.key || true
	@sudo install -d $(@D)
	@envsubst '$$TODAY $$USER' < $< | sudo install -m 644 -D /dev/stdin $@

FILES += /etc/yum.repos.d/keybase.repo
/etc/yum.repos.d/keybase.repo: $(DF_FSETC)/yum.repos.d/keybase.repo.template | gettext-envsubst
	@sudo install -d $(@D)
	@envsubst '$$TODAY $$USER' < $< | sudo install -m 644 -D /dev/stdin $@

FILES += /etc/yum.repos.d/rpmfusion-free.repo
/etc/yum.repos.d/rpmfusion-free.repo:
	@$(call dnf,\
		https://mirrors.rpmfusion.org/free/fedora/rpmfusion-free-release-$(FEDORA_VERSION).noarch.rpm)

FILES += /etc/yum.repos.d/rpmfusion-nonfree.repo
/etc/yum.repos.d/rpmfusion-nonfree.repo:
	@$(call dnf,\
		https://mirrors.rpmfusion.org/nonfree/fedora/rpmfusion-nonfree-release-$(FEDORA_VERSION).noarch.rpm)

FILES += /etc/yum.repos.d/fedora-cisco-openh264.repo
/etc/yum.repos.d/fedora-cisco-openh264.repo: | dnf-plugins
	@sudo dnf config-manager setopt fedora-cisco-openh264.enabled=1

FILES += $(COPR_DDCUTIL_REPO)
$(COPR_DDCUTIL_REPO):
	@sudo dnf copr enable -y rockowitz/ddcutil

FILES += /etc/NetworkManager/conf.d/00-randomize-mac.conf
/etc/NetworkManager/conf.d/00-randomize-mac.conf: $(DF_FSETC)/NetworkManager/conf.d/00-randomize-mac.conf.template \
	| gettext-envsubst NetworkManager
	@envsubst '$$TODAY $$USER' < $< | sudo install -m 644 -D /dev/stdin $@
	@sudo systemctl restart NetworkManager

FILES += /etc/systemd/logind.conf.d/power.conf
/etc/systemd/logind.conf.d/power.conf: $(DF_FSETC)/systemd/logind.conf.d/power.conf.template | gettext-envsubst
	@envsubst '$$TODAY $$USER' < $< | sudo install -m 644 -D /dev/stdin $@

FILES += /etc/systemd/resolved.conf.d/dnssec.conf
/etc/systemd/resolved.conf.d/dnssec.conf: $(DF_FSETC)/systemd/resolved.conf.d/dnssec.conf.template | gettext-envsubst
	@envsubst '$$TODAY $$USER' < $< | sudo install -m 644 -D /dev/stdin $@
	@sudo systemctl restart systemd-resolved

# Potential fix for mouse lag (e.g., disabling autosuspend for the Dell Universal Receiver)
FILES += /etc/udev/rules.d/50-usb-power-save.rules
/etc/udev/rules.d/50-usb-power-save.rules: $(DF_FSETC)/udev/rules.d/50-usb-power-save.rules.template | gettext-envsubst
	@envsubst '$$TODAY $$USER' < $< | sudo install -m 644 -D /dev/stdin $@
	@sudo udevadm control --reload-rules && sudo udevadm trigger

FILES += /etc/udev/rules.d/60-streamdeck.rules
/etc/udev/rules.d/60-streamdeck.rules: $(DF_FSETC)/udev/rules.d/60-streamdeck.rules.template | gettext-envsubst
	@envsubst '$$TODAY $$USER' < $< | sudo install -m 644 -D /dev/stdin $@
	@sudo udevadm control --reload-rules && sudo udevadm trigger

FILES += /etc/pki/akmods/certs/public_key.der
/etc/pki/akmods/certs/public_key.der: | akmods mokutil openssl
	@# Safe to run multiple times. It will not recreate existing keys
	@sudo test -f $@ || sudo kmodgenca -a

FILES += $(ROOT_CA_V2_ANCHOR)
$(ROOT_CA_V2_ANCHOR): | curl openssl
	@set -euo pipefail
	@if ! openssl x509 -in "$@" -outform der 2>/dev/null | openssl dgst -sha256 | \
		grep -Fq "$(HOMELAB_ROOT_CA_SHA256)"; then
	@	_tmp="$$(mktemp)"
	@	_cert="$$(mktemp)"
	@	trap 'rm -f "$${_tmp}" "$${_cert}"' EXIT
	@	curl -fsSLk --connect-timeout 5 "$(STEP_CA_URL)/roots.pem" -o "$${_tmp}"
	@	openssl x509 -in "$${_tmp}" -out "$${_cert}"
	@	openssl x509 -in "$${_cert}" -outform der | openssl dgst -sha256 | grep -Fq "$(HOMELAB_ROOT_CA_SHA256)"
	@	sudo install -m 0644 -ZD "$${_cert}" "$@"
	@	sudo update-ca-trust
	@fi

FILES += /etc/polkit-1/rules.d/10-admin-auth-ignore-inhibit.rules
/etc/polkit-1/rules.d/10-admin-auth-ignore-inhibit.rules: \
	$(DF_FSETC)/polkit-1/rules.d/10-admin-auth-ignore-inhibit.rules.template | gettext-envsubst diffutils
	@if ! envsubst '$$TODAY $$USER' < $< | sudo diff -q -I '^// Created by ' - $@ >/dev/null 2>&1; then
	@	envsubst '$$TODAY $$USER' < $< | sudo install -m 644 -D /dev/stdin $@
	@fi

FILES += /etc/polkit-1/rules.d/70-allow-usbguard.rules
/etc/polkit-1/rules.d/70-allow-usbguard.rules: $(DF_FSETC)/polkit-1/rules.d/70-allow-usbguard.rules.template \
	| gettext-envsubst diffutils
	@if ! envsubst '$$TODAY $$USER' < $< | sudo diff -q -I '^// Created by ' - $@ >/dev/null 2>&1; then
	@	envsubst '$$TODAY $$USER' < $< | sudo install -m 644 -D /dev/stdin $@
	@fi

FILES += /etc/udev/rules.d/71-sony-controllers.rules
/etc/udev/rules.d/71-sony-controllers.rules: $(DF_FSETC)/udev/rules.d/71-sony-controllers.rules.template \
	| gettext-envsubst
	@envsubst '$$TODAY $$USER' < $< | sudo install -m 644 -D /dev/stdin $@
	@sudo udevadm control --reload-rules && sudo udevadm trigger

FILES += /etc/udev/rules.d/71-gamesir-controllers.rules
/etc/udev/rules.d/71-gamesir-controllers.rules: $(DF_FSETC)/udev/rules.d/71-gamesir-controllers.rules.template \
	| gettext-envsubst
	@envsubst '$$TODAY $$USER' < $< | sudo install -m 644 -D /dev/stdin $@
	@sudo udevadm control --reload-rules && sudo udevadm trigger

FILES += /etc/NetworkManager/system-connections/wired-home.nmconnection
/etc/NetworkManager/system-connections/wired-home.nmconnection: \
		$(DF_FSETC)/NetworkManager/system-connections/wired-home.nmconnection.template \
		| diffutils
	@_conn="$(basename $(@F))"
	@if sudo cmp -s $< $@ 2>/dev/null; then
	@	echo "No changes in $${_conn}. Skipping..."
	@else
	@	_was_active=false
	@	if nmcli -t -f NAME,STATE connection show --active | grep -q "^$${_conn}:activated"; then
	@		_was_active=true
	@	fi
	@	sudo install -d -m 700 $(@D)
	@	sudo install -m 600 -ZD $< $@
	@	echo "Detected changes in $${_conn}. Applying..."
	@	sudo nmcli connection reload || true
	@	if [ "$${_was_active}" = "true" ]; then
	@		sudo nmcli connection up "$${_conn}" || true
	@	fi
	@fi

FILES += /etc/NetworkManager/system-connections/wifi-home.nmconnection
/etc/NetworkManager/system-connections/wifi-home.nmconnection: export HOME_WIFI_SSID := $(HOME_WIFI_SSID)
/etc/NetworkManager/system-connections/wifi-home.nmconnection: export HOME_WIFI_PASSKEY := $(HOME_WIFI_PASSKEY)
/etc/NetworkManager/system-connections/wifi-home.nmconnection: export HOME_WIFI_CLONED_MAC := $(HOME_WIFI_CLONED_MAC)
/etc/NetworkManager/system-connections/wifi-home.nmconnection: \
		$(DF_FSETC)/NetworkManager/system-connections/wifi-home.nmconnection.template \
		| gettext-envsubst diffutils
	@_conn="$(basename $(@F))"
	@if envsubst '$$HOME_WIFI_SSID $$HOME_WIFI_PASSKEY $$HOME_WIFI_CLONED_MAC' < $< \
	    | sudo cmp -s - $@ 2>/dev/null; then
	@	echo "No changes in $${_conn}. Skipping..."
	@else
	@	_was_active=false
	@	if nmcli -t -f NAME,STATE connection show --active | grep -q "^$${_conn}:activated"; then
	@		_was_active=true
	@	fi
	@	sudo install -d -m 700 $(@D)
	@	envsubst '$$HOME_WIFI_SSID $$HOME_WIFI_PASSKEY $$HOME_WIFI_CLONED_MAC' < $< \
		| sudo install -m 600 -ZD /dev/stdin $@
	@	echo "Detected changes in $${_conn}. Applying..."
	@	sudo nmcli connection reload || true
	@	if [ "$${_was_active}" = "true" ]; then
	@		sudo nmcli connection up "$${_conn}" || true
	@	fi
	@fi

FILES += /etc/firewalld/zones/home-trusted.xml
/etc/firewalld/zones/home-trusted.xml: $(DF_FSETC)/firewalld/zones/home-trusted.xml | diffutils
	@if sudo cmp -s $< $@ 2>/dev/null; then
	@	echo "No changes in $(@F). Skipping..."
	@else
	@	sudo install -d -m 750 $(@D)
	@	sudo install -m 644 -ZD $< $@
	@	echo "Detected changes in $(@F). Applying..."
	@	sudo firewall-cmd --reload
	@fi

$(DF_FSETC)/usbguard/rules.conf fsroot/etc/usbguard/rules.conf:
	@if [ ! -s "$@" ] || [ -n "$(filter $(abspath $@),$(abspath $(MAKECMDGOALS)))" ]; then
	@	if [ ! -s /etc/usbguard/rules.conf ]; then
	@		$(call log,$(ERR),"[USBGUARD] /etc/usbguard/rules.conf is missing or empty; aborting.")
	@		exit 1
	@	fi
	@	install -d -m 0755 "$(@D)"
	@	sudo install -p -m 0600 -o "$(USER)" -g "$(USER)" /etc/usbguard/rules.conf "$@"
	@fi

FILES += /etc/usbguard/rules.conf
/etc/usbguard/rules.conf: $(DF_FSETC)/usbguard/rules.conf | usbguard-bin diffutils
	@if sudo cmp -s $< $@ 2>/dev/null; then
	@	echo "No changes in usbguard/$(@F). Skipping..."
	@else
	@	sudo install -d -m 755 $(@D)
	@	sudo install -m 600 -ZD $< $@
	@	echo "Detected changes in usbguard/$(@F). Applying..."
	@	if systemctl -q is-active usbguard.service; then
	@		sudo systemctl restart usbguard.service
	@	fi
	@fi

FILES += /etc/dracut.conf.d/99-space-savings.conf
/etc/dracut.conf.d/99-space-savings.conf: $(DF_FSETC)/dracut.conf.d/99-space-savings.conf | dracut-squash
	@if ! sudo cmp -s $< $@; then
	@	echo "Updating dracut configuration..."
	@	sudo install -d -m 755 $(@D)
	@	sudo install -m 644 -ZD $< $@
	@	echo "Rebuilding initramfs for the active kernel (this takes a minute)..."
	@	sudo dracut --force
	@else
	@	echo "Dracut configuration is already up to date."
	@fi

#
# /home
#

FILES += $(HOME)/.bashrc
$(HOME)/.bashrc: $(DF_FSHOME)/.bashrc
	@install -d $(@D)
	@ln -svnf $< $@

FILES += $(HOME)/.bash_profile
$(HOME)/.bash_profile: $(DF_FSHOME)/.bash_profile
	@install -d $(@D)
	@ln -svnf $< $@

FILES += $(HOME)/.bash_logout
$(HOME)/.bash_logout: $(DF_FSHOME)/.bash_logout
	@install -d $(@D)
	@ln -svnf $< $@

FILES += $(BASHRCD)/bashrc-git
$(BASHRCD)/bashrc-git: $(DF_FSHOME)/.bashrc.d/bashrc-git
	@install -d $(@D)
	@ln -svnf $< $@

FILES += $(BASHRCD)/bashrc-base
$(BASHRCD)/bashrc-base: $(DF_FSHOME)/.bashrc.d/bashrc-base
	@install -d $(@D)
	@ln -svnf $< $@

FILES += $(BASHRCD)/bashrc-xdg
$(BASHRCD)/bashrc-xdg: $(DF_FSHOME)/.bashrc.d/bashrc-xdg
	@install -d $(@D)
	@ln -svnf $< $@

FILES += $(BASHRCD)/bashrc-dev
$(BASHRCD)/bashrc-dev: $(DF_FSHOME)/.bashrc.d/bashrc-dev
	@install -d $(@D)
	@ln -svnf $< $@

FILES += $(BASHRCD)/bashrc-pass
$(BASHRCD)/bashrc-pass: $(DF_FSHOME)/.bashrc.d/bashrc-pass
	@install -d $(@D)
	@ln -svnf $< $@

FILES += $(BASHRCD)/bashrc-steam
$(BASHRCD)/bashrc-steam: $(DF_FSHOME)/.bashrc.d/bashrc-steam
	@install -d $(@D)
	@ln -svnf $< $@

FILES += $(HOME)/.face.icon
$(HOME)/.face.icon: $(DF_FSHOME)/.face.icon
	@ln -svnf $< $@

FILES += $(HOME)/.editorconfig
$(HOME)/.editorconfig : $(DF_FSHOME)/.editorconfig
	@ln -svfn $< $@

FILES += $(HOME)/.passgenrc
$(HOME)/.passgenrc : $(DF_FSHOME)/.passgenrc | pass
	@ln -svfn $< $@

FILES += $(XDG_CONFIG_HOME)/git/config
$(XDG_CONFIG_HOME)/git/config: $(DF_FSHOME)/.config/git/config | git git-lfs git-credential-libsecret \
		git-split-diffs bat perl-Image-ExifTool jq
	@install -d $(@D)
	@ln -svfn $< $@

FILES += $(DOTHOME_BIN)/dell-kvm-switch-input
$(DOTHOME_BIN)/dell-kvm-switch-input: $(DF_FSHOME)/.home/bin/dell-kvm-switch-input | ddcutil
	@install -d $(@D)
	@ln -svfn $< $@
	@chmod +x $<

FILES_BACKUP_CONF := $(shell find $(DF_BACKUP_CONF) -type f -print)
BACKUP_CONF_FILES := $(patsubst $(DF_BACKUP_CONF)/%,$(BACKUP_CONF)/%,$(FILES_BACKUP_CONF))
FILES += $(BACKUP_CONF_FILES)
$(BACKUP_CONF_FILES): $(BACKUP_CONF)/%: $(DF_BACKUP_CONF)/%
	@install -d $(@D)
	@ln -svfn $< $@

FILES += $(DOTHOME_BIN)/restic-backup
$(DOTHOME_BIN)/restic-backup: $(DF_FSHOME)/.home/bin/restic-backup | restic jq mosquitto curl libnotify libsecret \
	gettext-envsubst $(BACKUP_CONF_FILES)
	@install -d $(@D)
	@ln -svfn $< $@
	@chmod +x $<

FILES += $(DOTHOME_BIN)/restic-stats
$(DOTHOME_BIN)/restic-stats: $(DF_FSHOME)/.home/bin/restic-stats | restic jq curl mosquitto libsecret \
	$(BACKUP_CONF_FILES)
	@install -d $(@D)
	@ln -svfn $< $@
	@chmod +x $<

FILES += $(DOTHOME_BIN)/restic-check
$(DOTHOME_BIN)/restic-check: $(DF_FSHOME)/.home/bin/restic-check | restic jq mosquitto libsecret \
	$(BACKUP_CONF_FILES)
	@install -d $(@D)
	@ln -svfn $< $@
	@chmod +x $<

FILES += $(DOTHOME_BIN)/sync-mqtt-env-primary
$(DOTHOME_BIN)/sync-mqtt-env-primary: $(DF_FSHOME)/.home/bin/sync-mqtt-env-primary | libsecret pass
	@install -d $(@D)
	@ln -svfn $< $@
	@chmod +x $<

FILES += $(DOTHOME_BIN)/sync-nebula-creds
$(DOTHOME_BIN)/sync-nebula-creds: $(DF_FSHOME)/.home/bin/sync-nebula-creds | libsecret pass
	@install -d $(@D)
	@ln -svfn $< $@
	@chmod +x $<

FILES += $(DOTHOME_BIN)/sync-restic-env-cloud
$(DOTHOME_BIN)/sync-restic-env-cloud: $(DF_FSHOME)/.home/bin/sync-restic-env-cloud | libsecret pass
	@install -d $(@D)
	@ln -svfn $< $@
	@chmod +x $<

FILES += $(DOTHOME_BIN)/sync-restic-env-local
$(DOTHOME_BIN)/sync-restic-env-local: $(DF_FSHOME)/.home/bin/sync-restic-env-local | libsecret pass
	@install -d $(@D)
	@ln -svfn $< $@
	@chmod +x $<

FILES += $(DOTHOME_BIN)/sync-to-private
$(DOTHOME_BIN)/sync-to-private: $(DF_FSHOME)/.home/bin/sync-to-private | coreutils
	@install -d $(@D)
	@ln -svfn $< $@
	@chmod +x $<

FILES += $(XDG_DATA_HOME)/bash-completion/completions/appimage-completion.bash
$(XDG_DATA_HOME)/bash-completion/completions/appimage-completion.bash: $(DF_FSHOME)/.local/share/bash-completion/completions/appimage-completion.bash
	@install -d $(@D)
	@ln -svfn $< $@
	@chmod +x $<

FILES += $(DOTHOME_BIN)/appimage
$(DOTHOME_BIN)/appimage: $(DF_FSHOME)/.home/bin/appimage | $(XDG_DATA_HOME)/bash-completion/completions/appimage-completion.bash fuse fuse-libs
	@install -d $(@D)
	@ln -svfn $< $@
	@chmod +x $<

FILES += $(XDG_CONFIG_HOME)/gtk-3.0/settings.ini
$(XDG_CONFIG_HOME)/gtk-3.0/settings.ini: $(DF_FSHOME)/.config/gtk-3.0/settings.ini
	@install -d $(@D)
	@ln -svfn $< $@

FILES += $(XDG_CONFIG_HOME)/gtk-3.0/gtk.css
$(XDG_CONFIG_HOME)/gtk-3.0/gtk.css: $(DF_FSHOME)/.config/gtk-3.0/gtk.css
	@install -d $(@D)
	@ln -svfn $< $@

FILES += $(XDG_CONFIG_HOME)/gtk-3.0/bookmarks
$(XDG_CONFIG_HOME)/gtk-3.0/bookmarks: $(DF_FSHOME)/.config/gtk-3.0/bookmarks
	@install -d $(@D)
	@ln -svfn $< $@

FILES += $(XDG_CONFIG_HOME)/gtk-4.0/settings.ini
$(XDG_CONFIG_HOME)/gtk-4.0/settings.ini: $(DF_FSHOME)/.config/gtk-4.0/settings.ini
	@install -d $(@D)
	@ln -svfn $< $@

FILES += $(XDG_CONFIG_HOME)/gtk-4.0/gtk.css
$(XDG_CONFIG_HOME)/gtk-4.0/gtk.css: $(DF_FSHOME)/.config/gtk-4.0/gtk.css
	@install -d $(@D)
	@ln -svfn $< $@

FILES += $(XDG_CONFIG_HOME)/user-dirs.dirs
$(XDG_CONFIG_HOME)/user-dirs.dirs: $(DF_FSHOME)/.config/user-dirs.dirs | xdg-user-dirs
	@install -d $(@D)
	@ln -svnf $< $@
	@LC_ALL=C.UTF-8 xdg-user-dirs-update

FILES += $(XDG_CONFIG_HOME)/micro/bindings.json
$(XDG_CONFIG_HOME)/micro/bindings.json: $(DF_FSHOME)/.config/micro/bindings.json | micro
	@install -d $(@D)
	@ln -svfn $< $@

FILES += $(XDG_CONFIG_HOME)/micro/settings.json
$(XDG_CONFIG_HOME)/micro/settings.json: $(DF_FSHOME)/.config/micro/settings.json | micro
	@install -d $(@D)
	@ln -svfn $< $@

FILES += $(XDG_CONFIG_HOME)/mc/ini
$(XDG_CONFIG_HOME)/mc/ini: $(DF_FSHOME)/.config/mc/ini | mc
	@install -d $(@D)
	@ln -svfn $< $@

FILES_VIVALDI := $(shell find $(DF_VIVALDI_CONF) -type f -print)
VIVALDI_CONF_FILES := $(patsubst $(DF_VIVALDI_CONF)/%,$(VIVALDI_CONF)/%,$(FILES_VIVALDI))
FILES += $(VIVALDI_CONF_FILES)
$(VIVALDI_CONF_FILES): $(VIVALDI_CONF)/%: $(DF_VIVALDI_CONF)/%
	@install -d $(@D)
	@ln -svfn $< $@

FILES += $(XDG_CONFIG_HOME)/Code/User/settings.json
$(XDG_CONFIG_HOME)/Code/User/settings.json: $(DF_FSHOME)/.config/Code/User/settings.json
	@install -d $(@D)
	@ln -svfn $< $@

FILES += $(XDG_CONFIG_HOME)/glow/glow.yml
$(XDG_CONFIG_HOME)/glow/glow.yml: $(DF_FSHOME)/.config/glow/glow.yml | glow
	@install -d $(@D)
	@ln -svfn $< $@

FILES += $(XDG_CONFIG_HOME)/wget/wgetrc
$(XDG_CONFIG_HOME)/wget/wgetrc: $(DF_FSHOME)/.config/wget/wgetrc.template | wget $(BASHRCD)/bashrc-xdg gettext-envsubst
	@install -d $(@D)
	@install -d $(XDG_CACHE_HOME)/wget
	@envsubst '$$TODAY $$USER $$XDG_CACHE_HOME' < $< | install -m 644 -D /dev/stdin $@

FILES += $(PASS_HOME)/.gpg-id
$(PASS_HOME)/.gpg-id: | pass
	@install -d $(@D)
	@if [ ! -s $@ ]; then pass init 8D49EF72; fi

FILES += $(PASS_HOME)/.gitattributes
$(PASS_HOME)/.gitattributes: | pass git
	@install -d $(@D)
	@if [ ! -d $(PASS_HOME)/.git ]; then pass git init; fi
	@pass git config log.showsignature false

FILES += $(PASS_HOME)/.gitignore
$(PASS_HOME)/.gitignore: $(DF_FSHOME)/.password-store/.gitignore | pass
	@if [ ! -f $@ ]; then install -m 600 -D $< $@; fi

FILES += $(PASS_HOME)/.browserpass.json
$(PASS_HOME)/.browserpass.json: $(DF_FSHOME)/.password-store/.browserpass.json | pass
	@install -d $(@D)
	@ln -svfn $< $@

FILES += $(PASS_EXT)/symlink.bash
$(PASS_EXT)/symlink.bash: | git pass
	@$(call clone,pass-symlink.git)
	@install -d $(@D)
	@ln -svfn $(DOTHOME_OPT)/pass-symlink.git/src/symlink.bash $@

FILES += $(PASS_EXT)/age.bash
$(PASS_EXT)/age.bash: | git pass
	@$(call clone,pass-age.git)
	@install -d $(@D)
	@ln -svfn $(DOTHOME_OPT)/pass-age.git/age.bash $@

FILES += $(PASS_EXT)/file.bash
$(PASS_EXT)/file.bash: | git pass
	@$(call clone,pass-file.git)
	@install -d $(@D)
	@ln -svfn $(DOTHOME_OPT)/pass-file.git/file.bash $@

FILES_NERD_FONTS := $(XDG_DATA_HOME)/fonts/NerdFonts/JetBrainsMonoNerdFont-Regular.ttf
FILES_NERD_FONTS += $(XDG_DATA_HOME)/fonts/NerdFonts/FiraCodeNerdFont-Regular.ttf
FILES += $(FILES_NERD_FONTS)
$(FILES_NERD_FONTS) &: | curl bsdtar
	@install -d $(XDG_DATA_HOME)/fonts/NerdFonts
	@curl -fsSL "https://github.com/ryanoasis/nerd-fonts/releases/latest/download/JetBrainsMono.zip" | \
		bsdtar -xv -f - -C $(XDG_DATA_HOME)/fonts/NerdFonts
	@curl -fsSL "https://github.com/ryanoasis/nerd-fonts/releases/latest/download/FiraCode.zip" | \
		bsdtar -xv -f - -C $(XDG_DATA_HOME)/fonts/NerdFonts
	@fc-cache -fv

FILES += $(PASS_EXT)/ln.bash
FILES += $(XDG_DATA_HOME)/bash-completion/completions/pass-ln
$(PASS_EXT)/ln.bash $(XDG_DATA_HOME)/bash-completion/completions/pass-ln &: | git pass
	@$(call clone,pass-ln.git)
	@install -d $(PASS_EXT) $(XDG_DATA_HOME)/bash-completion/completions
	@ln -svfn $(DOTHOME_OPT)/pass-ln.git/pass-ln.bash $(PASS_EXT)/ln.bash
	@ln -svfn $(DOTHOME_OPT)/pass-ln.git/pass-ln.bash.completion $(XDG_DATA_HOME)/bash-completion/completions/pass-ln

FILES += $(PASS_EXT)/update.bash
FILES += $(XDG_DATA_HOME)/bash-completion/completions/pass-update
$(PASS_EXT)/update.bash $(XDG_DATA_HOME)/bash-completion/completions/pass-update &: | git pass
	@$(call clone,pass-update.git)
	@install -d $(PASS_EXT) $(XDG_DATA_HOME)/bash-completion/completions
	@ln -svfn $(DOTHOME_OPT)/pass-update.git/update.bash $(PASS_EXT)/update.bash
	@ln -svfn $(DOTHOME_OPT)/pass-update.git/share/bash-completion/completions/pass-update \
		$(XDG_DATA_HOME)/bash-completion/completions/pass-update

FILES += $(PASS_EXT)/tessen.bash
FILES += $(XDG_DATA_HOME)/bash-completion/completions/pass-tessen
$(PASS_EXT)/tessen.bash $(XDG_DATA_HOME)/bash-completion/completions/pass-tessen &: | git pass
	@$(call clone,pass-tessen.git)
	@install -d $(PASS_EXT) $(XDG_DATA_HOME)/bash-completion/completions
	@ln -svfn $(DOTHOME_OPT)/pass-tessen.git/tessen.bash $(PASS_EXT)/tessen.bash
	@ln -svfn $(DOTHOME_OPT)/pass-tessen.git/completion/pass-tessen.bash-completion \
		$(XDG_DATA_HOME)/bash-completion/completions/pass-tessen

FILES += $(PASS_EXT)/meta.bash
FILES += $(XDG_DATA_HOME)/bash-completion/completions/pass-meta
$(PASS_EXT)/meta.bash $(XDG_DATA_HOME)/bash-completion/completions/pass-meta &: | git pass
	@$(call clone,pass-extension-meta.git)
	@install -d $(PASS_EXT) $(XDG_DATA_HOME)/bash-completion/completions
	@ln -svfn $(DOTHOME_OPT)/pass-extension-meta.git/src/meta.bash $(PASS_EXT)/meta.bash
	@ln -svfn $(DOTHOME_OPT)/pass-extension-meta.git/completion/pass-meta.bash.completion \
		$(XDG_DATA_HOME)/bash-completion/completions/pass-meta

OBSIDIAN_BUNDLE_DIR ?= $(XDG_DOWNLOAD_DIR)/obsidian
OBSIDIAN_BUNDLES := $(OBSIDIAN_BUNDLE_DIR)/obsidian-app.flatpak
OBSIDIAN_BUNDLES += $(OBSIDIAN_BUNDLE_DIR)/freedesktop-platform-22.08.flatpak
$(OBSIDIAN_BUNDLES) &:
	@if [ ! -d "$(XDG_DOWNLOAD_DIR)" ]; then
	@	$(call log,$(WARN),"[BACKUP  ] Obsidian Flatpak: $(XDG_DOWNLOAD_DIR) unavailable; skipping bundle export.")
	@elif ! flatpak info --system md.obsidian.Obsidian >/dev/null 2>&1; then
	@	$(call log,$(WARN),"[BACKUP  ] Obsidian Flatpak: System app not installed; skipping bundle export.")
	@else
	@	$(call log,$(INFO),"[BACKUP  ] Obsidian Flatpak: Exporting offline bundles...")
	@	install -d -m 0700 "$(OBSIDIAN_BUNDLE_DIR)"
	@	flatpak build-bundle /var/lib/flatpak/repo "$(OBSIDIAN_BUNDLE_DIR)/obsidian-app.flatpak" \
			md.obsidian.Obsidian stable
	@	flatpak build-bundle --runtime /var/lib/flatpak/repo \
			"$(OBSIDIAN_BUNDLE_DIR)/freedesktop-platform-22.08.flatpak" org.freedesktop.Platform 22.08
	@	for _ext in "GL.default:22.08:freedesktop-gl-22.08" \
			"GL.default:22.08-extra:freedesktop-gl-22.08-extra" \
			"VAAPI.Intel:22.08:freedesktop-vaapi-22.08" \
			"openh264:2.2.0:freedesktop-openh264-2.2.0"; do
	@		IFS=: read -r _id _br _out <<< "$${_ext}"
	@		if flatpak info --system --runtime "org.freedesktop.Platform.$${_id}//$${_br}" >/dev/null 2>&1; then
	@			flatpak build-bundle --runtime /var/lib/flatpak/repo \
					"$(OBSIDIAN_BUNDLE_DIR)/$${_out}.flatpak" "org.freedesktop.Platform.$${_id}" "$${_br}"
	@		fi
	@	done
	@	$(call log,$(INFO),"[BACKUP  ] Obsidian Flatpak: Complete")
	@fi

FILES += $(XDG_DATA_HOME)/python/history
$(XDG_DATA_HOME)/python/history: $(BASHRCD)/bashrc-xdg
	@install -d $(@D)
	@touch $@

FILES += $(XDG_STATE_HOME)/bash/history
$(XDG_STATE_HOME)/bash/history: $(BASHRCD)/bashrc-xdg
	@install -d $(@D)
	@touch $@

FILES += $(XDG_CONFIG_HOME)/systemd/user/restic-backup@.service
$(XDG_CONFIG_HOME)/systemd/user/restic-backup@.service: \
	$(DF_FSHOME)/.config/systemd/user/restic-backup@.service.template \
	| $(XDG_CONFIG_HOME)/systemd/user/network-check.service \
	$(DOTHOME_BIN)/restic-backup \
	gettext-envsubst
	@WORKDIR=$(DF_ROOT) envsubst '$$TODAY $$USER $$WORKDIR' < $< | install -m 644 -D /dev/stdin $@
	@systemd-analyze verify $@
	@systemctl --user daemon-reload

FILES += $(XDG_CONFIG_HOME)/systemd/user/restic-stats@.service
$(XDG_CONFIG_HOME)/systemd/user/restic-stats@.service: \
	$(DF_FSHOME)/.config/systemd/user/restic-stats@.service.template \
	| $(XDG_CONFIG_HOME)/systemd/user/network-check.service \
	$(XDG_CONFIG_HOME)/systemd/user/restic-backup@.service \
	$(DOTHOME_BIN)/restic-stats \
	gettext-envsubst
	@WORKDIR=$(DF_ROOT) envsubst '$$TODAY $$USER $$WORKDIR' < $< | install -m 644 -D /dev/stdin $@
	@systemd-analyze verify $@
	@systemctl --user daemon-reload

FILES += $(XDG_CONFIG_HOME)/systemd/user/restic-check@.service
$(XDG_CONFIG_HOME)/systemd/user/restic-check@.service: \
	$(DF_FSHOME)/.config/systemd/user/restic-check@.service.template \
	| $(XDG_CONFIG_HOME)/systemd/user/network-check.service \
	$(DOTHOME_BIN)/restic-check \
	gettext-envsubst
	@WORKDIR=$(DF_ROOT) envsubst '$$TODAY $$USER $$WORKDIR' < $< | install -m 644 -D /dev/stdin $@
	@systemd-analyze verify $@
	@systemctl --user daemon-reload

FILES += $(XDG_CONFIG_HOME)/systemd/user/restic-backup-daily@.timer
$(XDG_CONFIG_HOME)/systemd/user/restic-backup-daily@.timer: \
	$(DF_FSHOME)/.config/systemd/user/restic-backup-daily@.timer.template \
	| $(XDG_CONFIG_HOME)/systemd/user/network-check.service \
	$(XDG_CONFIG_HOME)/systemd/user/restic-backup@.service \
	gettext-envsubst
	@envsubst '$$TODAY $$USER' < $< | install -m 644 -D /dev/stdin $@
	@systemd-analyze verify $@
	@systemctl --user daemon-reload

FILES += $(XDG_CONFIG_HOME)/systemd/user/restic-backup-monthly@.timer
$(XDG_CONFIG_HOME)/systemd/user/restic-backup-monthly@.timer: \
	$(DF_FSHOME)/.config/systemd/user/restic-backup-monthly@.timer.template \
	| $(XDG_CONFIG_HOME)/systemd/user/network-check.service \
	$(XDG_CONFIG_HOME)/systemd/user/restic-backup@.service \
	gettext-envsubst
	@envsubst '$$TODAY $$USER' < $< | install -m 644 -D /dev/stdin $@
	@systemd-analyze verify $@
	@systemctl --user daemon-reload

FILES += $(XDG_CONFIG_HOME)/systemd/user/restic-check-monthly@.timer
$(XDG_CONFIG_HOME)/systemd/user/restic-check-monthly@.timer: \
	$(DF_FSHOME)/.config/systemd/user/restic-check-monthly@.timer.template \
	| $(XDG_CONFIG_HOME)/systemd/user/network-check.service \
	$(DOTHOME_BIN)/restic-check \
	gettext-envsubst
	@envsubst '$$TODAY $$USER' < $< | install -m 644 -D /dev/stdin $@
	@systemd-analyze verify $@
	@systemctl --user daemon-reload

FILES += $(XDG_CONFIG_HOME)/systemd/user/network-online.service
$(XDG_CONFIG_HOME)/systemd/user/network-online.service: $(DF_FSHOME)/.config/systemd/user/network-online.service.template \
	| NetworkManager \
	gettext-envsubst
	@envsubst '$$TODAY $$USER' < $< | install -m 644 -D /dev/stdin $@
	@systemd-analyze verify $@
	@systemctl --user daemon-reload
	@systemctl --user enable --now $(@F)

FILES += $(XDG_CONFIG_HOME)/systemd/user/network-online.target
$(XDG_CONFIG_HOME)/systemd/user/network-online.target: $(DF_FSHOME)/.config/systemd/user/network-online.target.template \
	| $(XDG_CONFIG_HOME)/systemd/user/network-online.service \
	NetworkManager \
	gettext-envsubst
	@envsubst '$$TODAY $$USER' < $< | install -m 644 -D /dev/stdin $@
	@systemd-analyze verify $@
	@systemctl --user daemon-reload

FILES += $(XDG_CONFIG_HOME)/systemd/user/network-check.service
$(XDG_CONFIG_HOME)/systemd/user/network-check.service: $(DF_FSHOME)/.config/systemd/user/network-check.service.template \
	| $(XDG_CONFIG_HOME)/systemd/user/network-online.target \
	NetworkManager \
	gettext-envsubst
	@BACKUP_HOST='$(BACKUP_HOST)' envsubst '$$TODAY $$USER $$BACKUP_HOST' < $< | install -m 644 -D /dev/stdin $@
	@systemd-analyze verify $@
	@systemctl --user daemon-reload
	@systemctl --user enable --now $(@F)

FILES += $(NVM_DIR)/nvm.sh
$(NVM_DIR)/nvm.sh: | curl
	@install -d $(NVM_DIR)
	@PROFILE=/dev/null bash -c 'curl -fsSL https://raw.githubusercontent.com/nvm-sh/nvm/v0.40.1/install.sh | bash'

FILES += $(XDG_CONFIG_HOME)/systemd/user/syncthing.service.d/override.conf
$(XDG_CONFIG_HOME)/systemd/user/syncthing.service.d/override.conf: \
	$(DF_FSHOME)/.config/systemd/user/syncthing.service.d/override.conf.template \
	| gettext-envsubst
	@PRIVATE_MOUNT='$(PRIVATE_MOUNT)' envsubst '$$TODAY $$USER $$PRIVATE_MOUNT' < $< | install -m 644 -D /dev/stdin $@
	@systemctl --user daemon-reload
	@if systemctl --user -q is-enabled syncthing.service 2>/dev/null; then
	@	systemctl --user -q reenable syncthing.service
	@fi

#
# /usr
#

FILES += /usr/local/bin/pass-gen
/usr/local/bin/pass-gen: | git pass $(DF_FSHOME)/.passgenrc
	@$(call clone,pass-gen.git)
	@sudo make -C $(DOTHOME_OPT)/pass-gen.git install

########################################################################################################################
#
# Patches
#

# Set correct timezone and enable date/time synchronization
PATCH += patch-time-sync
patch-time-sync:
	@timedatectl set-timezone 'America/New_York'
	@timedatectl set-ntp true

# Ensure the system is configured to maintain the RTC in Universal Time (UTC).
PATCH += patch-local-rtc
patch-local-rtc:
	@if [ "$$(timedatectl show -p LocalRTC --value)" == "yes" ]; then timedatectl set-local-rtc 0 --adjust-system-clock; fi

########################################################################################################################
#
# Setup
#

##@ Provisioning

SETUP += setup-ecryptfs
setup-ecryptfs: ecryptfs-utils authselect ## Set up encrypted ~/Private storage via eCryptfs
	@ecryptfs-setup-private

SETUP += setup-auth-keys
setup-auth-keys: pam-u2f pamu2fcfg authselect ## Configure PAM U2F hardware authentication key permissions
	@# TODO: add implementation
	@# Fix for the journal warning:
	@# "Permissions 0664 for '/home/user/.config/Yubico/u2f_keys' are too open. Please change the file mode bits to
	@# 0644 or more restrictive. This may become an error in the future!"
	@if [ -f "$(HOME)/.config/Yubico/u2f_keys" ]; then
	@	chmod 0644 "$(HOME)/.config/Yubico/u2f_keys"
	@fi

SETUP += setup-mok-keys
setup-mok-keys: /etc/pki/akmods/certs/public_key.der ## Enroll akmods Secure Boot MOK signing certificate
	@if [[ "$$(sudo mokutil --test-key $< 2>&1)" =~ "is not enrolled" ]]; then
	@	sudo mokutil --import $<
	@	sudo mokutil --list-new
	@	sudo akmods --force
	@	$(call log,$(WARN),"Warning: You must restart ASAP to run MOK manager")
	@fi

# Initial setup to detect which sensors can be reported
SETUP += setup-lm-sensors
setup-lm-sensors: /etc/sysconfig/lm_sensors ## Detect hardware temperature and fan sensors

/etc/sysconfig/lm_sensors: | lm_sensors
	@sudo sensors-detect

########################################################################################################################
#
# Backups
#

##@ Maintenance

BACKUP += backup-obsidian
backup-obsidian: $(OBSIDIAN_BUNDLES) ## Export offline Flatpak bundles for locked Obsidian release

define restic-backup-rule-set
# Target called by a systemd service to execute a backup using the specific backup configuration and restic environment
.PHONY: backup-restic-$(1)-$(2)-no-deps
backup-restic-$(1)-$(2)-no-deps:
	@$(DOTHOME_BIN)/restic-backup --conf-file "$(DOTHOME_BACKUP)/.conf.backup.$(1)" --env-file "$(DOTHOME_BACKUP)/.env.restic.$(2)"

# Target called by a systemd service to generate a stats report for the specific restic environment
.PHONY: stats-restic-$(1)-$(2)-no-deps
stats-restic-$(1)-$(2)-no-deps:
	@$(DOTHOME_BIN)/restic-stats --backup-conf-name "$(1)" --env-file "$(DOTHOME_BACKUP)/.env.restic.$(2)"

BACKUP += backup-$(1)-$(2)
backup-$(1)-$(2): $(DOTHOME_BACKUP)/.conf.backup.$(1) $(DOTHOME_BACKUP)/.env.restic.$(2) \
	$(DOTHOME_BIN)/restic-backup $(DOTHOME_BIN)/restic-stats backup-restic-$(1)-$(2)-no-deps
	@$(DOTHOME_BIN)/restic-stats --backup-conf-name "$(1)" --env-file "$(DOTHOME_BACKUP)/.env.restic.$(2)"
endef

# Generate dynamic backup rules for every pair of backup config and environment (e.g. <conf>-<env>)
$(foreach config, $(CONF_BACKUP),\
 	$(foreach env, $(ENV_BACKUP),\
 		$(eval $(call restic-backup-rule-set,$(config),$(env)))))

define restic-check-rule-set
# Target called by a systemd service to generate state report for the specific environment
.PHONY: check-restic-$(1)-no-deps
check-restic-$(1)-no-deps:
	@$(DOTHOME_BIN)/restic-check --env-file "$(DOTHOME_BACKUP)/.env.restic.$(1)"

.PHONY: check-restic-$(1)
check-restic-$(1): $(DOTHOME_BIN)/restic-check check-restic-$(1)-no-deps
endef

# Generate dynamic check rules for each restic environment
$(foreach env, $(ENV_BACKUP),\
	$(eval $(call restic-check-rule-set,$(env))))

BACKUP += backup-pass
backup-pass: git pass pass-extensions ## Push local password-store Git repository to origin
	@pass git push -u origin master

########################################################################################################################
#
# Updates
#

##@ Maintenance

.PHONY: do-update-dnf
do-update-dnf: check-release-eol
	@$(call log,$(INFO),"[UPDATE  ] System Packages (DNF): Running...")
	@sudo dnf update --refresh

UPDATE += update-dnf
update-dnf: do-update-dnf check-dnf-needs-restarting ## Upgrade DNF system packages and check required restarts

UPDATE += update-check-rpmconf
update-check-rpmconf: | update-dnf ## Warn when unmerged .rpmnew/.rpmsave config files exist
	@if ! sudo rpmconf -at >/dev/null 2>&1; then
	@	$(call log,$(WARN),"[UPDATE  ] RPM Configs: Unmerged files found. Use 'make check-rpmconf' to review.")
	@fi

UPDATE += update-flatpak
update-flatpak: ## Update system and user Flatpak applications
	@$(call log,$(INFO),"[UPDATE  ] Flatpak Apps: Running...")
	@sudo flatpak --system update -y --noninteractive
	@flatpak --user update -y --noninteractive
	@$(call log,$(INFO),"[UPDATE  ] Flatpak Apps: Complete")

UPDATE += update-snap
update-snap: ## Refresh installed Snap packages
	@$(call log,$(INFO),"[UPDATE  ] Snap Apps: Running...")
	@if sudo snap refresh; then
	@	$(call log,$(INFO),"[UPDATE  ] Snap Apps: Complete")
	@else
	@	$(call log,$(ERR),"[UPDATE  ] Snap Apps: Failed")
	@fi

UPDATE += update-appimage
update-appimage: $(DOTHOME_BIN)/appimage ## Update all installed AppImage applications
	@$(call log,$(INFO),"[UPDATE  ] AppImages: Running...")
	@if $< update-all; then
	@	$(call log,$(INFO),"[UPDATE  ] AppImages: Complete")
	@else
	@	$(call log,$(ERR),"[UPDATE  ] AppImages: Failed")
	@fi

UPDATE += update-micro-plugins
update-micro-plugins: ## Update installed micro editor plugins
	@$(call log,$(INFO),"[UPDATE  ] Micro Plugins: Running...")
	@$(foreach plugin,$(EXT_MICRO),micro -plugin update $(subst micro_,,$(plugin));)$(NEWLINE)
	@$(call log,$(INFO),"[UPDATE  ] Micro Plugins: Complete")

UPDATE += update-browserpass
update-browserpass: browserpass-bin ## Rebuild and update Browserpass native binary

UPDATE += update-firmware
update-firmware: ## Refresh LVFS metadata and apply fwupd firmware updates
	@$(call log,$(INFO),"[UPDATE  ] Firmware: Running...")
	@fwupdmgr get-updates --force || true
	@fwupdmgr update || true
	@$(call log,$(INFO),"[UPDATE  ] Firmware: Complete")

########################################################################################################################
#
# Cleaning
#

##@ Maintenance

CLEAN += clean-dnf
clean-dnf: ## Clear cached DNF metadata and packages
	@sudo dnf clean all

CLEAN += clean-packages
clean-packages: ## Autoremove unused dependencies and retired Fedora packages
	@sudo dnf -y autoremove
	-@sudo remove-retired-packages

CLEAN += clean-journal
clean-journal: ## Rotate systemd journals and vacuum logs to 500M
	@sudo journalctl --rotate
	@sudo journalctl --vacuum-size=500M

CLEAN += clean-docker
clean-docker: ## Prune unused Podman containers, networks, and images
	@$(DOCKER_CMD) system prune -f

CLEAN += clean-flatpak
clean-flatpak: ## Remove unused system and user Flatpak runtimes
	@sudo flatpak --system uninstall -y --unused
	@flatpak --user uninstall -y --unused

CLEAN += clean-snap
clean-snap: ## Remove disabled old Snap package revisions
	@LANG=C snap list --all | awk '/disabled/{print $$1" --revision "$$3}' | xargs -rn3 sudo snap remove || true

CLEAN += clean-browserpass
clean-browserpass: ## Clean Browserpass build artifacts
	@if [ -d "$(DOTHOME_OPT)/browserpass-native.git" ]; then
	@	make -C "$(DOTHOME_OPT)/browserpass-native.git" clean
	@fi

########################################################################################################################
#
# Verification
#

##@ Verification

# Ordered by priority: Security -> Hardware -> System -> Packages

# Security and OS

CHECK += check-release-eol
check-release-eol: /etc/os-release ## Check whether current Fedora release has reached EOL
	@if [ "$(OS_RELEASE_EOL)" \< "$$(date +%Y-%m-%d)" ]; then
	@	$(call log,$(ERR),"[SECURITY] OS Support EOL: CRITICAL (Ended $(OS_RELEASE_EOL)). Update ASAP!")
	@else
	@	$(call log,$(INFO),"[SECURITY] OS Support EOL: OK")
	@fi

CHECK += check-security-updates
check-security-updates: ## Check for pending DNF security advisories
	@if sudo dnf -q check-update --security >/dev/null 2>&1; then
	@	$(call log,$(INFO),"[SECURITY] DNF Updates: OK (No security updates pending)")
	@else
	@	$(call log,$(WARN),"[SECURITY] DNF Updates: WARN (Security updates available)")
	@fi

CHECK += check-cpu-vulnerabilities
check-cpu-vulnerabilities: ## Check kernel mitigations for CPU vulnerabilities
	@VULNS=$$( { grep -r . /sys/devices/system/cpu/vulnerabilities/ | \
		grep -Ev 'Not affected|Mitigation' || true; } | wc -l)
	@if [ $$VULNS -gt 0 ]; then
	@	$(call log,$(WARN),"[SECURITY] CPU Vulnerabilities: WARN (Unmitigated vulnerabilities found)")
	@else
	@	$(call log,$(INFO),"[SECURITY] CPU Vulnerabilities: OK")
	@fi

CHECK += check-fwupd-security
check-fwupd-security: ## Audit host firmware security level via fwupdmgr
	@if command -v fwupdmgr >/dev/null 2>&1 && sudo fwupdmgr security --force >/dev/null 2>&1; then
	@	$(call log,$(INFO),"[SECURITY] Firmware Security: OK")
	@else
	@	$(call log,$(WARN),"[SECURITY] Firmware Security: WARN (Run 'fwupdmgr security' for details)")
	@fi

CHECK += check-firewalld-config
check-firewalld-config: ## Validate permanent firewalld configuration syntax
	@if sudo firewall-cmd --check-config >/dev/null 2>&1; then
	@	$(call log,$(INFO),"[SECURITY] Firewalld Config: OK")
	@else
	@	$(call log,$(ERR),"[SECURITY] Firewalld Config: ERR (Configuration contains errors)")
	@fi

CHECK += check-usbguard
check-usbguard: ## Verify USBGuard daemon status and rules.conf sync
	@if ! systemctl -q is-active usbguard.service || [ ! -s /etc/usbguard/rules.conf ]; then
	@	$(call log,$(ERR),"[SECURITY] USBGuard: ERR (Service inactive or rules.conf empty)")
	@elif sudo cmp -s "$(DF_FSETC)/usbguard/rules.conf" /etc/usbguard/rules.conf 2>/dev/null; then
	@	$(call log,$(INFO),"[SECURITY] USBGuard: OK")
	@else
	@	$(call log,$(WARN),"[SECURITY] USBGuard: WARN (Rules differ; run 'make -B fsroot/etc/usbguard/rules.conf')")
	@fi

CHECK += check-ssh
check-ssh: ## Audit local SSH server configuration with ssh-audit
	@if command -v ssh-audit >/dev/null 2>&1 && ssh-audit localhost >/dev/null 2>&1; then
	@	$(call log,$(INFO),"[SECURITY] SSH Audit: OK")
	@else
	@	$(call log,$(WARN),"[SECURITY] SSH Audit: WARN (Potential vulnerabilities found)")
	@fi

CHECK += check-ecryptfs
check-ecryptfs: ## Verify eCryptfs ~/Private configuration
	@if command -v ecryptfs-verify >/dev/null 2>&1 && ecryptfs-verify -p >/dev/null 2>&1; then
	@	$(call log,$(INFO),"[SECURITY] eCryptfs Verify: OK")
	@else
	@	$(call log,$(WARN),"[SECURITY] eCryptfs Verify: WARN (Configuration issues found)")
	@fi

CHECK += check-root-ca
check-root-ca: ## Verify internal Root CA trust, expiry, and Step-CA health
	@if openssl x509 -in "$(ROOT_CA_V2_ANCHOR)" -outform der 2>/dev/null | openssl dgst -sha256 | \
		grep -Fq "$(HOMELAB_ROOT_CA_SHA256)" && \
		openssl x509 -noout -checkend 7776000 -in "$(ROOT_CA_V2_ANCHOR)" >/dev/null 2>&1 && \
		{ ! curl -fsSk --connect-timeout 2 "$(STEP_CA_URL)/health" >/dev/null 2>&1 || \
		  curl -fsS --connect-timeout 3 -o /dev/null "$(STEP_CA_URL)/health"; }; then
	@	$(call log,$(INFO),"[SECURITY] Root CA: OK")
	@else
	@	$(call log,$(ERR),"[SECURITY] Root CA: ERR (Untrusted, expiring, or hash mismatch)")
	@fi

# Hardware and storage (high priority)

CHECK += check-disks-health
check-disks-health: ## Check NVMe and SATA SMART health status
	@DISKS=$$(lsblk -d -n -p -o NAME | grep -E '^/dev/(sd|nvme)' || true)
	@if [ -z "$$DISKS" ]; then
	@	$(call log,$(WARN),"[HARDWARE] SMART Health: WARN (No disks found)")
	@else
	@	for DEVICE in $$DISKS; do
	@		SMART_JSON=$$(sudo smartctl -j -a "$$DEVICE" 2>/dev/null) || true
	@		if [ -n "$$SMART_JSON" ]; then
	@			ERRORS_FOUND=0
	@			if [ "$$(echo "$$SMART_JSON" | jq -r '.smart_status.passed')" != "true" ]; then ERRORS_FOUND=1; fi
	@			CRIT_WARN=$$(echo "$$SMART_JSON" | jq -r '.nvme_smart_health_information_log.critical_warning')
	@			if [ "$$CRIT_WARN" != "null" ] && [ "$$CRIT_WARN" != "0" ]; then ERRORS_FOUND=1; fi
	@			if [ $$ERRORS_FOUND -eq 0 ]; then
	@				$(call log,$(INFO),"[HARDWARE] SMART Health: OK ($$DEVICE)")
	@			else
	@				$(call log,$(ERR),"[HARDWARE] SMART Health: CRITICAL (Errors detected on $$DEVICE)")
	@			fi
	@		else
	@			$(call log,$(ERR),"[HARDWARE] SMART Health: ERR (Failed to retrieve data from $$DEVICE)")
	@		fi
	@	done
	@fi

CHECK += check-rasdaemon
check-rasdaemon: ## Check RAS daemon logs for hardware memory errors
	@if command -v ras-mc-ctl >/dev/null 2>&1 && sudo ras-mc-ctl --summary | grep -q 'No Memory errors'; then
	@	$(call log,$(INFO),"[HARDWARE] RAS Daemon: OK (No memory errors)")
	@else
	@	$(call log,$(WARN),"[HARDWARE] RAS Daemon: WARN (Hardware errors detected)")
	@fi

CHECK += check-disk-space
check-disk-space: ## Check mounted filesystems for low disk space warnings
	@if duf -all | grep -q 'Warning'; then
	@	$(call log,$(WARN),"[HARDWARE] Disk Space: WARN (Running low on space)")
	@	duf -all -warnings
	@else
	@	$(call log,$(INFO),"[HARDWARE] Disk Space: OK")
	@fi

CHECK += check-docker-disk-usage
check-docker-disk-usage: ## Check Podman storage health and disk usage
	@if $(DOCKER_CMD) system df >/dev/null 2>&1; then
	@	$(call log,$(INFO),"[HARDWARE] Docker Disk: OK")
	@else
	@	$(call log,$(WARN),"[HARDWARE] Docker Disk: WARN (Unable to query engine)")
	@fi

# System state

CHECK += check-journal
check-journal: ## Verify systemd journal file integrity
	@if journalctl --verify -q >/dev/null 2>&1; then
	@	$(call log,$(INFO),"[SYSTEM  ] Journal Integrity: OK")
	@else
	@	$(call log,$(WARN),"[SYSTEM  ] Journal Integrity: WARN (Verification failed)")
	@fi

CHECK += check-dnf-needs-restarting
check-dnf-needs-restarting: ## Check whether services or kernel require restart
	@if sudo dnf -q needs-restarting >/dev/null 2>&1; then
	@	$(call log,$(INFO),"[SYSTEM  ] Service Restarts: OK")
	@else
	@	$(call log,$(WARN),"[SYSTEM  ] Service Restarts: WARN (Services or kernel need a restart)")
	@fi

CHECK += check-private-links
check-private-links: ## Verify $HOME symlinks into encrypted ~/Private storage
	@if [ ! -x "$(DOTHOME_BIN)/sync-to-private" ]; then
	@	$(call log,$(ERR),"[SYSTEM  ] Private Links: ERR ($(DOTHOME_BIN)/sync-to-private missing)")
	@else
	@	_rc=0
	@	"$(DOTHOME_BIN)/sync-to-private" --check >/dev/null 2>&1 || _rc=$$?
	@	if [ "$${_rc}" -eq 0 ]; then
	@		$(call log,$(INFO),"[SYSTEM  ] Private Links: OK")
	@	elif [ "$${_rc}" -eq 2 ]; then
	@		$(call log,$(WARN),"[SYSTEM  ] Private Links: WARN (~/Private is not mounted)")
	@	else
	@		$(call log,$(WARN),"[SYSTEM  ] Private Links: WARN (Run 'sync-to-private --check' for details)")
	@	fi
	@fi

# Package maintenance

CHECK += check-missing-packages
check-missing-packages: ## Verify all configured RPM, plugin, and font packages exist
	@MISSING=0
	@for package in $(PKG_RPM) $(EXT_DNF) $(PKG_FONT); do
	@	rpm -q $$package > /dev/null 2>&1 || MISSING=1
	@done
	@if [ $$MISSING -eq 0 ]; then
	@	$(call log,$(INFO),"[PACKAGE ] Defined Packages: OK (All expected packages installed)")
	@else
	@	$(call log,$(ERR),"[PACKAGE ] Defined Packages: ERR (Some defined packages are missing)")
	@fi

CHECK += check-dnf-autoremove
check-dnf-autoremove: ## Check for orphaned RPM dependencies
	@if [ $$( { sudo dnf list -q --autoremove 2>/dev/null | grep -v '^Autoremove' || true; } | wc -l) -gt 0 ]; then
	@	$(call log,$(WARN),"[PACKAGE ] Orphaned RPMs: WARN (Packages exist for auto-removal)")
	@else
	@	$(call log,$(INFO),"[PACKAGE ] Orphaned RPMs: OK")
	@fi

CHECK += check-dnf-extras
check-dnf-extras: ## Check for installed RPMs outside configured repositories
	@if [ -n "$$(sudo dnf -q list --extras 2>/dev/null | grep -v '^Extra' || true)" ]; then
	@	$(call log,$(WARN),"[PACKAGE ] Extra RPMs: WARN (Untracked packages found)")
	@else
	@	$(call log,$(INFO),"[PACKAGE ] Extra RPMs: OK")
	@fi

CHECK += check-rpmconf
check-rpmconf: ## Check for unmerged .rpmnew and .rpmsave files
	@if sudo rpmconf -a -t >/dev/null 2>&1; then
	@	$(call log,$(INFO),"[PACKAGE ] RPM Configs: OK (No unmerged files)")
	@else
	@	$(call log,$(WARN),"[PACKAGE ] RPM Configs: WARN (Unmerged .rpmnew/.rpmsave files exist)")
	@fi

CHECK += check-sys-configs
check-sys-configs: ## Verify installed RPM package files via rpm -Va
	@if sudo rpm -Va >/dev/null 2>&1; then
	@	$(call log,$(INFO),"[PACKAGE ] RPM Verification: OK")
	@else
	@	$(call log,$(WARN),"[PACKAGE ] RPM Verification: WARN (Some package files differ from installed state)")
	@fi

########################################################################################################################
#
# Lifecycle
#

##@ Lifecycle

.PHONY: start-backup-timers
start-backup-timers: ## Enable and start daily/monthly Restic systemd user timers
start-backup-timers: $(XDG_CONFIG_HOME)/systemd/user/restic-backup@.service \
	$(XDG_CONFIG_HOME)/systemd/user/restic-stats@.service \
	$(XDG_CONFIG_HOME)/systemd/user/restic-check@.service \
	$(XDG_CONFIG_HOME)/systemd/user/restic-backup-daily@.timer \
	$(XDG_CONFIG_HOME)/systemd/user/restic-backup-monthly@.timer \
	$(XDG_CONFIG_HOME)/systemd/user/restic-check-monthly@.timer
	@$(NEWLINE)# Start all daily backup timers
	@$(foreach conf,home,\
		$(foreach env,$(ENV_BACKUP),\
			$(NEWLINE)@systemctl enable --now --user restic-backup-daily@$(conf)-$(env).timer))

	@$(NEWLINE)# Start all monthly backup timers
	@$(foreach conf,nebula,\
		$(foreach env,$(ENV_BACKUP),\
			$(NEWLINE)@systemctl enable --now --user restic-backup-monthly@$(conf)-$(env).timer))

	@$(NEWLINE)# Start all monthly repository check timer
	@$(foreach env,$(ENV_BACKUP),\
		$(NEWLINE)@systemctl enable --now --user restic-check-monthly@$(env).timer)

.PHONY: stop-backup-timers
stop-backup-timers: ## Disable and stop all Restic systemd user timers
stop-backup-timers: $(XDG_CONFIG_HOME)/systemd/user/restic-backup@.service \
	$(XDG_CONFIG_HOME)/systemd/user/restic-stats@.service \
	$(XDG_CONFIG_HOME)/systemd/user/restic-check@.service \
	$(XDG_CONFIG_HOME)/systemd/user/restic-backup-daily@.timer \
	$(XDG_CONFIG_HOME)/systemd/user/restic-backup-monthly@.timer \
	$(XDG_CONFIG_HOME)/systemd/user/restic-check-monthly@.timer
	@$(NEWLINE)# Stop all daily backup timers
	@$(foreach conf,home,\
		$(foreach env,$(ENV_BACKUP),\
			$(NEWLINE)@systemctl disable --now --user restic-backup-daily@$(conf)-$(env).timer))

	@$(NEWLINE)# Stop all monthly backup timers
	@$(foreach conf,nebula,\
		$(foreach env,$(ENV_BACKUP),\
			$(NEWLINE)@systemctl disable --now --user restic-backup-monthly@$(conf)-$(env).timer))

	@$(NEWLINE)# Stop all monthly repository check timers
	@$(foreach env,$(ENV_BACKUP),\
		$(NEWLINE)@systemctl disable --now --user restic-check-monthly@$(env).timer)

########################################################################################################################
#
# Aliases
#

.PHONY: snap
snap: snapd

.PHONY: vscode
vscode: code $(EXT_VSCODE)

.PHONY: ecryptfs
ecryptfs: ecryptfs-utils

.PHONY: diff
diff: diffutils ydiff git-split-diffs

.PHONY: intellij
intellij: intellij-idea-community $(EXT_INTELLIJ)

.PHONY: geoclue
geoclue: geoclue2

.PHONY: streamcontroller
streamcontroller: com.core447.StreamController

.PHONY: backup-home
backup-home: backup-home-primary backup-home-secondary backup-home-cloud

.PHONY: backup-router
backup-router: backup-nebula-primary backup-nebula-secondary backup-nebula-cloud

.PHONY: backup-system
backup-system: backup-system-primary backup-system-secondary backup-system-cloud

.PHONY: wget
wget: wget2

.PHONY: dnf
dnf: dnf5

.PHONY: nvm
nvm: $(NVM_DIR)/nvm.sh

.PHONY: nodejs
nodejs: nodejs-lts

.PHONY: fonts-nerd
fonts-nerd: $(FILES_NERD_FONTS)

.PHONY: vivaldi
vivaldi: vivaldi-bin $(VIVALDI_CONF_FILES)

########################################################################################################################
#
# Main Targets
#

##@ Bootstrap & General

init: ## Bootstrap fresh host (OS upgrade, packages, files, patches, timers)
init: dnf-upgrade install-all-rpm-packages files install patch start-backup-timers

install: $(INSTALL) ## Install all configured packages, extensions, desktop settings, and services

files: $(FILES) ## Symlink $HOME dotfiles and render system/systemd templates

patch: $(PATCH) ## Apply OS, GNOME, and hardware-specific system patches

setup: $(SETUP) ## Run interactive one-time setup tasks (eCryptfs, U2F, MOK, sensors)

backup: $(BACKUP) ## Run all backups (or backup-<home|nebula|system>-<primary|secondary|cloud>)

update: $(UPDATE) ## Update DNF, Flatpak, Snap, AppImage, plugins, and system firmware

clean: $(CLEAN) ## Clean package caches, unused runtimes, Podman images, and journals

check: $(CHECK) ## Run all security, hardware, system, and package health checks

all: ## Run install, files, patch, update, clean, setup, check, and backup
all: install files patch update clean setup check backup

help: ## Display this help message
	@awk -F ':.*## ' ' \
		BEGIN { printf "Usage:\n  make \033[36m<target>\033[0m\n" } \
		FNR == 1 { sec = "General" } \
		/^##@ / { sec = substr($$0, 5) } \
		!/^[a-zA-Z0-9_.-]+:([^=].*)?## / { next } \
		!(sec in help) { secs[++n] = sec } \
		{ help[sec] = help[sec] sprintf("  \033[36m%-34s\033[0m %s\n", $$1, $$2) } \
		END { for (i = 1; i <= n; i++) printf "\n\033[1m%s\033[0m\n%s", secs[i], help[secs[i]] }' \
		$(MAKEFILE_LIST)

# Debug
print-vars: ## Print Make variables defined in this Makefile
	@$(foreach v,$(sort $(.VARIABLES)), \
		$(if $(filter-out environment% default automatic, \
			$(origin $v)),$(warning $v=$($v) ($(value $v)))))

.PHONY: $(INSTALL) $(PATCH) $(SETUP) $(BACKUP) $(UPDATE) $(CLEAN) $(CHECK)
.PHONY: init install files patch setup backup update clean check all help print-vars
