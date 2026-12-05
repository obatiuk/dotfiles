# makefile-profile: host

DF_GNOME_FSROOT := $(DF_GNOME)/fsroot
DF_GNOME_FSHOME := $(DF_GNOME_FSROOT)/home/obatiuk
DF_GNOME_RES    := $(DF_GNOME)/resources

COPR_THEMES_REPO := /etc/yum.repos.d/_copr\:copr.fedorainfracloud.org\:trixieua\:morewaita-icon-theme.repo

FLATPAK_THEMES := org.gtk.Gtk3theme.adw-gtk3 org.gtk.Gtk3theme.adw-gtk3-dark

########################################################################################################################
#
# Packages & Services
#

##@ Provisioning

# GNOME Shell extensions (RPM packages)
PKG_GSHELL := gnome-shell-extension-dash-to-dock gnome-shell-extension-appindicator
PKG_GSHELL += gnome-shell-extension-frippery-move-clock gnome-shell-extension-gsconnect
PKG_GSHELL += gnome-shell-extension-freon gnome-shell-extension-blur-my-shell
PKG_GSHELL += gnome-shell-extension-user-theme gnome-shell-extension-no-overview

# GNOME Shell extensions
EXT_GSHELL := https\://extensions.gnome.org/extension/1401/bluetooth-quick-connect
EXT_GSHELL += https\://extensions.gnome.org/extension/3780/ddterm
EXT_GSHELL += https\://extensions.gnome.org/extension/7065/tiling-shell
EXT_GSHELL += https\://extensions.gnome.org/extension/4470/media-controls
EXT_GSHELL += https\://extensions.gnome.org/extension/277/impatience
EXT_GSHELL += https\://extensions.gnome.org/extension/517/caffeine
EXT_GSHELL += https\://extensions.gnome.org/extension/9769/focus-timer

# Ulauncher extensions
EXT_ULAUNCHER := ulauncher-emoji.git pass-ulauncher.git pass-for-ulauncher.git pass-otp-for-ulauncher.git
EXT_ULAUNCHER += ulauncher-obsidian.git ulauncher-numconverter.git ulauncher-list-keywords.git

# GNOME RPM packages
PKG_RPM += gnome-shell mutter dconf gvfs-mtp gnome-terminal seahorse gnome-keyring pinentry-gnome3
PKG_RPM += gparted baobab gimp gedit gedit-plugins fedora-chromium-config-gnome
PKG_RPM += gnome-browser-connector focus-timer gnome-clocks
PKG_RPM += gnome-system-monitor adwaita-icon-theme adwaita-cursor-theme adw-gtk3-theme gtk-update-icon-cache

# Legacy Fedora 43 compatibility (remove this block after upgrading to Fedora 44)
ifeq ($(FEDORA_VERSION),43)
PKG_RPM += gedit-plugin-editorconfig
endif

INSTALL += gnome-desktop
gnome-desktop: ## Install GNOME desktop environment package group
	@# Force group installation if -B flag is present
	@$(if $(FORCE), \
		sudo dnf -y group install $@, \
		dnf group list --installed --hidden | grep -q '^gnome-desktop[[:space:]]' || sudo dnf -y group install $@)

INSTALL += gdm
gdm:
	@$(call dnf,$@)
	@sudo systemctl enable gdm
	@sudo systemctl set-default graphical.target

INSTALL += morewaita-icon-theme
morewaita-icon-theme: $(COPR_THEMES_REPO) | xdg-utils gtk-update-icon-cache
	@$(call dnf,$@)
	@sudo /usr/bin/gtk-update-icon-cache -f -t /usr/share/icons/MoreWaita
	@/usr/bin/xdg-desktop-menu forceupdate

INSTALL += flatpak-themes
flatpak-themes: | flatpak ## Install adw-gtk3 Flatpak themes and expose unified GTK CSS overrides
	@_missing=""
	@for _theme in $(FLATPAK_THEMES); do
	@	if [ -n "$(FORCE)" ]; then
	@		_missing="$${_missing} $${_theme}"
	@	elif flatpak info --system "$${_theme}" >/dev/null 2>&1; then
	@		:
	@	else
	@		_missing="$${_missing} $${_theme}"
	@	fi
	@done
	@if [ -n "$${_missing}" ]; then
	@	sudo flatpak install -y --noninteractive --system flathub $${_missing}
	@fi
	@# Expose symlink targets too, otherwise sandboxed apps see dangling gtk.css and settings.ini links
	@flatpak override --user \
		--filesystem=xdg-config/gtk-3.0:ro \
		--filesystem=xdg-config/gtk-4.0:ro \
		--filesystem=$(DF_FSHOME)/.config/gtk-3.0:ro \
		--filesystem=$(DF_FSHOME)/.config/gtk-4.0:ro

