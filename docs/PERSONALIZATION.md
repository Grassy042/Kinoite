# Personalization

The image installs Zsh, Starship, Fastfetch, a JetBrainsMono Nerd Font, a basic Konsole profile, Breeze Dark and native EasyEffects. Defaults go in `files/system/etc/skel`; they seed newly created accounts rather than overwrite settings on every update. Konsole's default profile launches Zsh without changing the login shell. Existing users can choose the profile and copy only defaults they want. Test how the standalone installer creates the first user.

## Still needed from Cam
- Export your actual EasyEffects output and input presets from its interface. Include any impulse-response files that you're authorized to share.
- Export the desired Konsole, Starship and Fastfetch configuration.
- Provide desired panel position/size, favorites, pinned apps, wallpaper and optional custom icons.
- Waywallen: enable launch to tray on login in its own settings; we will only preseed this after the actual setting is verified.
- The first-login desktop layout must be built against the actual Plasma version and installed desktop IDs; don't copy monitor-specific applet files verbatim.
- AeroThemePlasma and GRUB themes are separate experimental additions; don't patch Plasma or the bootloader in the default image.

Remove secrets, usernames, machine-specific device IDs and absolute home paths before adding anything to a public repository. Do not add entire application profiles, VPN credentials, backup keys, or proprietary wallpapers.
