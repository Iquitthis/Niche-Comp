-- Check for table that is shared between executions.
if not shared then
	return warn("No shared, no script.")
end

-- Detach the previous run before this one starts.
if shared.Crust then
	shared.Crust.detach()
end

-- Services.
local playersService = game:GetService("Players")
local userInputService = game:GetService("UserInputService")
local tweenService = game:GetService("TweenService")
local httpService = game:GetService("HttpService")
local coreGui = game:GetService("CoreGui")

-- Constants.
local VERSION = "1.0"
local FOLDER = "Crust"
local CONFIG_PATH = "Crust/config.json"
local PANIC_KEY = Enum.KeyCode.End
local WINDOW_SIZE = Vector2.new(900, 560)
local SIDEBAR_WIDTH = 208
local TITLE_HEIGHT = 46
local FAST = TweenInfo.new(0.14, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
local SMOOTH = TweenInfo.new(0.3, Enum.EasingStyle.Quint, Enum.EasingDirection.Out)

-- Colors: a warm dark base, and one orange to yellow gradient that every accent wears.
local COLORS = {
	bg = Color3.fromRGB(13, 10, 8),
	side = Color3.fromRGB(18, 14, 11),
	panel = Color3.fromRGB(25, 20, 15),
	field = Color3.fromRGB(38, 30, 23),
	line = Color3.fromRGB(74, 57, 40),
	text = Color3.fromRGB(251, 244, 232),
	dim = Color3.fromRGB(166, 151, 131),
	orange = Color3.fromRGB(255, 130, 24),
	yellow = Color3.fromRGB(255, 210, 58),
	off = Color3.fromRGB(62, 51, 40),
	white = Color3.fromRGB(255, 255, 255),
}
local GRADIENT = ColorSequence.new(COLORS.orange, COLORS.yellow)

-- Settings: the defaults, the range of each slider and the options of each segmented switch.
local DEFAULTS = {
	autoBlock = false,
	blockMode = "Toggle",
	blockKey = "None",
	blockRange = 12,
	blockHold = 40,
	dashPredict = true,
	predictRange = 28,
	shoveM1 = false,
	shoveFace = true,
	shoveDelay = 0,
	consecBlock = false,
	consecLead = 50,
	showWatermark = true,
	menuKey = "RightShift",
	uiScale = 100,
	notifications = true,
}

local RANGES = {
	blockRange = { 5, 30 },
	blockHold = { 0, 150 },
	predictRange = { 8, 40 },
	shoveDelay = { 0, 150 },
	consecLead = { 0, 200 },
	uiScale = { 70, 130 },
}

local OPTIONS = {
	blockMode = { "Toggle", "Hold" },
}

-- A short line under each page name.
local PAGE_NOTES = {
	Combat = "Defense and answers, built for fights",
	Visuals = "What you see on screen",
	Settings = "Interface and saved config",
}

-- Module tables.
local Crust = { dead = false }
local Maid = {}
Maid.__index = Maid
local Config = {}
local Gui = { refreshers = {}, tabs = {}, dragging = nil, capture = nil }

-- State.
local localPlayer = playersService.LocalPlayer
local crustMaid
local Settings = {}
for key, value in pairs(DEFAULTS) do
	Settings[key] = value
end

-- Maid.

---Create a maid that keeps connections and instances to clean up together.
---@return table
function Maid.new()
	return setmetatable({ tasks = {} }, Maid)
end

---Keep a connection or an instance, and hand it back.
---@param item RBXScriptConnection|Instance
---@return RBXScriptConnection|Instance
function Maid:add(item)
	table.insert(self.tasks, item)
	return item
end

---Disconnect and destroy everything kept.
function Maid:clean()
	for _, item in ipairs(self.tasks) do
		if typeof(item) == "RBXScriptConnection" then
			item:Disconnect()
		elseif typeof(item) == "Instance" then
			item:Destroy()
		end
	end

	table.clear(self.tasks)
end

-- Helpers.

---Make an instance with properties, parented last so it appears finished.
---@param class string
---@param props table?
---@param parent Instance?
---@return Instance
local function create(class, props, parent)
	local instance = Instance.new(class)
	for key, value in pairs(props or {}) do
		instance[key] = value
	end

	instance.Parent = parent
	return instance
end

---Round the corners of a gui object.
---@param instance Instance
---@param radius number
local function corner(instance, radius)
	return create("UICorner", { CornerRadius = UDim.new(0, radius) }, instance)
end

---Make a gui object a circle.
---@param instance Instance
local function circle(instance)
	return create("UICorner", { CornerRadius = UDim.new(0.5, 0) }, instance)
end

---A thin outline.
---@param instance Instance
---@param color Color3
---@param transparency number
---@param thickness number?
---@return UIStroke
local function outline(instance, color, transparency, thickness)
	return create("UIStroke", {
		Color = color,
		Transparency = transparency,
		Thickness = thickness or 1,
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
	}, instance)
end

---Paint a gui object with the orange to yellow gradient. The object itself is white so the gradient shows as it is.
---@param instance Instance
---@param rotation number?
---@return UIGradient
local function gradient(instance, rotation)
	return create("UIGradient", { Color = GRADIENT, Rotation = rotation or 0 }, instance)
end

---Play a short tween.
---@param instance Instance
---@param props table
---@param info TweenInfo?
local function animate(instance, props, info)
	tweenService:Create(instance, info or FAST, props):Play()
end

---A text label with the look every label here shares.
---@param parent Instance
---@param props table
---@return TextLabel
local function label(parent, props)
	local base = {
		BackgroundTransparency = 1,
		Font = Enum.Font.GothamMedium,
		TextSize = 13,
		TextColor3 = COLORS.text,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextYAlignment = Enum.TextYAlignment.Center,
	}

	for key, value in pairs(props) do
		base[key] = value
	end

	return create("TextLabel", base, parent)
end

---Add a connection to the maid.
---@param signal RBXScriptSignal
---@param callback function
---@return RBXScriptConnection
local function connect(signal, callback)
	return crustMaid:add(signal:Connect(callback))
end

---The Crust logo: a little watermelon slice, flat side up, with a rind, flesh and seeds, all in the gradient.
---@param parent Instance
---@param width number
---@param background Color3 The color behind it, which the gap between rind and flesh and the seeds take.
---@return Frame
local function drawLogo(parent, width, background)
	local half = width / 2
	local logo = create("Frame", {
		Size = UDim2.fromOffset(width, half + 1),
		BackgroundTransparency = 1,
		ClipsDescendants = true,
	}, parent)

	-- The rind is the whole disc; only its lower half shows, because the frame ends at the disc's middle.
	local rind = create("Frame", {
		Position = UDim2.fromOffset(0, -half),
		Size = UDim2.fromOffset(width, width),
		BackgroundColor3 = COLORS.white,
		BorderSizePixel = 0,
	}, logo)
	circle(rind)
	gradient(rind, 35)

	-- A dark ring, then the flesh inside it.
	local rim = width * 0.11
	local inner = width - rim * 2
	local gap = create("Frame", {
		Position = UDim2.fromOffset(rim, -inner / 2),
		Size = UDim2.fromOffset(inner, inner),
		BackgroundColor3 = background,
		BorderSizePixel = 0,
	}, logo)
	circle(gap)

	local ring = width * 0.06
	local flesh = inner - ring * 2
	local pulp = create("Frame", {
		Position = UDim2.fromOffset(rim + ring, -flesh / 2),
		Size = UDim2.fromOffset(flesh, flesh),
		BackgroundColor3 = COLORS.white,
		BackgroundTransparency = 0.2,
		BorderSizePixel = 0,
	}, logo)
	circle(pulp)
	gradient(pulp, 35)

	-- Three seeds.
	local seeds = {
		{ 0.3, 0.36, -22 },
		{ 0.485, 0.52, 0 },
		{ 0.67, 0.36, 22 },
	}

	for _, seed in ipairs(seeds) do
		local drop = create("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromOffset(width * seed[1] + width * 0.02, half * seed[2] + half * 0.2),
			Size = UDim2.fromOffset(math.max(width * 0.07, 2), math.max(width * 0.12, 3)),
			Rotation = seed[3],
			BackgroundColor3 = background,
			BorderSizePixel = 0,
		}, logo)
		circle(drop)
	end

	return logo
