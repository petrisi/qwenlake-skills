FROM registry.fedoraproject.org/fedora:latest
RUN dnf -y install --setopt=install_weak_deps=False kwin-wayland kscreen libkscreen plasma-workspace kf6-kconfig qt6-qttools dbus-daemon dbus-tools glib2 xdg-utils desktop-file-utils wl-clipboard libnotify && dnf clean all
