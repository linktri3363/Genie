--------------------------------------------------------------------------------------------------
-- ui.lua - Genie's click panel. Same look and controls as MacroBuilder, AutoControl and bluGuide.
-- By Linktri.
--
-- Every button runs the same //genie command you could type, so the panel and the chat commands
-- always do exactly the same thing. Toggles light up when they're on.
-- Drag the title bar to move it. [?] hides the help box, [X] closes the panel.
--------------------------------------------------------------------------------------------------
local texts  = require('texts')
local images = require('images')

local UI = {}

local PAD, GAP = 8, 4
local ROW_H, LINE_H = 22, 16
local COLS = 4
local W = 428
local INNER = W - 2 * PAD
local DETAIL_H = 36
local HELP_H = 70

local C = {
	window = {225, 16, 20, 28}, bar = {255, 34, 42, 60}, button = {255, 46, 56, 78}, hover = {255, 72, 88, 120},
	active = {255, 74, 96, 140}, slot = {255, 28, 34, 46}, header = {255, 38, 48, 66}, help = {230, 26, 32, 44},
	go = {255, 52, 96, 64}, stop = {255, 110, 52, 52},
}
local WHITE, DIM, GOLD = '\\cs(235,235,235)', '\\cs(150,160,180)', '\\cs(255,210,110)'
local GREEN, RED, GREY = '\\cs(110,255,110)', '\\cs(255,110,110)', '\\cs(120,124,132)'

local cfg
local widgets, by_id = {}, {}
local state = {open = false, hovered = nil, drag = nil, pressed = false}
local Y_DETAIL, Y_HELP = 0, 0

local function run(cmd) windower.send_command('genie ' .. cmd) end
local function save() pcall(function() settings:save('all') end) end

