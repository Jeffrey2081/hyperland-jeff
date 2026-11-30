-- Arch Linux + Hyprland Nordic / OneDark Configuration (Lua)
-- Inspired by BSPWM aesthetics, engineered for modern native Wayland

-------------------
---- CORE CONFIG ----
-------------------

hl.config({
    general = {
        gaps_in  = 6,
        gaps_out = 12,
        border_size = 1,
        col = {
            active_border   = "rgba(81a1c188)",
            inactive_border = "rgba(4c566a33)",
        },
        layout = "dwindle",
        resize_on_border = false,
        allow_tearing = false,
    },

    decoration = {
        rounding       = 12,
        rounding_power = 2,
        active_opacity   = 1.0,
        inactive_opacity = 0.94,

        shadow = {
            enabled      = true,
            range        = 24,
            render_power = 3,
            color        = 0x990d1117,
        },

        blur = {
            enabled  = true,
            size     = 7,
            passes   = 3,
            vibrancy = 0.22,
        },
    },

    animations = {
        enabled = true,
    },

    cursor = {
        no_hardware_cursors = true,
    },

    misc = {
        background_color = 0x1e222a,
        disable_hyprland_logo = true,
        disable_splash_rendering = true,
        force_default_wallpaper = 0,
        vrr = 0,
    },
})

------------------
---- MONITORS ----
------------------

hl.monitor({
    output   = "",
    mode     = "preferred",
    position = "auto",
    scale    = "auto",
})

-------------------------------
---- ENVIRONMENT VARIABLES ----
-------------------------------

hl.env("XDG_CURRENT_DESKTOP", "Hyprland")
hl.env("XDG_SESSION_TYPE", "wayland")
hl.env("XDG_SESSION_DESKTOP", "Hyprland")
hl.env("GDK_BACKEND", "wayland,x11,*")
hl.env("QT_QPA_PLATFORM", "wayland;xcb")
hl.env("QT_QPA_PLATFORMTHEME", "qt6ct")
hl.env("QT_WAYLAND_DISABLE_WINDOWDECORATION", "1")
hl.env("QT_AUTO_SCREEN_SCALE_FACTOR", "1")
hl.env("SDL_VIDEODRIVER", "wayland")
hl.env("CLUTTER_BACKEND", "wayland")
hl.env("MOZ_ENABLE_WAYLAND", "1")
hl.env("ELECTRON_OZONE_PLATFORM_HINT", "auto")
hl.env("XCURSOR_THEME", "Layan-white")
hl.env("XCURSOR_SIZE", "24")
hl.env("HYPRCURSOR_THEME", "Layan-white")
hl.env("HYPRCURSOR_SIZE", "24")

-------------------
---- AUTOSTART ----
-------------------

hl.on("hyprland.start", function ()
    hl.exec_cmd("dbus-update-activation-environment --systemd WAYLAND_DISPLAY XDG_CURRENT_DESKTOP &")
    hl.exec_cmd("systemctl --user import-environment WAYLAND_DISPLAY XDG_CURRENT_DESKTOP &")
    hl.exec_cmd("/usr/lib/hyprpolkitagent &")
    hl.exec_cmd("hyprctl setcursor Layan-white 24 &")
    hl.exec_cmd("swayosd-server &")
    hl.exec_cmd("swaybg -i ~/.config/hypr/wallpaper.png -m fill &")
    hl.exec_cmd("/usr/local/bin/bing-wallpaper &")
    hl.exec_cmd("waybar -c /home/jeff/.config/waybar/config.jsonc -s /home/jeff/.config/waybar/style.css &")
    hl.exec_cmd("mako &")
    hl.exec_cmd("wl-paste --type text --watch cliphist store &")
    hl.exec_cmd("wl-paste --type image --watch cliphist store &")
end)

---------------------
---- KEYBINDINGS ----
---------------------

local mainMod = "SUPER"
local terminal = "alacritty"
local fileManager = "thunar"
local menu = "rofi -show drun -theme ~/.config/rofi/config.rasi"

-- Apps & System
hl.bind(mainMod .. " + Return", hl.dsp.exec_cmd(terminal))
hl.bind(mainMod .. " + X",      hl.dsp.exec_cmd(terminal))
hl.bind(mainMod .. " + ALT + C",hl.dsp.exec_cmd("code"))
hl.bind(mainMod .. " + E",      hl.dsp.exec_cmd(fileManager))
hl.bind(mainMod .. " + R",      hl.dsp.exec_cmd(menu))
hl.bind(mainMod .. " + Space",  hl.dsp.exec_cmd(menu))
hl.bind(mainMod .. " + B",      hl.dsp.exec_cmd("chromium"))
hl.bind(mainMod .. " + ESCAPE", hl.dsp.exec_cmd("hyprctl reload"))
hl.bind(mainMod .. " + SHIFT + P", hl.dsp.exec_cmd("killall -SIGUSR1 waybar"))
hl.bind(mainMod .. " + SHIFT + L", hl.dsp.exec_cmd("hyprlock"))
hl.bind(mainMod .. " + PRINT",  hl.dsp.exec_cmd("mkdir -p ~/Pictures/Screenshots && grim -g \"$(slurp)\" - | satty -f - -o ~/Pictures/Screenshots/screenshot-$(date +%F_%H-%M-%S).png"))
hl.bind("Print",                hl.dsp.exec_cmd("mkdir -p ~/Pictures/Screenshots && grim ~/Pictures/Screenshots/screenshot-$(date +%F_%H-%M-%S).png"))
hl.bind("CTRL + SHIFT + ESCAPE",hl.dsp.exec_cmd("/usr/local/bin/powermenu"))
hl.bind(mainMod .. " + W",      hl.dsp.exec_cmd("waypaper"))
hl.bind(mainMod .. " + SHIFT + W", hl.dsp.exec_cmd("/usr/local/bin/bing-wallpaper --random"))
hl.bind(mainMod .. " + V",      hl.dsp.exec_cmd("cliphist list | rofi -dmenu -theme ~/.config/rofi/config.rasi | cliphist decode | wl-copy"))

