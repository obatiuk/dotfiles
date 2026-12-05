# makefile-profile: host
# DELL XPS 15 7590 model patches

DF_DELL_MAKEFILE_NAME := $(abspath $(lastword $(MAKEFILE_LIST)))
DF_DELL := $(abspath $(dir $(DF_DELL_MAKEFILE_NAME)))

DF_DELL_FSROOT := $(DF_DELL)/fsroot

########################################################################################################################
#
# Packages & Services
#

##@ Provisioning

PKG_RPM += grubby v4l-utils

########################################################################################################################
#
# Files
#

#
# /etc
#

# Headphones are not automatically recognized by the system
FILES += /etc/modprobe.d/dell.conf
/etc/modprobe.d/dell.conf: $(DF_DELL_FSROOT)/etc/modprobe.d/dell.conf.template | gettext-envsubst
	@envsubst '$$TODAY $$USER' < $< | sudo install -m 644 -D /dev/stdin $@

# Disable bluetooth auto-suspend
FILES += /etc/modprobe.d/btusb.conf
/etc/modprobe.d/btusb.conf: $(DF_DELL_FSROOT)/etc/modprobe.d/btusb.conf.template | gettext-envsubst
	@envsubst '$$TODAY $$USER' < $< | sudo install -m 644 -D /dev/stdin $@

FILES += /etc/sysctl.d/97-swappiness.conf
/etc/sysctl.d/97-swappiness.conf: $(DF_DELL_FSROOT)/etc/sysctl.d/97-swappiness.conf.template | gettext-envsubst
	@envsubst '$$TODAY $$USER' < $< | sudo install -m 644 -D /dev/stdin $@

#
# /opt
#

# Dell Command | Configure tool
FILES += /opt/dell/dcc/cctk
/opt/dell/dcc/cctk: $(DF_DELL)/dist/cc.tar.gz | tar
	@_tmp="$$(mktemp -d)"
	@trap 'rm -rf "$${_tmp}"' EXIT
	@tar -xf $< -C "$${_tmp}"
	@sudo rpm -Uvh --force "$${_tmp}"/*.rpm
	@sudo systemctl disable --now instsvcdrv.service || true
	@sudo rm -f /etc/systemd/system/instsvcdrv.service
	@sudo systemctl mask instsvcdrv.service
	@test -x $@
	@sudo touch -c $@

########################################################################################################################
#
# Patches
#

# Fix known suspend issues
.PHONY: fix-dell-deep-sleep
fix-dell-deep-sleep: grubby
	@sudo grubby --args='mem_sleep_default=deep' --update-kernel=ALL

# Remove redness from video stream
.PHONY: fix-dell-camera
fix-dell-camera: | v4l-utils
	@v4l2-ctl -c saturation=42

.PHONY: install-nvidia-drivers
install-nvidia-drivers: /etc/yum.repos.d/rpmfusion-nonfree.repo | akmods grubby
	@$(call dnf,akmod-nvidia xorg-x11-drv-nvidia-cuda xorg-x11-drv-nvidia-power vulkan-loader \
		libva-nvidia-driver libva-utils vdpauinfo)
	@if ! sudo grubby --info=DEFAULT | grep -Fq 'rd.driver.blacklist=nouveau'; then
	@	sudo grubby --update-kernel=ALL --args='rd.driver.blacklist=nouveau modprobe.blacklist=nouveau'
	@fi
	@for _unit in nvidia-suspend.service nvidia-hibernate.service nvidia-resume.service; do
	@	if ! systemctl -q is-enabled "$${_unit}" 2>/dev/null; then
	@		sudo systemctl enable "$${_unit}"
	@	fi
	@done
	@if [ -n "$(FORCE)" ] || ! modinfo -n nvidia >/dev/null 2>&1; then
	@	sudo akmods --force
	@	sudo dracut --force
	@fi

.PHONY: install-dell-bios-settings
install-dell-bios-settings: /opt/dell/dcc/cctk
	@sudo $< -i $(DF_DELL)/bios-settings.ini
	@sudo $< BootOrder --ActiveBootList=uefi
	@sudo $< BootOrder --BootListType=uefi --Sequence=hdd.1,hdd.2

PATCH += patch-dell-xps-15-7590
patch-dell-xps-15-7590: fix-dell-deep-sleep \
	fix-dell-camera \
	install-nvidia-drivers \
	install-dell-bios-settings
