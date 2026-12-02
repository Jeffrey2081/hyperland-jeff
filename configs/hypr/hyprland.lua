-- Arch Linux + Hyprland Nordic / OneDark Configuration (Lua)
-- Native Hyprland 0.57.2 configuration with Apple-inspired polish & cross-OS workflows

local HOME = os.getenv("HOME") or ""

local ok_hw, hw = pcall(dofile, HOME .. "/.config/hypr/hardware.lua")
if not ok_hw or type(hw) ~= "table" then
    hw = { no_hardware_cursors = false, env = {} }
end

------------------
---- MONITORS ----
------------------

local ok_mon, monitors = pcall(dofile, HOME .. "/.config/hypr/monitors.lua")
if ok_mon and type(monitors) == "table" and #monitors > 0 then
    for _, m in ipairs(monitors) do
        hl.monitor({
            output   = m.name or "",
            mode     = m.mode or "preferred",
            position = m.position or "auto",
            scale    = m.scale or 1,
        })
    end
else
    hl.monitor({
        output   = "",
        mode     = "preferred",
        position = "auto",
        scale    = "auto",
    })
end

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
local function dir_exists(path)
    local f = io.open(path, "r")
    if f then f:close() return true end
    return false
end

local activeGtkTheme = dir_exists("/usr/share/themes/Nordic/index.theme") and "Nordic" or "Adwaita:dark"

hl.env("ELECTRON_OZONE_PLATFORM_HINT", "auto")
hl.env("GTK_THEME", activeGtkTheme)
hl.env("XCURSOR_THEME", "Layan-white-cursors")
hl.env("XCURSOR_SIZE", "24")
hl.env("HYPRCURSOR_THEME", "Layan-white-cursors")
hl.env("HYPRCURSOR_SIZE", "24")

if type(hw.env) == "table" then
    for k, v in pairs(hw.env) do
        hl.env(tostring(k), tostring(v))
    end
end

-------------------
---- AUTOSTART ----
-------------------

hl.on("hyprland.start", function ()
    hl.exec_cmd("dbus-update-activation-environment --systemd --all && systemctl --user import-environment WAYLAND_DISPLAY XDG_CURRENT_DESKTOP QT_QPA_PLATFORMTHEME GTK_THEME XCURSOR_THEME XCURSOR_SIZE HYPRCURSOR_THEME HYPRCURSOR_SIZE")
    hl.exec_cmd("gsettings set org.gnome.desktop.interface color-scheme 'prefer-dark' &")
    hl.exec_cmd("gsettings set org.gnome.desktop.interface gtk-theme \"$([ -d /usr/share/themes/Nordic ] && echo Nordic || echo adw-gtk3-dark)\" &")
    hl.exec_cmd("gsettings set org.gnome.desktop.interface icon-theme 'Papirus-Dark' &")
    hl.exec_cmd("gsettings set org.gnome.desktop.interface cursor-theme 'Layan-white-cursors' &")
    hl.exec_cmd("dconf write /org/gnome/desktop/interface/color-scheme \"'prefer-dark'\" &")
    hl.exec_cmd("/usr/lib/hyprpolkitagent &")
    hl.exec_cmd("hyprctl setcursor Layan-white-cursors 24 &")
    hl.exec_cmd("swayosd-server &")
    hl.exec_cmd("swaybg -i \"$HOME/Pictures/Wallpapers/bing/default.png\" -m fill &")
    hl.exec_cmd("/usr/local/bin/bing-wallpaper &")
    hl.exec_cmd("\"$HOME/.config/waybar/scripts/launch.sh\" &")
    hl.exec_cmd("systemctl --user reset-failed swaync.service 2>/dev/null; systemctl --user restart swaync.service 2>/dev/null || swaync &")
    hl.exec_cmd("hypridle &")
    hl.exec_cmd("nm-applet --indicator &")
    hl.exec_cmd("wl-paste --type text --watch cliphist store &")
    hl.exec_cmd("wl-paste --type image --watch cliphist store &")
    hl.exec_cmd("hyprctl plugin load \"$HOME/.local/share/hyprpm/hyprexpo/hyprexpo.so\" 2>/dev/null || true")
end)