INSTALL += gnome-themes
gnome-themes: ## Install Adwaita, MoreWaita, adw-gtk3, unified Arc CSS, and Flatpak themes
gnome-themes: $(XDG_CONFIG_HOME)/gtk-3.0/settings.ini \
		$(XDG_CONFIG_HOME)/gtk-3.0/gtk.css \
		$(XDG_CONFIG_HOME)/gtk-4.0/settings.ini \
		$(XDG_CONFIG_HOME)/gtk-4.0/gtk.css \
		$(XDG_DATA_HOME)/themes/Arc-Dark/gnome-shell/gnome-shell.css | \
		adwaita-icon-theme adwaita-cursor-theme adw-gtk3-theme morewaita-icon-theme flatpak-themes
	@_gtk4_css="$$(readlink "$(XDG_CONFIG_HOME)/gtk-4.0/gtk.css" 2>/dev/null || true)"
	@if [ "$${_gtk4_css}" != "$(DF_FSHOME)/.config/gtk-4.0/gtk.css" ]; then
	@	ln -svfn "$(DF_FSHOME)/.config/gtk-4.0/gtk.css" "$(XDG_CONFIG_HOME)/gtk-4.0/gtk.css"
	@fi

INSTALL += gnome-shell-extensions
gnome-shell-extensions: ## Install and configure GNOME Shell extensions
gnome-shell-extensions: | gnome-shell gnome-themes $(PKG_GSHELL) $(EXT_GSHELL)
	@/usr/bin/gnome-extensions enable 'user-theme@gnome-shell-extensions.gcampax.github.com' || true
	@/usr/bin/gnome-extensions enable 'no-overview@fthx' || true
	@/usr/bin/gnome-extensions disable 'window-list@gnome-shell-extensions.gcampax.github.com' || true
	@/usr/bin/gnome-extensions disable 'places-menu@gnome-shell-extensions.gcampax.github.com' || true

INSTALL += ulauncher
ulauncher: $(XDG_CONFIG_HOME)/systemd/user/ulauncher.service.d/override.conf
	@$(call dnf,$@)
	@systemctl --user daemon-reload
	@systemctl --user enable $@
	@if systemctl --user -q is-active graphical-session.target; then
	@	systemctl --user start $@
	@fi

INSTALL += ulauncher-extensions
ulauncher-extensions: ulauncher $(EXT_ULAUNCHER) ## Install Ulauncher and clone configured extensions
	@if systemctl --user -q is-active graphical-session.target; then
	@	systemctl --user restart ulauncher.service || true
	@fi

INSTALL += meld
meld: $(DF_GNOME_RES)/meld.ini | dconf
	@$(call dnf,$@)
	@dconf load '/' < $<

INSTALL += gnome-core-settings
gnome-core-settings: ## Load core GNOME desktop, keybinding, and input settings
gnome-core-settings: $(DF_GNOME_RES)/gnome-core-settings.ini.template | \
		gnome-desktop gnome-shell gnome-terminal ulauncher gnome-system-monitor \
		gnome-themes gnome-shell-extension-user-theme \
		$(DOTHOME_BIN)/dell-kvm-switch-input \
		$(XDG_CONFIG_HOME)/gtk-3.0/settings.ini \
		$(XDG_CONFIG_HOME)/gtk-3.0/gtk.css \
		$(XDG_CONFIG_HOME)/gtk-4.0/settings.ini \
		$(XDG_CONFIG_HOME)/gtk-4.0/gtk.css \
		$(XDG_DATA_HOME)/themes/Arc-Dark/gnome-shell/gnome-shell.css \
		$(XDG_DATA_HOME)/backgrounds/current \
		dconf gettext-envsubst
	@export GNOME_TERMINAL_CMD=$$(command -v gnome-terminal)
	@export ULAUNCHER_CMD=$$(command -v ulauncher-toggle)
	@export SYS_MONITOR_CMD=$$(command -v gnome-system-monitor)
	@export KVM_SWITCH_INPUT_CMD="$(DOTHOME_BIN)/dell-kvm-switch-input"
	@export WALLPAPER_PATH="$(XDG_DATA_HOME)/backgrounds/current"
	@envsubst '$$GNOME_TERMINAL_CMD $$ULAUNCHER_CMD $$SYS_MONITOR_CMD $$KVM_SWITCH_INPUT_CMD $$WALLPAPER_PATH' \
		< $< | dconf load '/'

