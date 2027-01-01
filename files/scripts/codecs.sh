#!/usr/bin/env bash
set -euo pipefail
# RPM Fusion full FFmpeg replaces the restricted Fedora FFmpeg build.
if rpm -q ffmpeg-free >/dev/null 2>&1; then
    dnf5 -y swap ffmpeg-free ffmpeg --allowerasing
else
    dnf5 -y install ffmpeg --allowerasing
fi
dnf5 -y install gstreamer1-plugins-ugly gstreamer1-plugins-bad-freeworld gstreamer1-plugin-libav
dnf5 clean all