-------------------
---- CORE CONFIG ----
-------------------

hl.config({
    input = {
        kb_layout    = "us",
        kb_variant   = "",
        kb_model     = "",
        kb_options   = "",
        kb_rules     = "",
        follow_mouse = 1,
        sensitivity  = 0,
        touchpad = {
            natural_scroll = true,
            tap_to_click   = true,
            drag_lock      = true,
        },
    },

    general = {
        gaps_in     = 6,
        gaps_out    = 12,
        border_size = 1,
        col = {
            active_border   = "rgba(81a1c188)",
            inactive_border = "rgba(4c566a33)",
        },
        layout        = "dwindle",
        allow_tearing = false,
    },

    decoration = {
        rounding         = 12,
        active_opacity   = 1.0,
        inactive_opacity = 0.94,

        shadow = {
            enabled      = true,
            range        = 24,
            render_power = 3,
            color        = 0x990d1117,
        },

        blur = {
            enabled           = true,
            size              = 7,
            passes            = 3,
            vibrancy          = 0.22,
            new_optimizations = true,
            xray              = false,
        },
    },

    animations = {
        enabled = true,
    },

    dwindle = {
        preserve_split = true,
    },

    master = {
        new_status = "master",
    },

    cursor = {
        no_hardware_cursors = hw.no_hardware_cursors == true,
    },

    misc = {
        background_color         = 0x1e222a,
        disable_hyprland_logo    = true,
        disable_splash_rendering = true,
        disable_autoreload       = false,
        force_default_wallpaper  = 0,
        mouse_move_enables_dpms  = true,
        key_press_enables_dpms   = true,
    },
})

--------------------
---- ANIMATIONS ----
--------------------

hl.curve("appleEase", { type = "bezier", points = { { 0.22, 1.0 }, { 0.36, 1.0 } } })
hl.curve("appleSoft", { type = "bezier", points = { { 0.16, 1.0 }, { 0.3, 1.0 } } })

hl.animation({ leaf = "windowsIn",   enabled = true, speed = 3.2, bezier = "appleEase", style = "popin 88%" })
hl.animation({ leaf = "windowsOut",  enabled = true, speed = 2.6, bezier = "appleEase", style = "popin 90%" })
hl.animation({ leaf = "windowsMove", enabled = true, speed = 3.2, bezier = "appleEase", style = "slide" })
hl.animation({ leaf = "workspaces",  enabled = true, speed = 3.6, bezier = "appleSoft", style = "slidefade 15%" })
hl.animation({ leaf = "fade",        enabled = true, speed = 2.8, bezier = "appleEase" })
hl.animation({ leaf = "layers",      enabled = true, speed = 2.6, bezier = "appleEase", style = "fade" })

----------------------
---- WINDOW RULES ----
----------------------

hl.window_rule({
    name           = "suppress-maximize-events",
    match          = { class = ".*" },
    suppress_event = "maximize",
})

hl.window_rule({
    name   = "float-pavucontrol",
    match  = { class = "^(pavucontrol|org\\.pulseaudio\\.pavucontrol)$" },
    float  = true,
    size   = "640 450",
    center = true,
})

hl.window_rule({
    name    = "volume-popup",
    match   = { class = "^(volume-popup)$" },
    float   = true,
    pin     = true,
    no_anim = true,
    size    = "240 56",
    move    = "(monitor_w-360) 34",
})

hl.window_rule({
    name    = "time-machine-popup",
    match   = { class = "^(time-machine)$" },
    float   = true,
    pin     = true,
    no_anim = true,
    move    = "(monitor_w-380) 34",
})

hl.window_rule({
    name    = "xray-inspector-window",
    match   = { class = "^(xray-inspector)$" },
    float   = true,
    size    = "780 520",
    center  = true,
    opacity = "0.94 0.88",
})

hl.window_rule({
    name    = "display-settings-window",
    match   = { class = "^(display-settings)$" },
    float   = true,
    size    = "350 280",
    center  = true,
    opacity = "0.94 0.90",
})

