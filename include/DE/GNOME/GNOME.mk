# makefile-profile: host
ARC_THEME_SOURCE ?= git

DF_GNOME_FSROOT := $(DF_GNOME)/fsroot
DF_GNOME_FSHOME := $(DF_GNOME_FSROOT)/home/obatiuk
DF_GNOME_RES    := $(DF_GNOME)/resources

COPR_THEMES_REPO := /etc/yum.repos.d/_copr\:copr.fedorainfracloud.org\:dusansimic\:themes.repo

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

# Ulauncher extensions
EXT_ULAUNCHER := ulauncher-emoji.git pass-ulauncher.git pass-for-ulauncher.git pass-otp-for-ulauncher.git
EXT_ULAUNCHER += ulauncher-obsidian.git ulauncher-numconverter.git ulauncher-list-keywords.git

# GNOME RPM packages
PKG_RPM += gnome-shell mutter gnome-terminal seahorse gnome-keyring pinentry-gnome3
PKG_RPM += gparted baobab gimp gedit gedit-plugins gedit-plugin-editorconfig fedora-chromium-config-gnome
PKG_RPM += gnome-browser-connector focus-timer gnome-clocks
PKG_RPM += gnome-system-monitor adwaita-icon-theme adwaita-cursor-theme gtk-update-icon-cache

INSTALL += gnome-desktop
gnome-desktop:
	@# Force group installation if -B flag is present
	@$(if $(findstring B,$(firstword -$(MAKEFLAGS))), \
		sudo dnf -y group install $@, \
		dnf group list --installed --hidden | grep $@ > /dev/null || sudo dnf -y group install $@)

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

INSTALL += gnome-themes
gnome-themes: | adwaita-icon-theme adwaita-cursor-theme morewaita-icon-theme arc-theme flatpak-themes

INSTALL += flatpak-themes
flatpak-themes:
	@flatpak install -y --system org.gtk.Gtk3theme.Arc-Darker >/dev/null 2>&1

ifeq ($(ARC_THEME_SOURCE),git)
INSTALL += arc-theme
arc-theme: | gnome-shell git install-arc-theme-git build-arc-theme-git clean-arc-theme-git

.PHONY: install-arc-theme-git
install-arc-theme-git:
	@if rpm -q arc-theme >/dev/null 2>&1; then
	@	sudo dnf -y remove arc-theme
	@fi
	@$(call dnf,optipng gnome-themes-extra gtk-murrine-engine meson inkscape sassc \
		glib2-devel gdk-pixbuf2 gtk3-devel gtk4-devel autoconf automake)

.PHONY: build-arc-theme-git
build-arc-theme-git:
	@install -d $(DOTHOME_OPT)
	@_rebuild=false
	@if [ ! -d "$(DOTHOME_OPT)/arc-theme" ]; then
	@	git clone https://github.com/obatiuk/arc-theme --depth 1 $(DOTHOME_OPT)/arc-theme
	@	_rebuild=true
	@fi
	@git -C $(DOTHOME_OPT)/arc-theme remote update
	@if git -C $(DOTHOME_OPT)/arc-theme status -uno | grep -q 'Your branch is behind'; then
	@	_rebuild=true
	@fi
	@if [ "$$_rebuild" = true ]; then
	@	git -C $(DOTHOME_OPT)/arc-theme pull
	@	meson setup --reconfigure --prefix=$(HOME)/.local \
			-Dvariants=dark,darker \
			-Dthemes=gnome-shell,gtk2,gtk3,gtk4 \
			$(DOTHOME_OPT)/arc-theme/build $(DOTHOME_OPT)/arc-theme
	@	SELF_CALL=true bash -c 'meson install -C $(DOTHOME_OPT)/arc-theme/build'
	@	install -d $(HOME)/.themes
	@	for theme in Arc{,-Dark,-Darker,-Lighter}{,-solid}; do
	@		if [ -d "$(XDG_DATA_HOME)/themes/$$theme" ]; then
	@			ln -svfn "$(XDG_DATA_HOME)/themes/$$theme" "$(HOME)/.themes/$$theme"
	@		fi
	@	done
	@fi

else
INSTALL += arc-theme
arc-theme:
	@$(call dnf,arc-theme)
	@rm -rf $(DOTHOME_OPT)/arc-theme $(XDG_DATA_HOME)/themes/Arc* $(HOME)/.themes/Arc*
endif

INSTALL += gnome-shell-extensions
gnome-shell-extensions: | gnome-shell $(PKG_GSHELL) $(EXT_GSHELL)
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
ulauncher-extensions: ulauncher $(EXT_ULAUNCHER)
	@if systemctl --user -q is-active graphical-session.target; then
	@	systemctl --user restart ulauncher.service || true
	@fi

INSTALL += meld
meld: $(DF_GNOME_RES)/meld.ini | dconf
	@$(call dnf,$@)
	@dconf load '/' < $<