-- Window State & Layout
hl.bind(mainMod .. " + Q",      hl.dsp.window.close())
hl.bind(mainMod .. " + C",      hl.dsp.window.close())
hl.bind(mainMod .. " + M",      hl.dsp.exec_cmd("hyprctl dispatch fullscreen 1"))
hl.bind(mainMod .. " + F",      hl.dsp.window.fullscreen())
hl.bind(mainMod .. " + T",      hl.dsp.window.float({ action = "toggle" }))
hl.bind(mainMod .. " + SHIFT + T", hl.dsp.exec_cmd("hyprctl dispatch pseudo"))
hl.bind(mainMod .. " + J",      hl.dsp.layout("togglesplit"))

-- Focus & Swap
hl.bind(mainMod .. " + SHIFT + CTRL + left",  hl.dsp.focus({ direction = "left" }))
hl.bind(mainMod .. " + SHIFT + CTRL + right", hl.dsp.focus({ direction = "right" }))
hl.bind(mainMod .. " + SHIFT + CTRL + up",    hl.dsp.focus({ direction = "up" }))
hl.bind(mainMod .. " + SHIFT + CTRL + down",  hl.dsp.focus({ direction = "down" }))

hl.bind(mainMod .. " + SHIFT + ALT + left",  hl.dsp.window.move({ direction = "left" }))
hl.bind(mainMod .. " + SHIFT + ALT + right", hl.dsp.window.move({ direction = "right" }))
hl.bind(mainMod .. " + SHIFT + ALT + up",    hl.dsp.window.move({ direction = "up" }))
hl.bind(mainMod .. " + SHIFT + ALT + down",  hl.dsp.window.move({ direction = "down" }))

-- Workspaces 1-10 + Bracket Cycling
hl.bind(mainMod .. " + bracketleft",  hl.dsp.exec_cmd("hyprctl dispatch workspace e-1"))
hl.bind(mainMod .. " + bracketright", hl.dsp.exec_cmd("hyprctl dispatch workspace e+1"))

for i = 1, 10 do
    local key = i % 10
    hl.bind(mainMod .. " + " .. key,         hl.dsp.focus({ workspace = i }))
    hl.bind(mainMod .. " + SHIFT + " .. key, hl.dsp.window.move({ workspace = i }))
end

-- Resize Active (binde)
hl.bind(mainMod .. " + ALT + right", hl.dsp.exec_cmd("hyprctl dispatch resizeactive 20 0"),  { locked = true, repeating = true })
hl.bind(mainMod .. " + ALT + down",  hl.dsp.exec_cmd("hyprctl dispatch resizeactive 0 20"),  { locked = true, repeating = true })
hl.bind(mainMod .. " + ALT + up",    hl.dsp.exec_cmd("hyprctl dispatch resizeactive 0 -20"), { locked = true, repeating = true })
hl.bind(mainMod .. " + ALT + left",  hl.dsp.exec_cmd("hyprctl dispatch resizeactive -20 0"), { locked = true, repeating = true })

-- Multimedia & Brightness Keys (SwayOSD with fallback)
hl.bind("XF86AudioRaiseVolume", hl.dsp.exec_cmd("swayosd-client --output-volume raise || wpctl set-volume -l 1.0 @DEFAULT_AUDIO_SINK@ 5%+"), { locked = true, repeating = true })
hl.bind("XF86AudioLowerVolume", hl.dsp.exec_cmd("swayosd-client --output-volume lower || wpctl set-volume @DEFAULT_AUDIO_SINK@ 5%-"),        { locked = true, repeating = true })
hl.bind("XF86AudioMute",        hl.dsp.exec_cmd("swayosd-client --output-volume mute-toggle || wpctl set-mute @DEFAULT_AUDIO_SINK@ toggle"),       { locked = true })
hl.bind("XF86AudioMicMute",     hl.dsp.exec_cmd("swayosd-client --input-volume mute-toggle || wpctl set-mute @DEFAULT_AUDIO_SOURCE@ toggle"),     { locked = true })
hl.bind("XF86MonBrightnessUp",  hl.dsp.exec_cmd("swayosd-client --brightness raise || brightnessctl set +5%"),                           { locked = true, repeating = true })
hl.bind("XF86MonBrightnessDown",hl.dsp.exec_cmd("swayosd-client --brightness lower || brightnessctl set 5%-"),                            { locked = true, repeating = true })
hl.bind("XF86AudioPlay",        hl.dsp.exec_cmd("playerctl play-pause"),                             { locked = true })
hl.bind("XF86AudioNext",        hl.dsp.exec_cmd("playerctl next"),                                   { locked = true })
hl.bind("XF86AudioPrev",        hl.dsp.exec_cmd("playerctl previous"),                               { locked = true })

-- Mouse Binds
hl.bind(mainMod .. " + mouse:272", hl.dsp.window.drag(),   { mouse = true })
hl.bind(mainMod .. " + mouse:273", hl.dsp.window.resize(), { mouse = true })