hl.window_rule({
    name   = "float-blueman",
    match  = { class = "^(blueman-manager)$" },
    float  = true,
    center = true,
})

hl.window_rule({
    name   = "float-waypaper",
    match  = { class = "^(waypaper)$" },
    float  = true,
    size   = "800 550",
    center = true,
})

hl.window_rule({
    name   = "float-nm-editor",
    match  = { class = "^(nm-connection-editor)$" },
    float  = true,
    center = true,
})

hl.window_rule({
    name   = "float-satty",
    match  = { class = "^(satty)$" },
    float  = true,
    center = true,
})

hl.window_rule({
    name  = "float-virt-manager",
    match = { class = "^(virt-manager)$" },
    float = true,
})

hl.window_rule({
    name    = "alacritty-opacity",
    match   = { class = "^(Alacritty)$" },
    opacity = "0.88 0.78",
})

-- Instant Scratchpad Drawers (special:terminal & special:monitor)
hl.window_rule({
    name      = "scratchpad-terminal-rule",
    match     = { class = "^(scratchpad-term)$" },
    float     = true,
    size      = "80% 75%",
    center    = true,
    workspace = "special:terminal",
    opacity   = "0.90 0.84",
})

hl.window_rule({
    name      = "scratchpad-monitor-rule",
    match     = { class = "^(scratchpad-btop)$" },
    float     = true,
    size      = "80% 75%",
    center    = true,
    workspace = "special:monitor",
    opacity   = "0.90 0.84",
})

-- Quick Look Sushi preview dialog
hl.window_rule({
    name   = "sushi-quick-look",
    match  = { class = "^(org\\.gnome\\.NautilusPreviewer)$" },
    float  = true,
    center = true,
})

---------------------
---- LAYER RULES ----
---------------------

for _, ns in ipairs({
    "waybar",
    "swayosd",
    "rofi",
    "swaync-control-center",
    "swaync-notification-window",
}) do
    hl.layer_rule({
        name         = "blur-" .. ns,
        match        = { namespace = ns },
        blur         = true,
        ignore_alpha = 0.2,
    })
end

---------------------
---- KEYBINDINGS ----
---------------------

local mainMod     = "SUPER"
local terminal    = "alacritty --working-directory \"$HOME\""
local fileManager = "thunar"
local rofiCfg     = HOME .. "/.config/rofi/config.rasi"
local menu        = "rofi -show drun -config \"" .. rofiCfg .. "\""

local function toggle_scratchpad(ws_name, app_class, cmd)
    local exists = false
    for _, win in ipairs(hl.get_windows()) do
        if win.class == app_class then
            exists = true
            break
        end
    end
    if not exists then
        hl.exec_cmd(cmd)
    end
    hl.dispatch(hl.dsp.workspace.toggle_special(ws_name))
end

-- Apps & System
hl.bind(mainMod .. " + X",               hl.dsp.exec_cmd(terminal))
hl.bind(mainMod .. " + Return",          hl.dsp.exec_cmd(terminal))
hl.bind(mainMod .. " + ALT + C",         hl.dsp.exec_cmd("code"))
hl.bind(mainMod .. " + E",               hl.dsp.exec_cmd(fileManager))
hl.bind(mainMod .. " + P",               hl.dsp.exec_cmd("/usr/local/bin/display-settings"))
hl.bind(mainMod .. " + R",               hl.dsp.exec_cmd(menu))
hl.bind(mainMod .. " + Space",           hl.dsp.exec_cmd(menu))
hl.bind(mainMod .. " + B",               hl.dsp.exec_cmd("chromium"))
hl.bind(mainMod .. " + V",               hl.dsp.exec_cmd("cliphist list | rofi -dmenu -config \"" .. rofiCfg .. "\" | cliphist decode | wl-copy"))
hl.bind(mainMod .. " + W",               hl.dsp.exec_cmd("waypaper"))
hl.bind(mainMod .. " + SHIFT + W",       hl.dsp.exec_cmd("/usr/local/bin/bing-wallpaper --random"))
hl.bind(mainMod .. " + ESCAPE",          hl.dsp.exec_cmd("hyprctl reload"))
hl.bind(mainMod .. " + SHIFT + P",       hl.dsp.exec_cmd("killall -SIGUSR1 waybar"))
hl.bind(mainMod .. " + SHIFT + L",       hl.dsp.exec_cmd("hyprlock"))
hl.bind(mainMod .. " + SHIFT + SLASH",   hl.dsp.exec_cmd("/usr/local/bin/desktop-xray"))
hl.bind(mainMod .. " + N",               hl.dsp.exec_cmd("swaync-client -t -sw"))
hl.bind(mainMod .. " + PRINT",           hl.dsp.exec_cmd("mkdir -p \"$HOME/Pictures/Screenshots\" && grim -g \"$(slurp)\" - | satty -f - -o \"$HOME/Pictures/Screenshots/screenshot-$(date +%F_%H-%M-%S).png\""))
hl.bind("Print",                         hl.dsp.exec_cmd("mkdir -p \"$HOME/Pictures/Screenshots\" && grim \"$HOME/Pictures/Screenshots/screenshot-$(date +%F_%H-%M-%S).png\""))
hl.bind("CTRL + SHIFT + ESCAPE",         hl.dsp.exec_cmd("/usr/local/bin/powermenu"))

