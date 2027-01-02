#!/usr/bin/env bash
# dracut's early group database may be populated from /etc/group alone,
# whereas OSTree puts many Fedora system groups in /usr/lib/group.
check() { return 0; }
depends() { echo base; }

install() {
    local target="$initdir/etc/group" name entry gid
    # Do not touch the installed system's account database. Preserve the
    # groups dracut already selected, including its service accounts.
    [[ -d "$initdir/etc" && ! -L "$target" ]] || {
        dfatal "Unexpected initramfs group database path: $target"
        return 1
    }
    touch "$target" || return 1
    for name in audio disk kvm utmp clock tty kmem input video render sgx lp; do
        entry="$(getent group "$name")" || {
            dfatal "Image cannot resolve group $name"
            return 1
        }
        IFS=: read -r _ _ gid _ <<<"$entry"
        [[ "$gid" =~ ^[0-9]+$ ]] || return 1
        if grep -q "^$name:" "$target"; then
            awk -F: -v name="$name" -v gid="$gid" '
                $1 == name { if ($3 != gid) bad=1; else found=1 }
                END { exit !(found && !bad) }' "$target" || {
                dfatal "Conflicting initramfs GID for $name"
                return 1
            }
        else
            # Copy only the system group identity, not membership information.
            printf '%s:x:%s:\n' "$name" "$gid" >>"$target" || return 1
        fi
    done
    # Used to test the actual NSS stack from the finished archive.
    inst_multiple /usr/bin/getent
}
