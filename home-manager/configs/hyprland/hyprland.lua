-- Hyprland config — Lua (0.55+)
-- https://wiki.hypr.land/Configuring/Start/

-- Monitor and workspace layout is supplied by the Home Manager host profile.

---------------------
---- MY PROGRAMS ----
---------------------

local terminal = "kitty"
local fileManager = "nnn"
local menu = "greninja launcher"

-------------------
---- AUTOSTART ----
-------------------

hl.on("hyprland.start", function()
	local startPortals = "dbus-update-activation-environment --systemd WAYLAND_DISPLAY XDG_CURRENT_DESKTOP"
		.. " && systemctl --user restart xdg-desktop-portal-hyprland.service xdg-desktop-portal.service"
	if portalStartupService then
		startPortals = startPortals .. " && systemctl --user start " .. portalStartupService
	end
	hl.exec_cmd(startPortals)
	hl.exec_cmd("systemctl --user restart greninja-wallpaper.service greninja.service")
	hl.exec_cmd("hyprctl setcursor Bibata 24")
	hl.exec_cmd("watch-dev-sets")
	hl.exec_cmd("[workspace 1 silent] firefox -P default")
	local debugUrl = os.getenv("BONSLY_DEBUG_URL")
	if debugUrl and debugUrl ~= "" then
		hl.exec_cmd(
			"[workspace 8 silent] chromium --remote-debugging-port=9222 --auto-open-devtools-for-tabs " .. debugUrl
		)
	end
	hl.exec_cmd("[workspace 10 silent] " .. terminal .. " btop")
end)

-------------------------------
---- ENVIRONMENT VARIABLES ----
-------------------------------

hl.env("XCURSOR_SIZE", "24")
hl.env("HYPRCURSOR_SIZE", "24")

-----------------------
---- LOOK AND FEEL ----
-----------------------