--------------------------------------------------------------------------------------------------
-- Game state (Genie keeps these as globals)
--------------------------------------------------------------------------------------------------
local function in_nyzul() return currentZone == 77 end
local function lamp_floor() return lampFloorDetected or simultaneous_floor or solver_active end
local function kill_floor() return eliminate_all_floor or specified_enemies_floor end
local function party_names_raw()
	local names = {}
	local party = windower.ffxi.get_party() or {}
	for _, k in ipairs({'p0', 'p1', 'p2', 'p3', 'p4', 'p5'}) do
		local m = party[k]
		if m and m.name and m.name ~= '' then names[#names + 1] = m.name end
	end
	return names
end
local function party_names() return party_names_raw() end
-- What runner cell k holds right now: {name = 'Linktri'} or {none = true} or nil (empty).
local function runner_cell(k)
	local names = party_names()
	if names[k] then return {name = names[k]} end
	if k == #names + 1 then return {none = true} end
	return nil
end
local function my_name() local p = windower.ffxi.get_player(); return p and p.name or nil end
local function is_runner(name) return rune_runner_name and name and rune_runner_name:lower() == name:lower() end

--------------------------------------------------------------------------------------------------
-- The buttons. Each one: label, the //genie command it runs, a hover description, and (optional)
-- `on` (lit up), `ready` (white text when it makes sense right now, grey otherwise), `color`.
--------------------------------------------------------------------------------------------------
local SECTIONS = {
	{title = 'Automation', rows = {
		{
			{id = 'auto', text = 'Auto-solve', cmd = 'auto', on = function() return auto_solve end,
				desc = 'Solve lamp floors by themselves as soon as the objective shows up. Saved per character.'},
			{id = 'autocert', text = 'Auto-certify', cmd = 'autocertify', on = function() return autocertify_enabled end,
				desc = 'Poke the certification lamp when another of your characters sends Certify. Turns back on when Genie loads.'},
			{id = 'debug', text = 'Debug', cmd = 'debug', on = function() return debugmode end,
				desc = 'Extra chat messages, and shows the Debug tools row below.'},
			{id = 'settings', text = 'Settings', cmd = 'settings',
				desc = 'Print every setting for this character in chat.'},
		},
		{
			{id = 'w_nm', text = 'Warp: NM', cmd = 'warp nm', on = function() return auto_warp_nm end,
				desc = 'Eliminate Enemy Leader floors: warp to the NM as soon as it\'s found.'},
			{id = 'w_all', text = 'Warp: All', cmd = 'warp all', on = function() return auto_warp_all end,
				desc = 'Eliminate All Enemies floors: warp to each enemy in turn as you kill them.'},
			{id = 'w_fam', text = 'Warp: Family', cmd = 'warp family', on = function() return auto_warp_family end,
				desc = 'Eliminate Specified Enemies floors: warp to each mob of the target family.'},
			{id = 'w_one', text = 'Warp: Single', cmd = 'warp single', on = function() return auto_warp_single end,
				desc = 'Eliminate Specified Enemy floors: warp to the "Impossible to gauge" target once found.'},
		},
	}},
	{title = 'Lamps', rows = {
		{
			{id = 'solve', text = 'Solve', cmd = 'solve', color = C.go, ready = function() return in_nyzul() and not solver_active end,
				desc = 'Start the lamp solver now (order, all, and certification lamps).'},
			{id = 'pause', text = 'Pause', cmd = 'pause', on = function() return solver_paused end,
				ready = function() return solver_active and not solver_paused end,
				desc = 'Pause the solver. It also pauses by itself during combat.'},
			{id = 'resume', text = 'Resume', cmd = 'resume', ready = function() return solver_active and solver_paused end,
				desc = 'Carry on solving after a pause.'},
			{id = 'cancel', text = 'Cancel', cmd = 'cancel', color = C.stop, ready = function() return solver_active or simultaneous_floor end,
				desc = 'Stop the solver completely.'},
		},
		{
			{id = 'certify', text = 'Certify', span = 2, cmd = 'certify', ready = function() return in_nyzul() end,
				desc = 'Tell every one of your characters to poke the certification lamp (this one too).'},
			{id = 'poke', text = 'Nearest', span = 2, cmd = 'poke', ready = function() return lamp_floor() end,
				desc = 'Poke the lamp closest to you.'},
			{id = 'poke_a', text = 'A', cmd = 'poke a', ready = function() return lamp_floor() end, desc = 'Poke lamp A.'},
			{id = 'poke_b', text = 'B', cmd = 'poke b', ready = function() return lamp_floor() end, desc = 'Poke lamp B.'},
			{id = 'poke_c', text = 'C', cmd = 'poke c', ready = function() return lamp_floor() end, desc = 'Poke lamp C.'},
			{id = 'poke_d', text = 'D', cmd = 'poke d', ready = function() return lamp_floor() end, desc = 'Poke lamp D.'},
			{id = 'poke_e', text = 'E', cmd = 'poke e', ready = function() return lamp_floor() end, desc = 'Poke lamp E.'},
		},
	}},
	{title = 'Rune of Transfer', rows = {
		{
			{id = 'm_up', text = 'Mode: Up', cmd = 'mode up', on = function() return rune_mode == 'up' end,
				desc = 'When the floor is done, the runner takes everyone up to the next floor. Sent to all your characters.'},
			{id = 'm_exit', text = 'Mode: Exit', cmd = 'mode exit', on = function() return rune_mode == 'exit' end,
				desc = 'When the floor is done, the runner leaves Nyzul Isle. Sent to all your characters.'},
			{id = 'runnow', text = 'Run now', cmd = 'runnow', ready = function() return is_runner(my_name()) end,
				desc = 'Click the Rune of Transfer right now. Only works on the runner.'},
			{id = 'runtest', text = 'Run test', cmd = 'runtest',
				desc = 'Every one of your characters says in chat whether it is the runner. Good check before a run.'},
		},
		'party',   -- filled in with your party's names: click one to make them the runner
	}},
	{title = 'Find & warp', rows = {
		{
			{id = 'next', text = 'Next mob', cmd = 'next', ready = function() return kill_floor() end,
				desc = 'Warp to the closest living enemy. Eliminate All / Specified Enemies floors only.'},
			{id = 'gotonm', text = 'Go to NM', cmd = 'nm', ready = function() return in_nyzul() end,
				desc = 'Warp to the floor NM.'},
			{id = 'findnm', text = 'Find NM', cmd = 'findnm', ready = function() return in_nyzul() end,
				desc = 'Find the NM and say where it is, without warping.'},
			{id = 'scan', text = 'List NMs', cmd = 'scan', desc = 'List the Nyzul NMs loaded near you.'},
		},
		{
			{id = 'wsnm', text = 'WS find NM', cmd = 'wsnm', ready = function() return in_nyzul() end,
				desc = 'Find the NM with widescan (fast, whole floor).'},
			{id = 'wsgo', text = 'WS go to NM', cmd = 'wsgo', ready = function() return in_nyzul() end,
				desc = 'Find the NM with widescan, then warp to it.'},
			{id = 'wscount', text = 'WS count', cmd = 'wscount', ready = function() return in_nyzul() end,
				desc = 'List every enemy widescan can see, with level and position.'},
			{id = 'rescan', text = 'Rescan', cmd = 'rescan', ready = function() return in_nyzul() end,
				desc = 'Clear the widescan list and scan again. Use it if the enemy list looks wrong.'},
		},
	}},
	{title = 'Tools', rows = {
		{
			{id = 'release', text = 'Unstick', cmd = 'release',
				desc = 'Close a stuck NPC menu and free your character. Doesn\'t always work.'},
			{id = 'save', text = 'Save', cmd = 'save', desc = 'Save all settings to disk now.'},
			{id = 'nmlist', text = 'NM indices', cmd = 'nmlist',
				desc = 'Show which NM entity indices were found in the game data, and which are missing.'},
			{id = 'help', text = 'Chat help', cmd = 'help', desc = 'Print the typed command list in chat.'},
		},
		{debug = true,
			{id = 'scanall', text = 'Scan all', cmd = 'scan all', desc = 'Debug: list every NPC entity near you.'},
			{id = 'loglamps', text = 'Log lamps', cmd = 'loglamps ui', desc = 'Debug: write every lamp\'s state to the log.'},
			{id = 'capture', text = 'Capture 8s', cmd = 'capture ui 8', desc = 'Debug: log packets to data/packet_capture.log for 8 seconds.'},
		},
	}},
}
local RUNNER_CELLS = 8   -- up to 6 party names + [No runner]
local buttons = {}       -- id -> button def

--------------------------------------------------------------------------------------------------
-- Widgets
--------------------------------------------------------------------------------------------------
local function origin() return cfg.x, cfg.y end
local function text_settings(x, y)
	return {pos = {x = x, y = y}, bg = {visible = false}, flags = {draggable = false},
		text = {font = 'Consolas', size = cfg.font_size, red = 235, green = 235, blue = 235,
			stroke = {width = 1, alpha = 160, red = 0, green = 0, blue = 0}}}
end

local function add(id, x, y, w, h, opts)
	opts = opts or {}
	local ox, oy = origin()
	local wdg = {id = id, x = x, y = y, w = w, h = h, color = opts.color or C.button, on_click = opts.on_click,
		text_dy = opts.text_dy or 3, section = opts.section, debug_only = opts.debug_only}
	wdg.box = images.new({pos = {x = ox + x, y = oy + y}, size = {width = w, height = h}, draggable = false,
		color = {alpha = wdg.color[1], red = wdg.color[2], green = wdg.color[3], blue = wdg.color[4]}, texture = {fit = false}})
	if opts.label ~= false then wdg.label = texts.new(opts.text or '', text_settings(ox + x + 4, oy + y + wdg.text_dy)) end
	widgets[#widgets + 1] = wdg
	by_id[id] = wdg
	return wdg
end

local function set_color(wdg, c) wdg.box:color(c[2], c[3], c[4]); wdg.box:alpha(c[1]) end
local function place_widgets()
	local ox, oy = origin()
	for _, wdg in ipairs(widgets) do
		wdg.box:pos(ox + wdg.x, oy + wdg.y)
		if wdg.label then wdg.label:pos(ox + wdg.x + 4, oy + wdg.y + wdg.text_dy) end
	end
end

local function chars(width) return math.floor((width - 8) / (0.75 * cfg.font_size)) end
local function short(s, n) return #s <= n and s or (s:sub(1, n - 1) .. '~') end
local function centered(s, width)
	local n = chars(width)
	s = short(s, n)
	return string.rep(' ', math.floor((n - #s) / 2)) .. s
end

local function wrap(s, n, max_lines)
	local lines, cur = {}, ''
	for word in s:gmatch('%S+') do
		if #cur > 0 and #cur + 1 + #word > n then lines[#lines + 1] = cur; cur = word
		else cur = (#cur > 0 and (cur .. ' ') or '') .. word end
	end
	lines[#lines + 1] = cur
	if #lines > max_lines then
		lines[max_lines] = lines[max_lines] .. '~'
		for k = #lines, max_lines + 1, -1 do lines[k] = nil end
	end
	return table.concat(lines, '\n')
end

-- The debug row only takes up space while debug mode is on.
-- Same for the second row of runner names when your party is small.
local function debug_row_y_shift() return debugmode and 0 or -(ROW_H + GAP) end
local function runner_row_y_shift() return (#party_names() + 1 > COLS) and 0 or -(ROW_H + GAP) end
local function window_h()
	local h = Y_DETAIL + DETAIL_H + debug_row_y_shift() + runner_row_y_shift()
	if cfg.show_help then h = h + GAP + HELP_H end
	return h + PAD
end
local function shift(wdg)
	return ((wdg.after_debug and debug_row_y_shift()) or 0) + ((wdg.after_runner and runner_row_y_shift()) or 0)
end

local function is_shown(wdg)
	if wdg.id == 'helpbox' then return cfg.show_help end
	if wdg.debug_only and not debugmode then return false end
	return wdg.visible ~= false
end

--------------------------------------------------------------------------------------------------
-- Build
--------------------------------------------------------------------------------------------------
local render
local built = false
local function build()
	if built then return end
	built = true
	add('bg', 0, 0, W, 10, {color = {cfg.opacity or C.window[1], C.window[2], C.window[3], C.window[4]}, label = false})
	add('title', 0, 0, W, ROW_H, {color = C.bar})
	add('helpbtn', W - 52, 2, 22, ROW_H - 4, {text = '?', text_dy = 1,
		on_click = function() cfg.show_help = not cfg.show_help; save(); place_widgets(); render() end})
	add('close', W - 26, 2, 22, ROW_H - 4, {text = 'X', text_dy = 1, on_click = function() UI.close() end})

	local y = ROW_H + GAP
	add('status1', PAD, y, INNER, LINE_H, {color = C.slot, text_dy = 1}); y = y + LINE_H + 1
	add('status2', PAD, y, INNER, LINE_H, {color = C.slot, text_dy = 1}); y = y + LINE_H + GAP + 2

	local after_debug, after_runner = false, false
	for s, section in ipairs(SECTIONS) do
		local hdr = add('sec' .. s, PAD, y, INNER, LINE_H, {color = C.header, text_dy = 1, text = GOLD .. section.title})
		hdr.after_debug, hdr.after_runner = after_debug, after_runner
		y = y + LINE_H + 2
		-- 'party' becomes two rows: your party's names, then [No runner].
		local rows = {}
		for _, row in ipairs(section.rows) do
			if row == 'party' then
				-- Eight cells; filled at render time with your party's names, then [No runner].
				local a, b = {}, {}
				for k = 1, RUNNER_CELLS do
					local t = k <= COLS and a or b
					t[#t + 1] = {id = 'rcell' .. k, cell = k}
				end
				b.runner2 = true
				rows[#rows + 1] = a; rows[#rows + 1] = b
			else
				rows[#rows + 1] = row
			end
		end
		for _, row in ipairs(rows) do
			-- Widths are in units: a normal row is 4 units; a button can span more with `span`.
			local units = 0
			for _, def in ipairs(row) do units = units + (def.span or 1) end
			units = math.max(units, COLS)
			local uw = (INNER - (units - 1) * GAP) / units
			local u = 0
			for _, def in ipairs(row) do
				local span = def.span or 1
				local x = PAD + math.floor(u * (uw + GAP))
				local bw = math.floor(span * uw + (span - 1) * GAP)
				u = u + span
				buttons[def.id] = def
				local wdg = add(def.id, x, y, bw, ROW_H, {color = def.color, debug_only = row.debug,
					on_click = function()
						if def.cell then
							local cell = runner_cell(def.cell)
							if not cell then return end
							run(cell.name and ('runner ' .. cell.name) or 'runner none')
						else
							run(def.cmd)
						end
						-- Genie handles the command on the next frame; redraw shortly after.
						coroutine.schedule(function() if state.open then render() end end, 0.2)
					end})
				wdg.after_debug, wdg.after_runner = after_debug, after_runner
			end
			y = y + ROW_H + GAP
			if row.debug then after_debug = true end
			if row.runner2 then after_runner = true end
		end
		y = y + 2
	end

	Y_DETAIL = y
	local d = add('detail', PAD, Y_DETAIL, INNER, DETAIL_H, {color = C.slot})
	d.after_debug, d.after_runner = true, true
	Y_HELP = Y_DETAIL + DETAIL_H + GAP
	local hb = add('helpbox', PAD, Y_HELP, INNER, HELP_H, {color = C.help, text =
		DIM .. 'Each button runs a //genie command for you.\n' ..
		'Lit = ON. Grey text = not useful right now.\n' ..
		'Click a party name to make them the rune runner.\n' ..
		'Drag the title bar to move. [?] hides this box.'})
	hb.after_debug, hb.after_runner = true, true
end

--------------------------------------------------------------------------------------------------
-- Render
--------------------------------------------------------------------------------------------------
local function objective_text()
	if not in_nyzul() then return GREY .. 'Not in Nyzul Isle' end
	local floor = (current_floor_number and current_floor_number > 0) and ('Floor ' .. current_floor_number) or 'Floor ?'
	local obj = current_objective and tostring(current_objective) or 'waiting for objective'
	if objectiveCompleted then obj = obj .. '  ' .. GREEN .. '(complete)' end
	return GOLD .. floor .. DIM .. '  ' .. WHITE .. obj
end

local function solver_text()
	if solver_active then return solver_paused and (GOLD .. 'paused') or (GREEN .. 'solving') end
	if simultaneous_floor then return GREEN .. 'lighting all' end
	return DIM .. 'idle'
end

render = function()
	if not state.open then return end
	local ox, oy = origin()
	by_id.bg.box:size(W, window_h())
	by_id.title.label:text(WHITE .. 'Genie' .. DIM .. '   Nyzul Isle helper' .. '\\cr')

	by_id.status1.label:text(short(objective_text(), 200) .. '\\cr')
	local me = my_name()
	local runner = rune_runner_name and ((is_runner(me) and GREEN or WHITE) .. rune_runner_name .. (is_runner(me) and ' (you)' or ''))
		or (GREY .. 'none')
	by_id.status2.label:text(DIM .. 'Solver: ' .. solver_text() .. DIM .. '   Runner: ' .. runner ..
		DIM .. '   Rune: ' .. WHITE .. (rune_mode or 'up'):upper() .. '\\cr')

	local names = party_names()
	for id, def in pairs(buttons) do
		local wdg = by_id[id]
		local text, on, ready = def.text, def.on and def.on(), true
		if def.ready then ready = def.ready() end
		if def.cell then
			local cell = runner_cell(def.cell)
			wdg.visible = cell ~= nil
			text = cell and (cell.name or 'No runner') or ''
			on = cell and (cell.name and is_runner(cell.name) or (cell.none and not rune_runner_name)) or false
			ready = true
		end
		if wdg.visible ~= false then
			local col = on and GREEN or (ready and WHITE or GREY)
			wdg.label:text(col .. centered(text or '', wdg.w) .. '\\cr')
			local base = on and C.active or (def.color or C.button)
			set_color(wdg, state.hovered == id and C.hover or base)
		end
	end
	for _, id in ipairs({'helpbtn', 'close'}) do set_color(by_id[id], state.hovered == id and C.hover or C.button) end

	-- Everything below the debug row moves up while the row is hidden.
	for _, wdg in ipairs(widgets) do
		local y = wdg.y + shift(wdg)
		wdg.box:pos(ox + wdg.x, oy + y)
		if wdg.label then wdg.label:pos(ox + wdg.x + 4, oy + y + wdg.text_dy) end
	end

	local detail = DIM .. 'Hover a button to see what it does.'
	local h = state.hovered
	local def = h and buttons[h]
	if def then
		if def.cell then
			local cell = runner_cell(def.cell)
			if cell and cell.name then
				detail = WHITE .. cell.name .. DIM .. ': make this character the runner (clicks the Rune of Transfer when a floor is done).'
			elseif cell then
				detail = WHITE .. 'No runner' .. DIM .. ': nobody clicks the Rune of Transfer automatically.'
			end
		elseif def.desc then
			detail = WHITE .. def.text .. DIM .. ': ' .. def.desc .. (def.cmd and (GREY .. '  (//genie ' .. def.cmd .. ')') or '')
		end
	elseif h == 'helpbtn' then detail = DIM .. 'Show or hide the help box.'
	elseif h == 'close' then detail = DIM .. 'Close the panel. //genie ui opens it again.' end
	-- wrap() counts plain characters; strip colour codes for the count, keep them in the output.
	local plain = detail:gsub('\\cs%(%d+,%d+,%d+%)', ''):gsub('\\cr', '')
	local n = math.floor((INNER - 8) / (0.75 * cfg.font_size))
	if #plain <= n then by_id.detail.label:text(detail)
	else by_id.detail.label:text(DIM .. wrap(plain, n, 2)) end

	for _, wdg in ipairs(widgets) do
		if is_shown(wdg) then wdg.box:show(); if wdg.label then wdg.label:show() end
		else wdg.box:hide(); if wdg.label then wdg.label:hide() end end
	end
end

--------------------------------------------------------------------------------------------------
-- Open / close
--------------------------------------------------------------------------------------------------
function UI.init(ui_settings) cfg = ui_settings end

function UI.open()
	if not cfg then return end
	build()
	state.open = true
	place_widgets()
	render()
end

function UI.close()
	state.open, state.drag, state.pressed, state.hovered = false, nil, false, nil
	for _, wdg in ipairs(widgets) do wdg.box:hide(); if wdg.label then wdg.label:hide() end end
end

function UI.toggle() if state.open then UI.close() else UI.open() end end
function UI.is_open() return state.open end
function UI.rect(id) local w = by_id[id]; if not w then return nil end; local ox, oy = origin(); return {ox + w.x + w.w / 2, oy + w.y + shift(w) + w.h / 2} end   -- for tests
function UI.reset_pos() cfg.x, cfg.y = 300, 200; save(); if state.open then render() end end
function UI.set_opacity(a)
	cfg.opacity = math.max(0, math.min(255, a)); save()
	if built then by_id.bg.box:alpha(cfg.opacity) end
end

-- Called from Genie's prerender; redraws a few times a second so toggles and status stay current.
local last_tick = 0
function UI.tick()
	if not state.open then return end
	local now = os.clock()
	if now - last_tick < 0.25 then return end
	last_tick = now
	render()
end

--------------------------------------------------------------------------------------------------
-- Input
--------------------------------------------------------------------------------------------------
local function inside_window(x, y)
	local ox, oy = origin()
	return x >= ox and x <= ox + W and y >= oy and y <= oy + window_h()
end
local function widget_at(x, y)
	local ox, oy = origin()
	for k = #widgets, 1, -1 do
		local wdg = widgets[k]
		local wy = wdg.y + shift(wdg)
		if wdg.on_click and is_shown(wdg) and x >= ox + wdg.x and x <= ox + wdg.x + wdg.w
			and y >= oy + wy and y <= oy + wy + wdg.h then return wdg end
	end
end

function UI.mouse(kind, x, y, delta)
	if not state.open then return false end
	if kind == 0 then
		if state.drag then
			cfg.x, cfg.y = x - state.drag.dx, y - state.drag.dy
			render()
			return true
		end
		local w = inside_window(x, y) and widget_at(x, y)
		local id = w and w.id or nil
		if id ~= state.hovered then state.hovered = id; render() end
		return false
	end
	if kind == 1 then
		if not inside_window(x, y) then return false end
		state.pressed = true
		local ox, oy = origin()
		if y <= oy + ROW_H and not widget_at(x, y) then state.drag = {dx = x - ox, dy = y - oy} end
		return true
	end
	if kind == 2 then
		if not state.pressed then return false end
		state.pressed = false
		if state.drag then state.drag = nil; save(); return true end
		local w = widget_at(x, y)
		if w and w.on_click then w.on_click() end
		return true
	end
	if kind == 4 or kind == 5 or kind == 10 then
		return inside_window(x, y)
	end
	return false
end

return UI