INSTALL += gnome-core-settings
gnome-core-settings: $(DF_GNOME_RES)/gnome-core-settings.ini.template | \
		gnome-desktop gnome-shell gnome-terminal ulauncher gnome-system-monitor \
		gnome-themes arc-theme gnome-shell-extension-user-theme \
		$(DOTHOME_BIN)/dell-kvm-switch-input \
		$(XDG_CONFIG_HOME)/gtk-2.0/gtkrc \
		$(XDG_CONFIG_HOME)/gtk-3.0/settings.ini \
		$(XDG_CONFIG_HOME)/gtk-3.0/gtk.css \
		$(XDG_CONFIG_HOME)/gtk-4.0/settings.ini \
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
	@$< --enable "$${ext_id}"

INSTALL += $(EXT_ULAUNCHER)
$(EXT_ULAUNCHER): | git ulauncher
	@$(call clone,$@)
	@install -d $(ULAUNCHER_EXT)
	@ln -svfn $(DOTHOME_OPT)/$@ $(ULAUNCHER_EXT)/$(subst .git,,$@)

########################################################################################################################
#
# Files
#

FILES += $(HOME)/.trackerignore
$(HOME)/.trackerignore: $(DF_FSHOME)/.trackerignore
	@ln -svnf $< $@

FILES += $(COPR_THEMES_REPO)
$(COPR_THEMES_REPO):
	@sudo dnf copr enable -y dusansimic/themes

FILES += $(DOTHOME_BIN)/install-gnome-extensions
$(DOTHOME_BIN)/install-gnome-extensions: $(DOTHOME_OPT)/install-gnome-extensions.git/install-gnome-extensions.sh
	@ln -svfn $< $@
	@chmod u+x $@

FILES += $(DOTHOME_OPT)/install-gnome-extensions.git/install-gnome-extensions.sh
$(DOTHOME_OPT)/install-gnome-extensions.git/install-gnome-extensions.sh: | git
	@$(call clone,install-gnome-extensions.git)

FILES += $(XDG_DATA_HOME)/backgrounds/current
$(XDG_DATA_HOME)/backgrounds/current: $(DF_FSHOME)/.local/share/backgrounds/morphogenesis-d.svg
	@install -d $(@D)
	@ln -svfn $< $@

FILES += $(DOTHOME_BIN)/switch-monitor
$(DOTHOME_BIN)/switch-monitor: $(DF_FSHOME)/.home/bin/switch-monitor | mutter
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
	@systemctl --user -q unmask \
		tracker-extract-3.service \
		tracker-miner-fs-3.service \
		tracker-miner-rss-3.service \
		tracker-writeback-3.service \
		tracker-xdg-portal-3.service \
		tracker-miner-fs-control-3.service || true
	@systemctl --user -q mask \
		localsearch-3.service \
		localsearch-control-3.service \
		localsearch-writeback-3.service \
		tinysparql-xdg-portal-3.service || true
	@localsearch reset -s >/dev/null 2>&1 || true

PATCH += patch-gnome-suspend
patch-gnome-suspend: | gettext-envsubst
	@envsubst '$$TODAY $$USER' < $(DF_GNOME_FSROOT)/etc/systemd/system/gnome-shell-suspend.service.template \
		| sudo install -m 644 -DC /dev/stdin /etc/systemd/system/gnome-shell-suspend.service
	@envsubst '$$TODAY $$USER' < $(DF_GNOME_FSROOT)/etc/systemd/system/gnome-shell-resume.service.template \
		| sudo install -m 644 -DC /dev/stdin /etc/systemd/system/gnome-shell-resume.service
	@sudo systemctl daemon-reload
	@sudo systemctl enable gnome-shell-suspend gnome-shell-resume

########################################################################################################################
#
# Updates
#

##@ Maintenance

ifeq ($(ARC_THEME_SOURCE),git)
UPDATE += update-arc-theme-git
update-arc-theme-git: | git build-arc-theme-git clean-arc-theme-git
endif

UPDATE += update-gnome-extensions
update-gnome-extensions:
	@$(call log,$(INFO), "\\nScheduling GNOME extension auto-update ...\\n")
	-@gdbus call --session \
		--dest org.gnome.Shell.Extensions \
		--object-path /org/gnome/Shell/Extensions \
		--method org.gnome.Shell.Extensions.CheckForUpdates >/dev/null 2>&1

UPDATE += update-gnome-shell-extensions-bin
update-gnome-shell-extensions-bin: $(DOTHOME_OPT)/install-gnome-extensions.git/install-gnome-extensions.sh | git
	@git -C $(DOTHOME_OPT)/install-gnome-extensions.git pull

########################################################################################################################
#
# Cleaning
#

##@ Maintenance

ifeq ($(ARC_THEME_SOURCE),git)
CLEAN += clean-arc-theme-git
clean-arc-theme-git:
	@meson compile --clean -C $(DOTHOME_OPT)/arc-theme/build
endif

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
