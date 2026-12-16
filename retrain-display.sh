#!/usr/bin/env bash
# Retrain the internal eDP panel after the ThinkBook Plus Gen 5 Hybrid EC
# switches the display mux back from Android Tablet mode to the Intel GPU.
set -euo pipefail

# Wait briefly for the EC to finish switching the eDP mux back to the Station
sleep 0.6

retrained=0

# Wayland sessions (KDE Plasma, GNOME Mutter, or wlroots compositors)
for sock in /run/user/*/wayland-*; do
    [[ -S "${sock}" ]] || continue
    runtime_dir="$(dirname "${sock}")"
    wayland_disp="$(basename "${sock}")"
    user="$(stat -c '%U' "${sock}")"
    dbus_addr="unix:path=${runtime_dir}/bus"

    # 1. KDE Plasma (KWin Wayland)
    if command -v kscreen-doctor >/dev/null 2>&1 &&
       runuser -u "${user}" -- env \
           LC_ALL=C.UTF-8 \
           XDG_RUNTIME_DIR="${runtime_dir}" \
           WAYLAND_DISPLAY="${wayland_disp}" \
           kscreen-doctor --dpms off >/dev/null 2>&1; then
        logger -t thinkbook-hybrid "Retraining eDP via kscreen-doctor DPMS cycle for ${user} (${wayland_disp})"
        sleep 0.6
        runuser -u "${user}" -- env \
            LC_ALL=C.UTF-8 \
            XDG_RUNTIME_DIR="${runtime_dir}" \
            WAYLAND_DISPLAY="${wayland_disp}" \
            kscreen-doctor --dpms on || true
        retrained=1
        continue
    fi

    # 2. GNOME (Mutter Wayland)
    if [[ -S "${runtime_dir}/bus" ]] && command -v busctl >/dev/null 2>&1 &&
       runuser -u "${user}" -- env \
           XDG_RUNTIME_DIR="${runtime_dir}" \
           DBUS_SESSION_BUS_ADDRESS="${dbus_addr}" \
           busctl --user set-property org.gnome.Mutter.DisplayConfig \
           /org/gnome/Mutter/DisplayConfig org.gnome.Mutter.DisplayConfig \
           PowerSaveMode i 1 >/dev/null 2>&1; then
        logger -t thinkbook-hybrid "Retraining eDP via GNOME Mutter PowerSaveMode for ${user} (${wayland_disp})"
        sleep 0.6
        runuser -u "${user}" -- env \
            XDG_RUNTIME_DIR="${runtime_dir}" \
            DBUS_SESSION_BUS_ADDRESS="${dbus_addr}" \
            busctl --user set-property org.gnome.Mutter.DisplayConfig \
            /org/gnome/Mutter/DisplayConfig org.gnome.Mutter.DisplayConfig \
            PowerSaveMode i 0 || true
        retrained=1
        continue
    fi

    # 3. wlroots compositors (Sway, Hyprland, etc.)
    if command -v wlr-randr >/dev/null 2>&1 &&
       runuser -u "${user}" -- env \
           XDG_RUNTIME_DIR="${runtime_dir}" \
           WAYLAND_DISPLAY="${wayland_disp}" \
           wlr-randr --output eDP-1 --off >/dev/null 2>&1; then
        logger -t thinkbook-hybrid "Retraining eDP via wlr-randr for ${user} (${wayland_disp})"
        sleep 0.6
        runuser -u "${user}" -- env \
            XDG_RUNTIME_DIR="${runtime_dir}" \
            WAYLAND_DISPLAY="${wayland_disp}" \
            wlr-randr --output eDP-1 --on || true
        retrained=1
    fi
done

# 4. Fallback for X11 sessions
if [[ "${retrained}" -eq 0 ]] && command -v xset >/dev/null 2>&1; then
    for xsock in /tmp/.X11-unix/X*; do
        [[ -S "${xsock}" ]] || continue
        disp=":${xsock##*X}"
        user="$(stat -c '%U' "${xsock}")"
        logger -t thinkbook-hybrid "Retraining eDP via xset DPMS cycle for ${user} (${disp})"
        runuser -u "${user}" -- env DISPLAY="${disp}" xset dpms force off || true
        sleep 0.6
        runuser -u "${user}" -- env DISPLAY="${disp}" xset dpms force on || true
    done
fi