hl.config({
	binds = {
		hide_special_on_workspace_change = true,
	},

	general = {
		gaps_in = 5,
		gaps_out = 10,

		border_size = 0,

		col = {
			active_border = { colors = { "rgba(45faffee)", "rgba(7acee8dd)", "rgba(47738aee)" }, angle = 31 },
			inactive_border = "rgba(243b4e99)",
		},

		resize_on_border = false,
		allow_tearing = false,
		layout = "dwindle",
	},

	decoration = {
		rounding = 0,
		active_opacity = 1.0,
		inactive_opacity = 0.88,

		shadow = {
			enabled = false,
			range = 12,
			render_power = 3,
			color = "rgba(040c17cc)",
		},

		blur = {
			enabled = true,
			size = 5,
			passes = 3,
			vibrancy = 0.1696,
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

	misc = {
		force_default_wallpaper = 1,
		disable_hyprland_logo = true,
		mouse_move_enables_dpms = true,
		key_press_enables_dpms = true,
	},

	ecosystem = {
		no_update_news = true,
	},
})

--------------------
---- ANIMATIONS ----
--------------------

hl.curve("myBezier", { type = "bezier", points = { { 0.05, 0.9 }, { 0.1, 1.05 } } })

hl.animation({ leaf = "windows", enabled = true, speed = 3, bezier = "myBezier" })
hl.animation({ leaf = "windowsIn", enabled = true, speed = 3, bezier = "myBezier", style = "slide" })
hl.animation({ leaf = "windowsOut", enabled = true, speed = 3, bezier = "default", style = "popin 80%" })
hl.animation({ leaf = "windowsMove", enabled = true, speed = 3, bezier = "myBezier" })
hl.animation({ leaf = "border", enabled = true, speed = 10, bezier = "default" })
hl.animation({ leaf = "borderangle", enabled = true, speed = 8, bezier = "default" })
hl.animation({ leaf = "fade", enabled = true, speed = 7, bezier = "default" })
hl.animation({ leaf = "workspaces", enabled = true, speed = 3, bezier = "default" })

hl.layer_rule({ name = "greninja-no-anim", match = { namespace = "^greninja.*" }, no_anim = true })

---------------
---- INPUT ----
---------------

hl.config({
	input = {
		kb_layout = "fr",
		kb_options = "",
		kb_variant = "",
		kb_model = "",
		kb_rules = "",

		follow_mouse = 1,
		sensitivity = 0,

		touchpad = {
			natural_scroll = false,
		},
	},
})

hl.device({
	name = "epic-mouse-v1",
	sensitivity = -0.5,
})

---------------------
---- KEYBINDINGS ----
---------------------

local mainMod = "SUPER"
local hostBindings = hostBindings or {}

-- Neovide / project workflow
hl.bind(mainMod .. " + SHIFT + N", hl.dsp.exec_cmd("greninja-openvide open"))
hl.bind(mainMod .. " + N", hl.dsp.exec_cmd("openvide --toggle-tool editor"))
hl.bind(mainMod .. " + G", hl.dsp.exec_cmd("openvide --toggle-tool lazygit"))
hl.bind(mainMod .. " + X", hl.dsp.exec_cmd("openvide --toggle-tool terminal"))
hl.bind(mainMod .. " + CTRL + O", hl.dsp.exec_cmd("greninja-openvide switch"))
hl.bind(mainMod .. " + CTRL + A", hl.dsp.exec_cmd("greninja-scene"))
hl.bind(mainMod .. " + SHIFT + R", hl.dsp.exec_cmd("update-with-notifications"))

-- Basic
hl.bind(mainMod .. " + RETURN", hl.dsp.exec_cmd(terminal))
hl.bind(mainMod .. " + Q", hl.dsp.window.close())
hl.bind(mainMod .. " + SHIFT + E", hl.dsp.exit())
hl.bind(mainMod .. " + E", hl.dsp.exec_cmd(fileManager))
hl.bind(mainMod .. " + F", hl.dsp.window.fullscreen())
hl.bind(mainMod .. " + V", hl.dsp.window.float({ action = "toggle" }))
hl.bind(mainMod .. " + SPACE", hl.dsp.exec_cmd(menu))
hl.bind(mainMod .. " + SHIFT + SPACE", hl.dsp.exec_cmd("greninja-workspace-create"))
hl.bind(mainMod .. " + P", hl.dsp.window.pseudo())
hl.bind(mainMod .. " + SHIFT + BACKSPACE", hl.dsp.exec_cmd("greninja lock"))
hl.bind(mainMod .. " + S", hl.dsp.exec_cmd("hyprshot -m region --clipboard-only"))
hl.bind(mainMod .. " + SHIFT + S", hl.dsp.exec_cmd("greninja system"))

-- Move focus (azerty-friendly: J=left M=right L=up K=down)
hl.bind(mainMod .. " + J", hl.dsp.focus({ direction = "left" }))
hl.bind(mainMod .. " + M", hl.dsp.focus({ direction = "right" }))
hl.bind(mainMod .. " + L", hl.dsp.focus({ direction = "up" }))
hl.bind(mainMod .. " + K", hl.dsp.focus({ direction = "down" }))

-- Switch workspaces
hl.bind(mainMod .. " + CTRL + J", hl.dsp.focus({ workspace = 1 }))
hl.bind(mainMod .. " + CTRL + N", hl.dsp.focus({ workspace = 3 }))
if hostBindings.ia ~= false then
	hl.bind(mainMod .. " + CTRL + P", hostBindings.ia or hl.dsp.focus({ workspace = 4 }))
end
hl.bind(mainMod .. " + CTRL + Z", hl.dsp.exec_cmd("~/.config/hypr/scripts/debug-focus.sh"))
hl.bind(mainMod .. " + CTRL + S", hostBindings.conf or hl.dsp.focus({ workspace = 9 }))
if hostBindings.monitorShortcut ~= false then
	hl.bind(mainMod .. " + CTRL + B", hl.dsp.focus({ workspace = 10 }))
end
hl.bind(mainMod .. " + CTRL + I", function()
	local workspace = "name:agent"
	hl.dispatch(hl.dsp.focus({ workspace = workspace }))
	if #hl.get_workspace_windows(workspace) == 0 then
		hl.exec_cmd(hostBindings.agent, { workspace = workspace })
	end
end, { description = "Open the agent workspace" })

-- Move windows
hl.bind(mainMod .. " + SHIFT + J", hl.dsp.window.move({ direction = "left" }))
hl.bind(mainMod .. " + SHIFT + M", hl.dsp.window.move({ direction = "right" }))
hl.bind(mainMod .. " + SHIFT + K", hl.dsp.window.move({ direction = "down" }))
hl.bind(mainMod .. " + SHIFT + L", hl.dsp.window.move({ direction = "up" }))

-- Move active window to workspace
for i = 1, 9 do
	hl.bind(mainMod .. " + SHIFT + " .. i, hl.dsp.window.move({ workspace = i }))
end
hl.bind(mainMod .. " + SHIFT + 0", hl.dsp.window.move({ workspace = 10 }))

-- Scroll through workspaces
hl.bind(mainMod .. " + mouse_down", hl.dsp.focus({ workspace = "e+1" }))
hl.bind(mainMod .. " + mouse_up", hl.dsp.focus({ workspace = "e-1" }))

-- Move / resize with mouse
hl.bind(mainMod .. " + mouse:272", hl.dsp.window.drag(), { mouse = true })
hl.bind(mainMod .. " + mouse:273", hl.dsp.window.resize(), { mouse = true })

-- Volume / brightness (repeating + locked)
hl.bind(
	"XF86AudioRaiseVolume",
	hl.dsp.exec_cmd("greninja-osd vol-up"),
	{ locked = true, repeating = true }
)
hl.bind(
	"XF86AudioLowerVolume",
	hl.dsp.exec_cmd("greninja-osd vol-down"),
	{ locked = true, repeating = true }
)
hl.bind(
	"XF86AudioMute",
	hl.dsp.exec_cmd("greninja-osd vol-mute"),
	{ locked = true, repeating = true }
)
hl.bind(
	"XF86AudioMicMute",
	hl.dsp.exec_cmd("wpctl set-mute @DEFAULT_AUDIO_SOURCE@ toggle"),
	{ locked = true, repeating = true }
)
hl.bind(
	"XF86MonBrightnessUp",
	hl.dsp.exec_cmd("greninja-osd bright-up"),
	{ locked = true, repeating = true }
)
hl.bind(
	"XF86MonBrightnessDown",
	hl.dsp.exec_cmd("greninja-osd bright-down"),
	{ locked = true, repeating = true }
)

-- Playerctl
hl.bind("XF86AudioNext", hl.dsp.exec_cmd("playerctl next"), { locked = true })
hl.bind("XF86AudioPause", hl.dsp.exec_cmd("playerctl play-pause"), { locked = true })
hl.bind("XF86AudioPlay", hl.dsp.exec_cmd("playerctl play-pause"), { locked = true })
hl.bind("XF86AudioPrev", hl.dsp.exec_cmd("playerctl previous"), { locked = true })

-- Custom
hl.bind("SUPER + TAB", hl.dsp.exec_cmd("greninja spaces"))

--------------------------------
---- WINDOWS AND WORKSPACES ----
--------------------------------

-- Window rules
hl.window_rule({
	name = "openvide-shortcuts",
	match = { class = "openvide-(lazygit|terminal)-.*" },
	no_shortcuts_inhibit = true,
})

hl.window_rule({
	match = { title = "fzf-float" },
	float = true,
	center = true,
})

hl.window_rule({
	match = { class = "swayimg.*" },
	float = true,
	center = true,
})

hl.window_rule({
	match = { class = "chromium", title = "DevTools" },
	workspace = "7 silent",
})

hl.window_rule({
	match = { class = "Google-chrome", title = "DevTools" },
	workspace = "7 silent",
})

hl.window_rule({
	match = { class = ".*" },
	suppress_event = "maximize",
})