end

-- Config.

---Read a settings file and keep only the valid values, clamped into their ranges.
---@param data table
local function applyData(data)
	for key, default in pairs(DEFAULTS) do
		local value = data[key]
		if type(value) == type(default) then
			local range = RANGES[key]
			local options = OPTIONS[key]
			if range then
				Settings[key] = math.clamp(math.floor(value + 0.5), range[1], range[2])
			elseif options then
				if table.find(options, value) then
					Settings[key] = value
				end
			else
				Settings[key] = value
			end
		end
	end
end

---Load saved settings over the defaults.
function Config.load()
	if not (isfile and readfile and isfile(CONFIG_PATH)) then
		return
	end

	local ok, data = pcall(function()
		return httpService:JSONDecode(readfile(CONFIG_PATH))
	end)

	if ok and type(data) == "table" then
		applyData(data)
	end
end

---Save the settings a moment after the last change.
function Config.queueSave()
	Config.token = (Config.token or 0) + 1
	local token = Config.token
	task.delay(0.6, function()
		if token ~= Config.token or not (writefile and makefolder) then
			return
		end

		pcall(function()
			if not (isfolder and isfolder(FOLDER)) then
				makefolder(FOLDER)
			end

			writefile(CONFIG_PATH, httpService:JSONEncode(Settings))
		end)
	end)
end

-- Gui: the controls.

