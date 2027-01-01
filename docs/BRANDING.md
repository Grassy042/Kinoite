# Build 6: desktop branding and stock boot splash

This is an unofficial personal Fedora-based remix, not an official Fedora
product and not affiliated with, endorsed or sponsored by Red Hat or Fedora.
Fedora, Fedora Remix and the Fedora Kinoite marks are subject to Red Hat's
[trademark guidelines](https://docs.fedoraproject.org/en-US/legal/trademarks/).
The supplied Kinoite artwork and requested display name are for personal
development testing. Do not promote this official-looking branding to a
public release without checking the applicable artwork license and obtaining
any necessary trademark permission; otherwise restore the packaged Fedora
Remix secondary mark and a distinct remix name. See
[Fedora Remix](https://fedoraproject.org/wiki/Remix).
The packaged Fedora Remix assets remain installed. User-supplied SVGs are
retained unchanged in /usr/share/kinoite/branding:
- kinoite-wordmark.svg (Fedora_Kinoite_2021.svg): retained alternate artwork.
- kinoite-symbol.svg (fedora-kinoite-logo.svg): general OS icon and About this System.
- kinoite-launcher.svg (fedora-kinoite-logo-padding.svg): padded launcher.
See the community [Kinoite logo for Kickoff discussion](https://discussion.fedoraproject.org/t/kinoite-logo-for-kickoff/107398)
for context on the standalone artwork. The supplied files are not a grant
of trademark permission.

- The cosmetic display fields are NAME=Fedora Kinoite, PRETTY_NAME=Fedora
  Kinoite 45, VARIANT=Custom Remix, LOGO=kinoite-remix. VERSION_ID is read,
  never changed. ID, ID_LIKE, VARIANT_ID, PLATFORM_ID, version/build fields
  and deployment names remain unchanged.
- About this System reads Name, LogoPath and Variant from kcm-about-distrorc.
  It appends VERSION_ID. Build 6 uses the standalone K symbol to avoid the
  redundant horizontal wordmark and low-contrast lettering. User-local settings and locally modified /etc overrides can
  still take precedence.
- New-account panels use the existing personal-kinoite icon name, now
  pointing to the padded K SVG. Prior panels using that name or inherited
  start-here/fedora-logo-icon aliases also benefit without editing their
  home config. Explicitly customized launcher icons are respected.
- New accounts get Fastfetch's builtin Fedora-Kinoite logo through
  /etc/skel/.config/fastfetch/config.jsonc, now with explicit system information
  modules; existing accounts keep their
  settings. The OS name is read from os-release.
- OCI descriptions identify both builds as unofficial; image names, tags,
  numeric OCI version stamping, signing, and update mechanics are unchanged.
- Stock Plymouth: both images select bgrt, verify the RPM-owned theme
  files (excluding timestamps, which OCI builds can normalize; digests and
  other file attributes are still verified) and check the stock flags,
  spinner images and two-step plugin in
  each initramfs. No position, animation, firmware logo, watermark or
  other theme assets are replaced. Firmware supplies the vendor image and
  coordinates; if absent or invalid, Plymouth uses its stock fallback.
  The actual appearance requires a boot test; a VM may show its virtual
  firmware logo instead of a physical vendor. EFI, LUKS and TPM policy
  are unchanged.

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

- Open About this System: expect Fedora Kinoite 45, Custom Remix and the
  standalone Kinoite vector mark; verify the repository link and no inherited hot dog.
- Check the launcher on both the existing and a newly created account;
  verify the four pins (no Firefox), dark theme, terminal and audio preferences.
- In light and dark themes, check logo readability. Existing users who prefer
  the new Fastfetch logo can run fastfetch --config none --logo Fedora-Kinoite.
- Run plymouth-set-default-theme (expect bgrt) and sudo lsinitrd /usr/lib/modules/$(uname -r)/initramfs.img.
  Observe boot and LUKS prompt in a VM; then on real EFI hardware check the
  vendor logo, spinner placement and fallback. Avoid testing by changing
  kernel arguments or firmware keys merely for cosmetics.
- Run `cat /usr/lib/os-release`, `cat /etc/os-release`, `rpm-ostree status`
  and `sudo bootc status`. Compare the previous stateroot, image reference
  and signature policy. Do not run any stateroot migration.
- Refresh Discover to verify it still checks for OCI updates; the three
  upstream cosmetic limitations described above are expected.
- Recheck an actual image update and rollback before release. The
  standard and NVIDIA recipes both use this script; verify Secure Boot
  and GPU behavior as normal.


## Build 6 installer acceptance

Generate both standalone ISOs with the Kinoite variant and validate their
Anaconda branding. The guided utility and pre-install public MOK instructions
are provided; integrated Anaconda MOK enrollment remains a future enhancement. Guide TPM LUKS enrollment only
after the intended MOK/Secure Boot policy is finalized, retaining a tested
recovery passphrase. Skip enrollment when already completed, do not enroll
unexpected certificates, and keep the hardware-neutral path free of NVIDIA
MOK requests. Test fresh install, update, rollback and recovery before main.