-- Cross-OS Features: Mission Control Overview, Scratchpad Drawers, Tiling Toggle
hl.bind(mainMod .. " + TAB", function ()
    for _, p in ipairs(hl.get_loaded_plugins()) do
        if p.name and p.name:lower():find("hyprexpo") then
            hl.exec_cmd("hyprctl dispatch 'hyprexpo:expo toggle'")
            return
        end
    end
    hl.exec_cmd("rofi -show window -config \"" .. rofiCfg .. "\"")
end)

hl.bind(mainMod .. " + grave", function ()
    toggle_scratchpad("terminal", "scratchpad-term", "alacritty --class scratchpad-term --working-directory \"$HOME\"")
end)

hl.bind(mainMod .. " + SHIFT + B", function ()
    toggle_scratchpad("monitor", "scratchpad-btop", "alacritty --class scratchpad-btop --working-directory \"$HOME\" -e btop")
end)

hl.bind(mainMod .. " + SHIFT + M", function ()
    local cur = hl.get_config("general.layout")
    local next_layout = (cur == "dwindle") and "master" or "dwindle"
    hl.config({ general = { layout = next_layout } })
    hl.exec_cmd("notify-send -t 1800 'Hyprland Layout' 'Switched layout to " .. next_layout .. "'")
end)

-- Window State & Layout
hl.bind(mainMod .. " + Q",               hl.dsp.window.close())
hl.bind(mainMod .. " + C",               hl.dsp.window.close())
hl.bind(mainMod .. " + M",               hl.dsp.window.fullscreen(1))
hl.bind(mainMod .. " + F",               hl.dsp.window.fullscreen(0))
hl.bind(mainMod .. " + T",               hl.dsp.window.float({ action = "toggle" }))
hl.bind(mainMod .. " + SHIFT + T",       hl.dsp.window.pseudo())
hl.bind(mainMod .. " + J",               hl.dsp.layout("togglesplit"))

-- Focus & Swap
hl.bind(mainMod .. " + SHIFT + CTRL + left",  hl.dsp.focus({ direction = "left" }))
hl.bind(mainMod .. " + SHIFT + CTRL + down",  hl.dsp.focus({ direction = "down" }))
hl.bind(mainMod .. " + SHIFT + CTRL + up",    hl.dsp.focus({ direction = "up" }))
hl.bind(mainMod .. " + SHIFT + CTRL + right", hl.dsp.focus({ direction = "right" }))

hl.bind(mainMod .. " + SHIFT + ALT + left",   hl.dsp.window.swap({ direction = "left" }))
hl.bind(mainMod .. " + SHIFT + ALT + down",   hl.dsp.window.swap({ direction = "down" }))
hl.bind(mainMod .. " + SHIFT + ALT + up",     hl.dsp.window.swap({ direction = "up" }))
hl.bind(mainMod .. " + SHIFT + ALT + right",  hl.dsp.window.swap({ direction = "right" }))