---Run these whenever a setting changes.
---@param key string
---@param refresh function
function Gui.bind(key, refresh)
	Gui.refreshers[key] = Gui.refreshers[key] or {}
	table.insert(Gui.refreshers[key], refresh)
end

---Change a setting, tell every control that shows it, and save.
---@param key string
---@param value any
function Gui.set(key, value)
	local range = RANGES[key]
	if range and type(value) == "number" then
		value = math.clamp(math.floor(value + 0.5), range[1], range[2])
	end

	Settings[key] = value
	for _, refresh in ipairs(Gui.refreshers[key] or {}) do
		refresh()
	end

	Config.queueSave()
end

---A short message in the corner.
---@param text string
function Gui.toast(text)
	if not Settings.notifications or not Gui.toasts or not Gui.toasts.Parent then
		return
	end

	Gui.toastCount = (Gui.toastCount or 0) + 1
	local slot = create("Frame", {
		Size = UDim2.fromOffset(300, 46),
		BackgroundTransparency = 1,
		LayoutOrder = Gui.toastCount,
	}, Gui.toasts)

	local card = create("Frame", {
		Position = UDim2.new(1.15, 0, 0, 0),
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = COLORS.panel,
		BorderSizePixel = 0,
	}, slot)
	corner(card, 10)
	outline(card, COLORS.line, 0.4)

	local bar = create("Frame", {
		Position = UDim2.fromOffset(0, 8),
		Size = UDim2.new(0, 3, 1, -16),
		BackgroundColor3 = COLORS.white,
		BorderSizePixel = 0,
	}, card)
	corner(bar, 2)
	gradient(bar, 90)

	label(card, {
		Position = UDim2.fromOffset(16, 0),
		Size = UDim2.new(1, -28, 1, 0),
		Text = text,
		TextSize = 13,
		TextTruncate = Enum.TextTruncate.AtEnd,
	})

	animate(card, { Position = UDim2.fromOffset(0, 0) }, SMOOTH)
	task.delay(2.6, function()
		if slot.Parent then
			animate(card, { Position = UDim2.new(1.15, 0, 0, 0) }, SMOOTH)
			task.delay(0.35, function()
				slot:Destroy()
			end)
		end
	end)
end

---A card in a column, with a gradient tick and a title. Rows are added under it.
---@param column Frame
---@param title string
---@return Frame
function Gui.card(column, title)
	local body = create("Frame", {
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundColor3 = COLORS.panel,
		BorderSizePixel = 0,
		LayoutOrder = #column:GetChildren(),
	}, column)
	corner(body, 12)
	outline(body, COLORS.line, 0.55)
	create("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder }, body)
	create("UIPadding", { PaddingBottom = UDim.new(0, 8) }, body)

	local header = create("Frame", { Size = UDim2.new(1, 0, 0, 46), BackgroundTransparency = 1, LayoutOrder = 0 }, body)
	local tick = create("Frame", {
		Position = UDim2.fromOffset(18, 17),
		Size = UDim2.fromOffset(4, 14),
		BackgroundColor3 = COLORS.white,
		BorderSizePixel = 0,
	}, header)
	corner(tick, 2)
	gradient(tick, 90)

	label(header, {
		Position = UDim2.fromOffset(32, 0),
		Size = UDim2.new(1, -48, 1, 0),
		Text = string.upper(title),
		Font = Enum.Font.GothamBold,
		TextSize = 12,
		TextColor3 = COLORS.dim,
	})

	return body
end

---A row inside a card, with a faint line under it.
---@param card Frame
---@param height number
---@return Frame
function Gui.row(card, height)
	local row = create("Frame", {
		Size = UDim2.new(1, 0, 0, height),
		BackgroundTransparency = 1,
		LayoutOrder = #card:GetChildren(),
	}, card)

	create("Frame", {
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.new(0, 18, 1, 0),
		Size = UDim2.new(1, -36, 0, 1),
		BackgroundColor3 = COLORS.line,
		BackgroundTransparency = 0.8,
		BorderSizePixel = 0,
	}, row)

	return row
end

---A switch bound to a setting.
---@param card Frame
---@param title string
---@param key string
function Gui.toggle(card, title, key)
	local row = Gui.row(card, 46)
	label(row, { Position = UDim2.fromOffset(18, 0), Size = UDim2.new(1, -90, 1, 0), Text = title })

	local pill = create("Frame", {
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -18, 0.5, 0),
		Size = UDim2.fromOffset(42, 22),
		BackgroundColor3 = COLORS.off,
		BorderSizePixel = 0,
	}, row)
	circle(pill)
	local paint = gradient(pill, 0)
	paint.Enabled = false

	local knob = create("Frame", {
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, 3, 0.5, 0),
		Size = UDim2.fromOffset(16, 16),
		BackgroundColor3 = COLORS.white,
		BorderSizePixel = 0,
	}, pill)
	circle(knob)

	local function refresh(instant)
		local on = Settings[key] == true
		paint.Enabled = on
		local info = instant and TweenInfo.new(0) or FAST
		animate(pill, { BackgroundColor3 = on and COLORS.white or COLORS.off }, info)
		animate(knob, {
			Position = on and UDim2.new(1, -19, 0.5, 0) or UDim2.new(0, 3, 0.5, 0),
			BackgroundColor3 = on and COLORS.white or COLORS.dim,
		}, info)
	end

	Gui.bind(key, refresh)
	refresh(true)

	local hit = create("TextButton", { Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Text = "", AutoButtonColor = false }, row)
	connect(hit.MouseButton1Click, function()
		Gui.set(key, not Settings[key])
	end)
