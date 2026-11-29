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

PKG_RPM += grubby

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
	@mkdir -p /tmp/cc
	@tar -xf $< -C /tmp/cc
	@sudo rpm -Uvh --force /tmp/cc/*.rpm
	@sudo systemctl disable --now instsvcdrv.service
	@sudo rm -f /etc/systemd/system/instsvcdrv.service
	@sudo systemctl mask instsvcdrv.service
	@rm -rf /tmp/cc
	@sudo touch $@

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
fix-dell-camera:
	@$(call dnf,v4l-utils)
	@v4l2-ctl -c saturation=42

.PHONY: install-nvidia-drivers
install-nvidia-drivers: /etc/yum.repos.d/rpmfusion-nonfree.repo akmods grubby
	@sudo dnf -y install akmod-nvidia xorg-x11-drv-nvidia-cuda vulkan-loader libva-nvidia-driver libva-utils vdpauinfo
	@sudo grubby --update-kernel=ALL --args='rd.driver.blacklist=nouveau modprobe.blacklist=nouveau'
	@sudo akmods --force
	@sudo dracut --force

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