INSTALL += gnome-gedit-settings
gnome-gedit-settings: $(DF_GNOME_RES)/gnome-gedit.ini | dconf
	@dconf load '/' < $<

INSTALL += gnome-tracker-settings
gnome-tracker-settings: $(DF_GNOME_RES)/gnome-tracker.ini | dconf
	@dconf load '/' < $<

INSTALL += gnome-terminal-settings
gnome-terminal-settings: $(DF_GNOME_RES)/gnome-terminal.ini | dconf
	@dconf load '/' < $<

INSTALL += focus-timer-settings
focus-timer-settings: $(DF_GNOME_RES)/focus-timer.ini | dconf
	@dconf load '/' < $<

INSTALL += gnome-clocks-settings
gnome-clocks-settings: $(DF_GNOME_RES)/gnome-clocks.ini | dconf
	@dconf load '/' < $<

# Bulk package and extension installers
INSTALL += $(PKG_GSHELL)
$(PKG_GSHELL): | gnome-desktop
	@$(call dnf,$@)
	@if [ -f "$(DF_GNOME_RES)/$@.ini" ]; then
	@	dconf load '/' < "$(DF_GNOME_RES)/$@.ini"
	@fi

INSTALL += $(EXT_GSHELL)
$(EXT_GSHELL): $(DOTHOME_BIN)/install-gnome-extensions | gnome-desktop dconf
	@install -d $(DOTHOME_OPT)
	@target_str="$@"
	@url_stripped="$${target_str#https://extensions.gnome.org/extension/}"
	@ext_id="$${url_stripped%%/*}"
	@ext_name="$${url_stripped#*/}"
	@ini_file="$(DF_GNOME_RES)/gnome-shell-extension-$${ext_name}.ini"
	@if [ -f "$${ini_file}" ]; then
	@	dconf load '/' < "$${ini_file}"
	@fi
	@$< --enable "$${ext_id}" || \
		$(call log,$(WARN),"[INSTALL ] GNOME Extension $${ext_name} ($${ext_id}) skipped or incompatible with current Shell.")

INSTALL += $(EXT_ULAUNCHER)
$(EXT_ULAUNCHER): | git ulauncher
	@$(call clone,$@)
	@install -d $(ULAUNCHER_EXT)
	@ln -svfn $(DOTHOME_OPT)/$@ $(ULAUNCHER_EXT)/$(subst .git,,$@)

########################################################################################################################
#
# Files
#

FILES += $(COPR_THEMES_REPO)
$(COPR_THEMES_REPO):
	@sudo dnf copr enable -y trixieua/morewaita-icon-theme

FILES += $(HOME)/.trackerignore
$(HOME)/.trackerignore: $(DF_FSHOME)/.trackerignore
	@ln -svnf $< $@

FILES += $(DOTHOME_BIN)/install-gnome-extensions
$(DOTHOME_BIN)/install-gnome-extensions: $(DOTHOME_OPT)/install-gnome-extensions.git/install-gnome-extensions.sh
	@ln -svfn $< $@
	@chmod u+x $@

FILES += $(DOTHOME_OPT)/install-gnome-extensions.git/install-gnome-extensions.sh
$(DOTHOME_OPT)/install-gnome-extensions.git/install-gnome-extensions.sh: | git
	@$(call clone,install-gnome-extensions.git)

FILES += $(XDG_DATA_HOME)/themes/Arc-Dark/gnome-shell/gnome-shell.css
$(XDG_DATA_HOME)/themes/Arc-Dark/gnome-shell/gnome-shell.css: \
		$(DF_GNOME_FSHOME)/.local/share/themes/Arc-Dark/gnome-shell/gnome-shell.css
	@install -d $(@D)
	@ln -svfn $< $@

FILES += $(XDG_DATA_HOME)/backgrounds/current
$(XDG_DATA_HOME)/backgrounds/current: $(DF_FSHOME)/.local/share/backgrounds/morphogenesis-d.svg
	@install -d $(@D)
	@ln -svfn $< $@

FILES += $(DOTHOME_BIN)/switch-monitor
$(DOTHOME_BIN)/switch-monitor: $(DF_FSHOME)/.home/bin/switch-monitor | mutter brightnessctl
	@install -d $(@D)
	@ln -svfn $< $@
	@chmod +x $<

FILES += $(DOTHOME_BIN)/start-steam
$(DOTHOME_BIN)/start-steam: $(DF_FSHOME)/.home/bin/start-steam | $(DOTHOME_BIN)/switch-monitor
	@install -d $(@D)
	@ln -svfn $< $@
	@chmod +x $<