-- Workspaces 1-10 + Bracket Cycling
hl.bind(mainMod .. " + bracketleft",     hl.dsp.focus({ workspace = "e-1" }))
hl.bind(mainMod .. " + bracketright",    hl.dsp.focus({ workspace = "e+1" }))

for i = 1, 10 do
    local key = i % 10
    hl.bind(mainMod .. " + " .. key,          hl.dsp.focus({ workspace = i }))
    hl.bind(mainMod .. " + SHIFT + " .. key,  hl.dsp.window.move({ workspace = i }))
end

-- Move & Resize Active Window
hl.bind(mainMod .. " + ALT + right",     hl.dsp.window.resize({ x = 20,  y = 0 }),   { repeating = true })
hl.bind(mainMod .. " + ALT + down",      hl.dsp.window.resize({ x = 0,   y = 20 }),  { repeating = true })
hl.bind(mainMod .. " + ALT + up",        hl.dsp.window.resize({ x = 0,   y = -20 }), { repeating = true })
hl.bind(mainMod .. " + ALT + left",      hl.dsp.window.resize({ x = -20, y = 0 }),   { repeating = true })

hl.bind(mainMod .. " + SHIFT + right",   hl.dsp.window.resize({ x = -20, y = 0 }),   { repeating = true })
hl.bind(mainMod .. " + SHIFT + down",    hl.dsp.window.resize({ x = 0,   y = -20 }), { repeating = true })
hl.bind(mainMod .. " + SHIFT + up",      hl.dsp.window.resize({ x = 0,   y = 20 }),  { repeating = true })
hl.bind(mainMod .. " + SHIFT + left",    hl.dsp.window.resize({ x = 20,  y = 0 }),   { repeating = true })

hl.bind(mainMod .. " + left",            hl.dsp.window.move({ direction = "left" }),  { repeating = true })
hl.bind(mainMod .. " + down",            hl.dsp.window.move({ direction = "down" }),  { repeating = true })
hl.bind(mainMod .. " + up",              hl.dsp.window.move({ direction = "up" }),    { repeating = true })
hl.bind(mainMod .. " + right",           hl.dsp.window.move({ direction = "right" }), { repeating = true })

-- Multimedia & Brightness Keys (SwayOSD with fallback)
hl.bind("XF86AudioRaiseVolume",  hl.dsp.exec_cmd("swayosd-client --output-volume raise || wpctl set-volume -l 1.0 @DEFAULT_AUDIO_SINK@ 5%+"), { locked = true, repeating = true })
hl.bind("XF86AudioLowerVolume",  hl.dsp.exec_cmd("swayosd-client --output-volume lower || wpctl set-volume @DEFAULT_AUDIO_SINK@ 5%-"),      { locked = true, repeating = true })
hl.bind("XF86AudioMute",         hl.dsp.exec_cmd("swayosd-client --output-volume mute-toggle || wpctl set-mute @DEFAULT_AUDIO_SINK@ toggle"), { locked = true })
hl.bind("XF86AudioMicMute",      hl.dsp.exec_cmd("swayosd-client --input-volume mute-toggle || wpctl set-mute @DEFAULT_AUDIO_SOURCE@ toggle"), { locked = true })
hl.bind("XF86MonBrightnessUp",   hl.dsp.exec_cmd("swayosd-client --brightness raise || brightnessctl set +5%"),  { locked = true, repeating = true })
hl.bind("XF86MonBrightnessDown", hl.dsp.exec_cmd("swayosd-client --brightness lower || brightnessctl set 5%-"),  { locked = true, repeating = true })
hl.bind("XF86AudioPlay",         hl.dsp.exec_cmd("playerctl play-pause"), { locked = true })
hl.bind("XF86AudioNext",         hl.dsp.exec_cmd("playerctl next"),       { locked = true })
hl.bind("XF86AudioPrev",         hl.dsp.exec_cmd("playerctl previous"),   { locked = true })

-- Mouse Binds
hl.bind(mainMod .. " + mouse:272", hl.dsp.window.drag(),   { mouse = true })
hl.bind(mainMod .. " + mouse:273", hl.dsp.window.resize(), { mouse = true })