end

---A slider bound to a setting.
---@param card Frame
---@param title string
---@param key string
---@param suffix string
function Gui.slider(card, title, key, suffix)
	local range = RANGES[key]
	local row = Gui.row(card, 62)
	label(row, { Position = UDim2.fromOffset(18, 10), Size = UDim2.new(1, -120, 0, 20), Text = title })
	local value = label(row, {
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -18, 0, 10),
		Size = UDim2.fromOffset(90, 20),
		TextXAlignment = Enum.TextXAlignment.Right,
		Font = Enum.Font.GothamBold,
		TextColor3 = COLORS.yellow,
	})

	local hit = create("TextButton", {
		Position = UDim2.fromOffset(18, 36),
		Size = UDim2.new(1, -36, 0, 20),
		BackgroundTransparency = 1,
		Text = "",
		AutoButtonColor = false,
	}, row)
	local track = create("Frame", {
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.fromScale(0, 0.5),
		Size = UDim2.new(1, 0, 0, 6),
		BackgroundColor3 = COLORS.field,
		BorderSizePixel = 0,
	}, hit)
	circle(track)

	local fill = create("Frame", { Size = UDim2.fromScale(0, 1), BackgroundColor3 = COLORS.white, BorderSizePixel = 0 }, track)
	circle(fill)
	gradient(fill, 0)

	local knob = create("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0, 0.5),
		Size = UDim2.fromOffset(16, 16),
		BackgroundColor3 = COLORS.white,
		BorderSizePixel = 0,
		ZIndex = 2,
	}, track)
	circle(knob)
	outline(knob, COLORS.orange, 0.15, 2)

	local function refresh()
		local alpha = (Settings[key] - range[1]) / (range[2] - range[1])
		fill.Size = UDim2.fromScale(alpha, 1)
		knob.Position = UDim2.fromScale(alpha, 0.5)
		value.Text = Settings[key] .. suffix
	end

	Gui.bind(key, refresh)
	refresh()

	local function drag(position)
		local alpha = math.clamp((position.X - track.AbsolutePosition.X) / track.AbsoluteSize.X, 0, 1)
		Gui.set(key, range[1] + alpha * (range[2] - range[1]))
	end

	connect(hit.InputBegan, function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 then
			Gui.dragging = drag
			drag(input.Position)
		end
	end)
end

---A segmented switch bound to a setting with a few options.
---@param card Frame
---@param title string
---@param key string
function Gui.segment(card, title, key)
	local options = OPTIONS[key]
	local row = Gui.row(card, 50)
	label(row, { Position = UDim2.fromOffset(18, 0), Size = UDim2.new(1, -200, 1, 0), Text = title })

	local holder = create("Frame", {
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -18, 0.5, 0),
		Size = UDim2.fromOffset(#options * 74 + 6, 30),
		BackgroundColor3 = COLORS.field,
		BorderSizePixel = 0,
	}, row)
	corner(holder, 9)
	create("UIListLayout", {
		FillDirection = Enum.FillDirection.Horizontal,
		VerticalAlignment = Enum.VerticalAlignment.Center,
		HorizontalAlignment = Enum.HorizontalAlignment.Center,
		Padding = UDim.new(0, 2),
	}, holder)

	local chips = {}
	for _, option in ipairs(options) do
		local chip = create("TextButton", {
			Size = UDim2.fromOffset(72, 24),
			BackgroundColor3 = COLORS.white,
			BackgroundTransparency = 1,
			BorderSizePixel = 0,
			Text = option,
			TextColor3 = COLORS.dim,
			Font = Enum.Font.GothamBold,
			TextSize = 12,
			AutoButtonColor = false,
		}, holder)
		corner(chip, 7)
		local paint = gradient(chip, 0)
		paint.Enabled = false
		chips[option] = { chip = chip, paint = paint }

		connect(chip.MouseButton1Click, function()
			Gui.set(key, option)
		end)
	end

	local function refresh()
		for option, entry in pairs(chips) do
			local on = Settings[key] == option
			entry.paint.Enabled = on
			animate(entry.chip, { BackgroundTransparency = on and 0 or 1, TextColor3 = on and COLORS.bg or COLORS.dim })
		end
	end

	Gui.bind(key, refresh)
	refresh()
end