FILES += $(DOTHOME_BIN)/sync-gnome-settings
$(DOTHOME_BIN)/sync-gnome-settings: $(DF_FSHOME)/.home/bin/sync-gnome-settings | dconf
	@install -d $(@D)
	@ln -svfn $< $@
	@chmod +x $<

FILES += $(XDG_CONFIG_HOME)/systemd/user/ulauncher.service.d/override.conf
$(XDG_CONFIG_HOME)/systemd/user/ulauncher.service.d/override.conf: \
		$(DF_GNOME_FSHOME)/.config/systemd/user/ulauncher.service.d/override.conf
	@install -d $(@D)
	@ln -svfn $< $@
	@systemctl --user daemon-reload

########################################################################################################################
#
# Patches
#

PATCH += disable-gnome-tracker
disable-gnome-tracker: | gnome-desktop gnome-tracker-settings $(HOME)/.trackerignore
	@systemctl --user -q mask \
		localsearch-3.service \
		localsearch-control-3.service \
		localsearch-writeback-3.service \
		tinysparql-xdg-portal-3.service || true
	@localsearch reset -s >/dev/null 2>&1 || true

########################################################################################################################
#
# Updates
#

##@ Maintenance

UPDATE += update-gnome-extensions
update-gnome-extensions: ## Trigger GNOME Shell extension update check
	@$(call log,$(INFO), "\\nScheduling GNOME extension auto-update ...\\n")
	@gdbus call --session \
		--dest org.gnome.Shell.Extensions \
		--object-path /org/gnome/Shell/Extensions \
		--method org.gnome.Shell.Extensions.CheckForUpdates >/dev/null 2>&1 || true

UPDATE += update-gnome-shell-extensions-bin
update-gnome-shell-extensions-bin: ## Update install-gnome-extensions helper
update-gnome-shell-extensions-bin: $(DOTHOME_OPT)/install-gnome-extensions.git/install-gnome-extensions.sh | git
	@git -C $(DOTHOME_OPT)/install-gnome-extensions.git pull

########################################################################################################################
#
# Verification
#

##@ Verification

CHECK += check-gnome-themes
check-gnome-themes: ## Verify adw-gtk3, MoreWaita, dark style, unified Arc CSS links, and Flatpak themes
	@_err=0
	@rpm -q adw-gtk3-theme morewaita-icon-theme >/dev/null 2>&1 || _err=1
	@if [ ! -d /usr/share/icons/MoreWaita ]; then _err=1; fi
	@for _css in \
		"$(XDG_CONFIG_HOME)/gtk-3.0/gtk.css" \
		"$(XDG_CONFIG_HOME)/gtk-4.0/gtk.css" \
		"$(XDG_DATA_HOME)/themes/Arc-Dark/gnome-shell/gnome-shell.css"; do
	@	if [ ! -L "$${_css}" ] || [ ! -s "$${_css}" ]; then
	@		_err=1
	@	fi
	@done
	@for _fp in $(FLATPAK_THEMES); do
	@	flatpak info --system "$${_fp}" >/dev/null 2>&1 || _err=1
	@done
	@_ov="$$(flatpak override --user --show 2>/dev/null || true)"
	@echo "$${_ov}" | grep -Fq 'xdg-config/gtk-3.0:ro' || _err=1
	@echo "$${_ov}" | grep -Fq 'xdg-config/gtk-4.0:ro' || _err=1
	@echo "$${_ov}" | grep -Fq '$(patsubst $(HOME)/%,%,$(DF_FSHOME))/.config/gtk-3.0:ro' || _err=1
	@echo "$${_ov}" | grep -Fq '$(patsubst $(HOME)/%,%,$(DF_FSHOME))/.config/gtk-4.0:ro' || _err=1
	@if [ "$$(gsettings get org.gnome.desktop.interface color-scheme)" != "'prefer-dark'" ]; then _err=1; fi
	@if [ "$$(gsettings get org.gnome.desktop.interface gtk-theme)" != "'adw-gtk3'" ]; then _err=1; fi
	@if [ "$${_err}" -eq 0 ]; then
	@	$(call log,$(INFO),"[SYSTEM  ] GNOME Themes: OK")
	@else
	@	$(call log,$(ERR),"[SYSTEM  ] GNOME Themes: ERR (Missing packages, CSS links, Flatpak overrides, or dark style)")
	@fi

########################################################################################################################
#
# Aliases
#

.PHONY: gnome-settings
gnome-settings: gnome-shell-extensions \
		gnome-core-settings \
		gnome-gedit-settings \
		gnome-tracker-settings \
		gnome-terminal-settings \
		focus-timer-settings \
		gnome-clocks-settings
