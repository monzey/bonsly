-- Development layout
local desk = "python3 ~/.config/hypr/scripts/muk-desk.py "
local hostBindings = {
	agent = 'kitty --directory "$HOME/rg" --hold claude',
	conf = function()
		hl.dispatch(hl.dsp.focus({ workspace = "name:stories" }))
		if #hl.get_workspace_windows("name:stories") == 0 then
			hl.exec_cmd("firefox -P default --new-window https://github.com/orgs/rgsystemes/projects/24/views/42")
		end
	end,
	ia = false,
	monitorShortcut = false,
}

hl.bind("SUPER + CTRL + E", hl.dsp.exec_cmd(desk .. "expand"))
hl.bind("SUPER + CTRL + W", hl.dsp.exec_cmd(desk .. "browser"))

hl.bind("SUPER + CTRL + D", function()
	hl.dispatch(hl.dsp.focus({ workspace = "name:chatgpt" }))
	if #hl.get_workspace_windows("name:chatgpt") == 0 then
		hl.exec_cmd("chatgpt", { workspace = "name:chatgpt" })
	end
end, { description = "Open ChatGPT" })

local panelDisabled
local function deskConnected()
	return hl.get_monitor("DP-6") ~= nil and hl.get_monitor("DP-7") ~= nil and hl.get_monitor("DP-5") ~= nil
end

local function updatePanel()
	local docked = deskConnected()
	if panelDisabled ~= docked then
		panelDisabled = docked
		hl.monitor({ output = "eDP-1", disabled = docked, mode = "preferred", position = "0x0", scale = 1 })
	end
end

hl.on("monitor.added", updatePanel)
hl.on("monitor.removed", updatePanel)
hl.on("config.reloaded", updatePanel)
updatePanel()
hl.monitor({ output = "DP-6", mode = "preferred", position = "1920x0", scale = 1 })
hl.monitor({ output = "DP-7", mode = "preferred", position = "3840x0", scale = 1 })
hl.monitor({ output = "DP-5", mode = "preferred", position = "5760x-420", scale = 1, transform = 1 })

hl.workspace_rule({ workspace = "1", default_name = "web", monitor = "DP-7" })
hl.workspace_rule({ workspace = "3", default_name = "slack", monitor = "DP-5" })
hl.workspace_rule({ workspace = "name:chatgpt", monitor = "DP-6" })
hl.workspace_rule({ workspace = "7", default_name = "debugger", monitor = "DP-6" })
hl.workspace_rule({ workspace = "8", default_name = "test", monitor = "DP-7" })
hl.workspace_rule({ workspace = "name:stories", monitor = "DP-7" })
hl.workspace_rule({ workspace = "name:rg-claude", monitor = "DP-5" })
hl.workspace_rule({ workspace = "10", default_name = "monitor", monitor = "DP-6" })
hl.workspace_rule({ workspace = "name:agent", monitor = "DP-5" })

hl.window_rule({
	name = "muk-chatgpt-workspace",
	match = { class = "chatgpt" },
	workspace = "name:chatgpt silent",
})

hl.window_rule({
	name = "rg-claude-shortcuts",
	match = { class = "rg-claude" },
	no_shortcuts_inhibit = true,
})

-- Only inspect browser windows. The helper verifies the owning agent by PID.
hl.on("window.open", function(window)
	local class = window.class:lower()
	if class:find("chrom") or class:find("firefox") or class == "webkit" then
		hl.exec_cmd(desk .. "route " .. window.pid)
	end
end)

local function selectStartupWorkspaces()
	if deskConnected() then
		hl.dispatch(hl.dsp.focus({ workspace = "name:chatgpt" }))
		hl.dispatch(hl.dsp.focus({ workspace = 3 }))
		hl.dispatch(hl.dsp.focus({ workspace = 1 }))
	elseif #hl.get_monitors() == 1 and hl.get_monitor("eDP-1") then
		hl.dispatch(hl.dsp.focus({ workspace = 3 }))
	end
end

hl.on("hyprland.start", function()
	selectStartupWorkspaces()
	hl.exec_cmd("[workspace 3 silent] slack")
	hl.exec_cmd("[workspace name:chatgpt silent] chatgpt")
end)