---A key bound to a setting: press, then press the new key. Escape cancels, Backspace clears.
---@param card Frame
---@param title string
---@param key string
function Gui.keybind(card, title, key)
	local row = Gui.row(card, 50)
	label(row, { Position = UDim2.fromOffset(18, 0), Size = UDim2.new(1, -150, 1, 0), Text = title })

	local button = create("TextButton", {
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -18, 0.5, 0),
		Size = UDim2.fromOffset(104, 28),
		BackgroundColor3 = COLORS.field,
		BorderSizePixel = 0,
		Font = Enum.Font.GothamBold,
		TextSize = 12,
		AutoButtonColor = false,
	}, row)
	corner(button, 8)
	outline(button, COLORS.line, 0.5)

	local function refresh()
		button.Text = Settings[key]
		button.TextColor3 = Settings[key] == "None" and COLORS.dim or COLORS.yellow
	end

	Gui.bind(key, refresh)
	refresh()

	connect(button.MouseButton1Click, function()
		button.Text = "press a key"
		button.TextColor3 = COLORS.orange
		Gui.capture = function(keyCode)
			Gui.capture = nil
			if keyCode == Enum.KeyCode.Backspace then
				Gui.set(key, "None")
			elseif keyCode ~= Enum.KeyCode.Escape then
				Gui.set(key, keyCode.Name)
				Gui.toast(title .. ": " .. keyCode.Name)
			else
				refresh()
			end
		end
	end)
end

---A gradient button.
---@param card Frame
---@param text string
---@param callback function
function Gui.button(card, text, callback)
	local row = Gui.row(card, 56)
	local button = create("TextButton", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.new(1, -36, 0, 34),
		BackgroundColor3 = COLORS.white,
		BorderSizePixel = 0,
		Text = text,
		TextColor3 = COLORS.bg,
		Font = Enum.Font.GothamBold,
		TextSize = 13,
		AutoButtonColor = false,
	}, row)
	corner(button, 9)
	gradient(button, 0)

	connect(button.MouseEnter, function()
		animate(button, { BackgroundTransparency = 0.14 })
	end)
	connect(button.MouseLeave, function()
		animate(button, { BackgroundTransparency = 0 })
	end)
	connect(button.MouseButton1Click, callback)
end

