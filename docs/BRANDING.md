# Build 5.1: desktop branding

Personal Kinoite is an unofficial, independently modified Fedora-based image,
not an official Fedora product. Use the unmodified **Fedora Remix** secondary
mark shipped in the Fedora 45 `fedora-remix-logos` RPM, not `fedora-logos`
(the official product mark is not intended for redistribution with modified
software). Fedora and Fedora Remix are trademarks of Red Hat, Inc. Personal
Kinoite is not affiliated with, endorsed or sponsored by Red Hat or Fedora.
See [Fedora Remix](https://fedoraproject.org/wiki/Remix) and
[Remix design guidelines](https://fedoraproject.org/wiki/Legal/Secondary_trademark_usage_guidelines).
The mark is not recolored, stretched, cropped or altered.

- The OS display fields are NAME=Personal Kinoite, PRETTY_NAME=Personal
  Kinoite 45, VARIANT=KDE Plasma, LOGO=personal-kinoite. VERSION_ID is read,
  never changed. ID, ID_LIKE, VARIANT_ID, PLATFORM_ID, version/build fields
  and underlying deployment names are untouched.
- About this System reads Name, LogoPath and Variant from kcm-about-distrorc
  before os-release; image-level XDG defaults select the packaged Remix mark
  and VERSION_ID. User-local overrides still take priority.
- The normal new-account panel uses the named personal-kinoite icon and the
  same packaged mark. Existing panels using the inherited start-here or
  fedora-logo-icon aliases should also display the new icon after logging out
  and back in, or rebooting. No home-directory configuration is rewritten.
  Users who explicitly chose a different icon retain it. The aliases are
  replaced only at the known hicolor desktop paths, not boot or installer
  artwork. A wide Remix wordmark may appear small in the panel.
- BGRT, EFI, LUKS, image versions, repositories, Secure Boot signing,
  update/download mechanics, stateroot, and rollback are unchanged.

## Discover: why the update still displays default and Unknown

Verified against [Discover 6.8.4 RpmOstreeResource.cpp](https://github.com/KDE/discover/blob/v6.8.4/libdiscover/backends/RpmOstreeBackend/RpmOstreeResource.cpp):

- The constructor reads rpm-ostree's `osname` into `m_osname` (line 34).
  `name()` uses `packageName()` plus the version; `packageName()` returns the
  stateroot name unless it is exactly fedora (lines 349–374). The currently
  booted deployment's os-release NAME and VARIANT are read but are not used
  for the update title.
- `icon()` returns folder-rpm-symbolic (lines 261–264), not the OS LOGO.
- `size()` returns 0 and `sizeDescription()` returns Unknown
  (lines 410–418). OCI manifests do not tell Discover which blobs the
  local deployment already has, so a total manifest size is not a reliable
  remaining download size.

There is no supported brand configuration for those three fields in this
backend. We leave them as-is, rather than remap an unrelated shared icon,
rename a stateroot, binary-patch a system plugin, or guess a size. A future
upstream change or separately maintained, version-matched Discover RPM
could improve presentation; it is out of scope for the stabilization
release. Numeric OCI version labels and update detection remain unchanged.
KInfoCenter source:
[6.8.4 loadOSData](https://github.com/KDE/kinfocenter/blob/v6.8.4/kcms/about-distro/src/main.cpp#L154-L193).

## VM test after updating and rebooting

- Open About this System: expect Personal Kinoite 45, KDE Plasma and the
  Remix mark; verify the repository link and no inherited hot dog.
- Check the launcher on both the existing and a newly created account;
  verify the four pins, dark theme, terminal and audio preferences.
- Run `cat /usr/lib/os-release`, `cat /etc/os-release`, `rpm-ostree status`
  and `sudo bootc status`. Compare the previous stateroot, image reference
  and signature policy. Do not run any stateroot migration.
- Refresh Discover to verify it still checks for OCI updates; the three
  upstream cosmetic limitations described above are expected.
- Recheck an actual image update and rollback before release. The
  standard and NVIDIA recipes both use this script; verify Secure Boot
  and GPU behavior as normal.