---A line of small text in a card.
---@param card Frame
---@param text string
function Gui.note(card, text)
	local row = create("Frame", { Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundTransparency = 1, LayoutOrder = #card:GetChildren() }, card)
	create("UIPadding", { PaddingLeft = UDim.new(0, 18), PaddingRight = UDim.new(0, 18), PaddingTop = UDim.new(0, 8), PaddingBottom = UDim.new(0, 6) }, row)
	label(row, {
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		Text = text,
		TextSize = 12,
		TextColor3 = COLORS.dim,
		TextWrapped = true,
		TextYAlignment = Enum.TextYAlignment.Top,
	})
end

-- Gui: the window.

---Select a tab.
---@param name string
function Gui.setTab(name)
	for tabName, entry in pairs(Gui.tabs) do
		local active = tabName == name
		entry.page.Visible = active
		entry.paint.Enabled = active
		animate(entry.button, { BackgroundTransparency = active and 0.88 or 1 })
		animate(entry.bar, { BackgroundTransparency = active and 0 or 1 })
		animate(entry.text, { TextColor3 = active and COLORS.text or COLORS.dim })
	end

	Gui.title.Text = name
	Gui.subtitle.Text = PAGE_NOTES[name] or ""
end

---Add a tab to the sidebar with a page of two columns.
---@param name string
---@param order number
---@return Frame, Frame
function Gui.addPage(name, order)
	local button = create("TextButton", {
		Size = UDim2.new(1, 0, 0, 42),
		BackgroundColor3 = COLORS.white,
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Text = "",
		AutoButtonColor = false,
		LayoutOrder = order,
	}, Gui.tabList)
	corner(button, 10)
	local paint = gradient(button, 0)
	paint.Enabled = false

	local bar = create("Frame", {
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, 0, 0.5, 0),
		Size = UDim2.fromOffset(4, 20),
		BackgroundColor3 = COLORS.white,
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
	}, button)
	corner(bar, 2)
	gradient(bar, 90)

	local text = label(button, {
		Position = UDim2.fromOffset(20, 0),
		Size = UDim2.new(1, -24, 1, 0),
		Text = name,
		TextColor3 = COLORS.dim,
		Font = Enum.Font.GothamBold,
		TextSize = 14,
	})

	local page = create("ScrollingFrame", {
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ScrollBarThickness = 4,
		ScrollBarImageColor3 = COLORS.orange,
		CanvasSize = UDim2.new(),
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		Visible = false,
	}, Gui.content)
	create("UIListLayout", {
		FillDirection = Enum.FillDirection.Horizontal,
		SortOrder = Enum.SortOrder.LayoutOrder,
		Padding = UDim.new(0, 16),
	}, page)
	create("UIPadding", { PaddingRight = UDim.new(0, 12), PaddingBottom = UDim.new(0, 16) }, page)

	local function column(order)
		local frame = create("Frame", {
			Size = UDim2.new(0.5, -8, 0, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			BackgroundTransparency = 1,
			LayoutOrder = order,
		}, page)
		create("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 16) }, frame)
		return frame
	end

	Gui.tabs[name] = { button = button, bar = bar, text = text, page = page, paint = paint }
	connect(button.MouseButton1Click, function()
		Gui.setTab(name)
	end)

	return column(1), column(2)
end

---Open or close the window.
---@param open boolean
function Gui.setOpen(open)
	Gui.window.Visible = open
	if open then
		Gui.scale.Scale = Settings.uiScale / 100 * 0.94
		animate(Gui.scale, { Scale = Settings.uiScale / 100 }, SMOOTH)
	end
end

---Build the whole interface.
function Gui.build()
	local screen = create("ScreenGui", { Name = "Crust", ResetOnSpawn = false, IgnoreGuiInset = true, DisplayOrder = 100 })
	screen.Parent = (gethui and gethui()) or coreGui
	Gui.gui = crustMaid:add(screen)

	-- The window.
	Gui.window = create("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(WINDOW_SIZE.X, WINDOW_SIZE.Y),
		BackgroundColor3 = COLORS.bg,
		BorderSizePixel = 0,
		ClipsDescendants = true,
		Active = true,
	}, screen)
	corner(Gui.window, 14)
	Gui.scale = create("UIScale", { Scale = Settings.uiScale / 100 }, Gui.window)
	Gui.bind("uiScale", function()
		Gui.scale.Scale = Settings.uiScale / 100
	end)

	local frame = outline(Gui.window, COLORS.white, 0.1, 1.5)
	gradient(frame, 45)

	-- A warm glow at the top that fades into the dark.
	local glow = create("Frame", {
		Size = UDim2.new(1, 0, 0, 220),
		BackgroundColor3 = COLORS.white,
		BorderSizePixel = 0,
	}, Gui.window)
	gradient(glow, 20)
	create("UIGradient", {
		Color = GRADIENT,
		Rotation = 20,
		Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.86),
			NumberSequenceKeypoint.new(1, 1),
		}),
	}, glow).Rotation = 90
	glow:FindFirstChildOfClass("UIGradient"):Destroy()

	-- Title bar: drags the window, holds the small logo, the name and the window buttons.
	local bar = create("Frame", {
		Size = UDim2.new(1, 0, 0, TITLE_HEIGHT),
		BackgroundColor3 = COLORS.side,
		BackgroundTransparency = 0.2,
		BorderSizePixel = 0,
		Active = true,
	}, Gui.window)
	create("Frame", {
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.fromScale(0, 1),
		Size = UDim2.new(1, 0, 0, 1),
		BackgroundColor3 = COLORS.line,
		BackgroundTransparency = 0.45,
		BorderSizePixel = 0,
	}, bar)

	local mini = drawLogo(bar, 24, COLORS.side)
	mini.Position = UDim2.fromOffset(18, 17)
	label(bar, {
		Position = UDim2.fromOffset(52, 0),
		Size = UDim2.fromOffset(200, TITLE_HEIGHT),
		Text = "Crust",
		Font = Enum.Font.GothamBold,
		TextSize = 14,
	})
	label(bar, {
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.fromScale(0.5, 0),
		Size = UDim2.fromOffset(300, TITLE_HEIGHT),
		Text = "TSB  ·  Competitive  ·  v" .. VERSION,
		TextSize = 12,
		TextColor3 = COLORS.dim,
		TextXAlignment = Enum.TextXAlignment.Center,
	})

	local function windowButton(text, offset, callback, hover)
		local button = create("TextButton", {
			AnchorPoint = Vector2.new(1, 0.5),
			Position = UDim2.new(1, offset, 0.5, 0),
			Size = UDim2.fromOffset(32, 28),
			BackgroundColor3 = COLORS.field,
			BackgroundTransparency = 0.4,
			BorderSizePixel = 0,
			Text = text,
			TextColor3 = COLORS.dim,
			Font = Enum.Font.GothamBold,
			TextSize = 14,
			AutoButtonColor = false,
		}, bar)
		corner(button, 8)
		connect(button.MouseEnter, function()
			animate(button, { BackgroundColor3 = hover, BackgroundTransparency = 0, TextColor3 = COLORS.text })
		end)
		connect(button.MouseLeave, function()
			animate(button, { BackgroundColor3 = COLORS.field, BackgroundTransparency = 0.4, TextColor3 = COLORS.dim })
		end)
		connect(button.MouseButton1Click, callback)
	end

	-- The body folds away when the window is minimized.
	local body = create("Frame", {
		Position = UDim2.fromOffset(0, TITLE_HEIGHT),
		Size = UDim2.new(1, 0, 1, -TITLE_HEIGHT),
		BackgroundTransparency = 1,
	}, Gui.window)

	windowButton("x", -12, function()
		Crust.detach()
	end, Color3.fromRGB(214, 70, 52))
	windowButton("-", -48, function()
		Gui.folded = not Gui.folded
		body.Visible = not Gui.folded
		animate(Gui.window, { Size = UDim2.fromOffset(WINDOW_SIZE.X, Gui.folded and TITLE_HEIGHT or WINDOW_SIZE.Y) }, SMOOTH)
	end, COLORS.orange)

	connect(bar.InputBegan, function(input)
		if input.UserInputType ~= Enum.UserInputType.MouseButton1 then
			return
		end

		local startInput, startPosition = input.Position, Gui.window.Position
		Gui.dragging = function(position)
			local delta = position - startInput
			Gui.window.Position = UDim2.new(startPosition.X.Scale, startPosition.X.Offset + delta.X, startPosition.Y.Scale, startPosition.Y.Offset + delta.Y)
		end
	end)

	-- Sidebar: the big logo and name, the tabs, and who is playing.
	local sidebar = create("Frame", {
		Size = UDim2.new(0, SIDEBAR_WIDTH, 1, 0),
		BackgroundColor3 = COLORS.side,
		BackgroundTransparency = 0.25,
		BorderSizePixel = 0,
	}, body)
	create("Frame", {
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.fromScale(1, 0),
		Size = UDim2.new(0, 1, 1, 0),
		BackgroundColor3 = COLORS.line,
		BackgroundTransparency = 0.55,
		BorderSizePixel = 0,
	}, sidebar)

	local logo = drawLogo(sidebar, 54, COLORS.side)
	logo.Position = UDim2.fromOffset(24, 30)
	local name = label(sidebar, {
		Position = UDim2.fromOffset(88, 22),
		Size = UDim2.fromOffset(110, 34),
		Text = "Crust",
		Font = Enum.Font.GothamBlack,
		TextSize = 28,
		TextColor3 = COLORS.white,
	})
	gradient(name, 0)
	label(sidebar, {
		Position = UDim2.fromOffset(89, 54),
		Size = UDim2.fromOffset(110, 16),
		Text = "TSB COMPETITIVE",
		Font = Enum.Font.GothamBold,
		TextSize = 10,
		TextColor3 = COLORS.dim,
	})

	Gui.tabList = create("Frame", {
		Position = UDim2.fromOffset(14, 104),
		Size = UDim2.new(1, -28, 1, -184),
		BackgroundTransparency = 1,
	}, sidebar)
	create("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 6) }, Gui.tabList)

	local footer = create("Frame", {
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.new(0, 14, 1, -14),
		Size = UDim2.new(1, -28, 0, 56),
		BackgroundColor3 = COLORS.panel,
		BorderSizePixel = 0,
	}, sidebar)
	corner(footer, 10)
	outline(footer, COLORS.line, 0.55)
	label(footer, {
		Position = UDim2.fromOffset(12, 8),
		Size = UDim2.new(1, -24, 0, 18),
		Text = localPlayer.DisplayName,
		Font = Enum.Font.GothamBold,
		TextSize = 13,
		TextTruncate = Enum.TextTruncate.AtEnd,
	})
	label(footer, {
		Position = UDim2.fromOffset(12, 28),
		Size = UDim2.new(1, -24, 0, 16),
		Text = Settings.menuKey .. " hides the menu",
		TextSize = 11,
		TextColor3 = COLORS.dim,
	})

	-- Page header and the area the pages fill.
	Gui.title = label(body, {
		Position = UDim2.fromOffset(SIDEBAR_WIDTH + 28, 20),
		Size = UDim2.new(1, -SIDEBAR_WIDTH - 56, 0, 28),
		Font = Enum.Font.GothamBold,
		TextSize = 24,
	})
	Gui.subtitle = label(body, {
		Position = UDim2.fromOffset(SIDEBAR_WIDTH + 28, 50),
		Size = UDim2.new(1, -SIDEBAR_WIDTH - 56, 0, 18),
		TextSize = 13,
		TextColor3 = COLORS.dim,
	})
	Gui.content = create("Frame", {
		Position = UDim2.fromOffset(SIDEBAR_WIDTH + 28, 84),
		Size = UDim2.new(1, -SIDEBAR_WIDTH - 44, 1, -98),
		BackgroundTransparency = 1,
		ClipsDescendants = true,
	}, body)

	-- Combat.
	local left, right = Gui.addPage("Combat", 1)
	local block = Gui.card(left, "Auto Block")
	Gui.toggle(block, "Enabled", "autoBlock")
	Gui.segment(block, "Mode", "blockMode")
	Gui.keybind(block, "Key", "blockKey")
	Gui.slider(block, "Block range", "blockRange", " studs")
	Gui.slider(block, "Hold after swing", "blockHold", " ms")

	local predict = Gui.card(left, "Dash Predict")
	Gui.toggle(predict, "Enabled", "dashPredict")
	Gui.slider(predict, "Predict range", "predictRange", " studs")

	local shove = Gui.card(right, "Shove M1")
	Gui.toggle(shove, "Enabled", "shoveM1")
	Gui.toggle(shove, "Face enemy", "shoveFace")
	Gui.slider(shove, "Delay", "shoveDelay", " ms")

	local consec = Gui.card(right, "Consecutive Block")
	Gui.toggle(consec, "Enabled", "consecBlock")
	Gui.slider(consec, "Unblock lead", "consecLead", " ms")

	-- Visuals.
	local visualsLeft = Gui.addPage("Visuals", 2)
	local overlay = Gui.card(visualsLeft, "Overlay")
	Gui.toggle(overlay, "Watermark", "showWatermark")
	Gui.note(overlay, "More visuals land here as Crust grows.")

	-- Settings.
	local settingsLeft, settingsRight = Gui.addPage("Settings", 3)
	local interface = Gui.card(settingsLeft, "Interface")
	Gui.keybind(interface, "Menu key", "menuKey")
	Gui.slider(interface, "Menu scale", "uiScale", " %")
	Gui.toggle(interface, "Notifications", "notifications")

	local session = Gui.card(settingsRight, "Session")
	Gui.button(session, "Unload Crust", function()
		Crust.detach()
	end)
	Gui.note(session, "End unloads Crust at any time. Settings are saved on every change.")

	-- The watermark: the small logo and the name, in the corner of the screen.
	local mark = create("Frame", {
		Position = UDim2.fromOffset(18, 18),
		Size = UDim2.fromOffset(118, 34),
		BackgroundColor3 = COLORS.bg,
		BackgroundTransparency = 0.25,
		BorderSizePixel = 0,
	}, screen)
	corner(mark, 10)
	outline(mark, COLORS.line, 0.4)
	local markLogo = drawLogo(mark, 22, COLORS.bg)
	markLogo.Position = UDim2.fromOffset(12, 12)
	local markName = label(mark, {
		Position = UDim2.fromOffset(44, 0),
		Size = UDim2.new(1, -52, 1, 0),
		Text = "Crust",
		Font = Enum.Font.GothamBlack,
		TextSize = 17,
		TextColor3 = COLORS.white,
	})
	gradient(markName, 0)

	Gui.bind("showWatermark", function()
		mark.Visible = Settings.showWatermark
	end)
	mark.Visible = Settings.showWatermark

	-- Toasts stack in the bottom right corner.
	Gui.toasts = create("Frame", {
		AnchorPoint = Vector2.new(1, 1),
		Position = UDim2.new(1, -20, 1, -20),
		Size = UDim2.fromOffset(300, 400),
		BackgroundTransparency = 1,
	}, screen)
	create("UIListLayout", {
		SortOrder = Enum.SortOrder.LayoutOrder,
		VerticalAlignment = Enum.VerticalAlignment.Bottom,
		Padding = UDim.new(0, 8),
	}, Gui.toasts)

	Gui.setTab("Combat")
	Gui.setOpen(true)
end

-- Input.

---A key started.
---@param input InputObject
---@param processed boolean
local function onInputBegan(input, processed)
	if Gui.capture and input.UserInputType == Enum.UserInputType.Keyboard then
		Gui.capture(input.KeyCode)
		return
	end

	if input.KeyCode == PANIC_KEY then
		Crust.detach()
		return
	end

	if processed or input.UserInputType ~= Enum.UserInputType.Keyboard then
		return
	end

	if input.KeyCode.Name == Settings.menuKey then
		Gui.setOpen(not Gui.window.Visible)
	elseif Settings.blockKey ~= "None" and input.KeyCode.Name == Settings.blockKey and Settings.blockMode == "Toggle" then
		Gui.set("autoBlock", not Settings.autoBlock)
		Gui.toast("Auto Block " .. (Settings.autoBlock and "on" or "off"))
	end
end

-- Main.

---Stop everything and clean up.
function Crust.detach()
	Crust.dead = true
	if crustMaid then
		crustMaid:clean()
	end

	shared.Crust = nil
end

---Start every system.
local function initializeScript()
	crustMaid = Maid.new()
	Config.load()
	Gui.build()

	connect(userInputService.InputBegan, onInputBegan)
	connect(userInputService.InputChanged, function(input)
		if Gui.dragging and input.UserInputType == Enum.UserInputType.MouseMovement then
			Gui.dragging(input.Position)
		end
	end)
	connect(userInputService.InputEnded, function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 then
			Gui.dragging = nil
		end
	end)

	Gui.toast("Crust loaded  ·  " .. Settings.menuKey .. " to hide")
end

---@param error string
local function onInitializeError(error)
	warn("Failed to initialize.")
	warn(error)
	warn(debug.traceback())
	Crust.detach()
end

shared.Crust = Crust
xpcall(initializeScript, onInitializeError)
