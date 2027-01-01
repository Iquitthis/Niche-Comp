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
local runService = game:GetService("RunService")
local statsService = game:GetService("Stats")

-- Constants.
local VERSION = "1.6"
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
	blockPolicy = "Window",
	windowLead = 120,
	windowTail = 60,
	recorder = true,
	blockPredict = 0,
	shoveM1 = false,
	shoveFace = true,
	shoveKey = "None",
	shoveDelay = 0,
	sideClose = false,
	sideCloseRange = 20,
	sideCloseDelay = 0,
	sideFar = false,
	sideFarRange = 40,
	sideFarDelay = 0,
	sideFace = true,
	sideKey = "None",
	consecBlock = false,
	consecLead = 50,
	consecKey = "None",
	frontDash = false,
	frontKey = "None",
	frontRange = 25,
	frontHold = 0,
	frontM1 = true,
	showWatermark = true,
	menuKey = "RightShift",
	uiScale = 100,
	notifications = true,
}

local RANGES = {
	blockRange = { 5, 30 },
	blockHold = { 0, 150 },
	windowLead = { 0, 200 },
	windowTail = { 0, 150 },
	blockPredict = { 0, 300 },
	shoveDelay = { 0, 150 },
	sideCloseRange = { 0, 40 },
	sideCloseDelay = { 0, 300 },
	sideFarRange = { 0, 60 },
	sideFarDelay = { 0, 300 },
	consecLead = { 0, 200 },
	frontRange = { 5, 40 },
	frontHold = { 0, 300 },
	uiScale = { 70, 130 },
}

local OPTIONS = {
	blockMode = { "Toggle", "Hold" },
	blockPolicy = { "Window", "Span" },
}

-- A short line under each page name.
local PAGE_NOTES = {
	Combat = "Defense and answers, built for fights",
	Visuals = "What you see on screen",
	Settings = "Interface and saved config",
}

-- Module tables.
local Crust = { dead = false, held = false, sideEnabled = true, warnedAt = {} }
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
function Gui.slider(card, title, key, suffix, zero)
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
		value.Text = (zero and Settings[key] == range[1]) and zero or (Settings[key] .. suffix)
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
	return label(row, {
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
	Gui.segment(block, "Policy", "blockPolicy")
	Gui.slider(block, "Window lead", "windowLead", " ms")
	Gui.slider(block, "Window tail", "windowTail", " ms")
	Gui.slider(block, "Hold after swing", "blockHold", " ms", "Off")
	Gui.slider(block, "Reach look-ahead", "blockPredict", " ms", "Off")
	Gui.toggle(block, "Recorder", "recorder")
	Gui.button(block, "Export log", function()
		local path = Crust.recorder.export()
		print(Crust.recorder.report())
		Gui.toast(path and ("Log saved to " .. path) or "Could not save the log")
	end)
	Gui.note(block, "Look-ahead counts a swing as in range when the enemy would be inside your block range that many ms from now at its current speed. It only widens reach, and Off keeps the old behavior. The recorder notes every swing, every skipped block and every hit you take, and writes them to Crust/logs. It never changes what blocks.")
	Crust.blockStat = Gui.note(block, "0 blocked")
	Gui.note(block, "Blocks M1 swings and M1 uppercuts the frame they start, only when they can hit you. Window: for M1s with a measured hit time, block goes up Window lead before the hit and drops Window tail after it, so it is down the rest of the swing; other animations are held whole (Span). Hold after swing only applies to Span.")

	local shove = Gui.card(right, "Shove M1")
	Gui.toggle(shove, "Enabled", "shoveM1")
	Gui.keybind(shove, "Key", "shoveKey")
	Gui.toggle(shove, "Face enemy", "shoveFace")
	Gui.slider(shove, "Delay", "shoveDelay", " ms")
	Crust.shoveStat = Gui.note(shove, "none yet")
	Gui.note(shove, "Cuts off an enemy shove with an M1 the frame it is seen, through your own block, once it is near and facing you.")

	local side = Gui.card(right, "Side Dash M1")
	Gui.keybind(side, "Key", "sideKey")
	Gui.toggle(side, "Close mode", "sideClose")
	Gui.slider(side, "Close range", "sideCloseRange", " studs")
	Gui.slider(side, "Close delay", "sideCloseDelay", " ms", "Instant")
	Gui.toggle(side, "Far mode", "sideFar")
	Gui.slider(side, "Far range", "sideFarRange", " studs")
	Gui.slider(side, "Far delay", "sideFarDelay", " ms", "Instant")
	Gui.toggle(side, "Face enemy", "sideFace")
	Crust.sideStat = Gui.note(side, "none yet")
	Gui.note(side, "M1s the frame an enemy side dash starts, so the M1 catches them on the way in. Each mode covers dashes inside its range; close wins when both do. The key switches the whole feature on and off, and it only works while a mode is on.")

	local consec = Gui.card(right, "Consecutive Block")
	Gui.toggle(consec, "Enabled", "consecBlock")
	Gui.keybind(consec, "Key", "consecKey")
	Gui.slider(consec, "Unblock lead", "consecLead", " ms")
	Gui.note(consec, "Blocks a string of punches from the first frame it is aimed at you, and lets go a moment before it ends so your next M1 is free.")

	local front = Gui.card(right, "Front Dash Block")
	Gui.toggle(front, "Enabled", "frontDash")
	Gui.keybind(front, "Key", "frontKey")
	Gui.slider(front, "Range", "frontRange", " studs")
	Gui.slider(front, "Hold time", "frontHold", " ms", "Inf")
	Gui.toggle(front, "M1 on end", "frontM1")
	Crust.frontStat = Gui.note(front, "none yet")
	Gui.note(front, "Blocks the frame an enemy dashes straight at you. Hold time Inf keeps block up for as long as the dash lasts, then lets go; a number lets go after that many ms. M1 on end sends an M1 the moment block is let go, when the enemy is close.")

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

-- Combat.

local BLOCK_KEY = Enum.KeyCode.F
local PRESS = { Goal = "KeyPress", Key = BLOCK_KEY }
local RELEASE = { Goal = "KeyRelease", Key = BLOCK_KEY }

-- Animations of plain M1 swings and of the M1 uppercut (the Uppercut move is not among them), animations that are
-- something else.
local UPPERCUT_IDS = {
	[10503381238] = true,
	[13379003796] = true,
}
local M1_IDS = {
	[10469493270] = true,
	[10469630950] = true,
	[10469639222] = true,
	[10469643643] = true,
	[13532562418] = true,
	[13532600125] = true,
	[13532604085] = true,
	[13294471966] = true,
	[13491635433] = true,
	[13296577783] = true,
	[13295919399] = true,
	[13295936866] = true,
	[13370310513] = true,
	[13390230973] = true,
	[13378751717] = true,
	[13378708199] = true,
	[14004222985] = true,
	[13997092940] = true,
	[14001963401] = true,
	[14136436157] = true,
	[15259161390] = true,
	[15240216931] = true,
	[15240176873] = true,
	[15162694192] = true,
	[16515503507] = true,
	[16515520431] = true,
	[16515448089] = true,
	[16552234590] = true,
	[17889458563] = true,
	[17889461810] = true,
	[17889471098] = true,
	[17889290569] = true,
	[123005629431309] = true,
	[100059874351664] = true,
	[104895379416342] = true,
}
local OTHER_IDS = {
	[10471336737] = true,
	[10466974800] = true,
}

-- Auto block tuning: how often the folder is matched against the fighters listened to, how far past the range fighters
-- are still watched, how far past the range a held block lasts, how long a track may stop before its end and still count as
-- cut short, how long a marker's hold is renewed for and the longest a marker swing is followed, how long a swing lasts
-- when its track does not say, and the most the ping adds to a hold.
local FLAT = Vector3.new(1, 0, 1)
local SYNC = 1
local SLACK = 10
local RELEASE_PAST = 8
local CUT_SLACK = 0.04
local MARKER_RENEW = 0.12
local MARKER_MAX = 1
local FALLBACK = 0.5
local PING_MAX = 0.1
local MIN_HOLD = 0.1

-- Window policy, measured (session log T1, 23 M1 hits, one character): the seconds from the start of each M1 animation
-- to the moment its hit lands on us. The spread inside one animation was 0.02 s or less. An animation not in this table
-- is held for its whole swing (Span), the safe way, until it has been measured.
-- The least damage counted as an M1 hit when hit times are collected (an M1 did 3 or 4 in the log; the barrage hits did 0.3).
local M1_MIN_DAMAGE = 2
local HIT_TIMES = {
	[10469493270] = 0.185,
	[10469630950] = 0.166,
	[10469639222] = 0.241,
	[10469643643] = 0.183,
}

-- How near an enemy is never asked to face us (the log: every aim refusal inside 9 studs that was followed by a hit was
-- a hit from an enemy that turned during its swing), and how far off our way it may face beyond that.
local AIM_FREE = 9
local AIM_FAR = math.rad(135)

-- Shove M1: the shove animation, how much the enemy must face us (the cosine of the angle) and how near it may be to
-- not need to, how long before the same enemy is answered again, how long a shove stays worth answering (a late M1 is
-- only a wasted swing), how far ahead an enemy is judged, how long the click is held, and how long a turn toward the
-- shover is kept. M1: the gap between two M1s and how long block waits to come back after an M1. Consecutive Block:
-- the string's animation, how far away it is blocked, and how long a string lasts when its track does not say.
local SHOVE_ID = 10471336737
local SHOVE_AIM = -0.5
local SHOVE_FACE_HOLD = 0.3
local SHOVE_REPEAT = 0.14
local SHOVE_RANGE = 8
local SHOVE_CLOSE = 4
local SHOVE_COOLDOWN = 0.5
local SHOVE_LIFE = 0.5
local SHOVE_LOOKAHEAD = 0.1
local SHOVE_HOLD = 0.04
-- Side Dash M1: the side dash animations, how long before the same dasher is answered again, how long a dash stays
-- worth answering (longer than the longest delay), and how long the click is held.
local SIDE_IDS = { [10480793962] = true, [10480796021] = true }
local SIDE_MARKER = "SideDash"
local SIDE_COOLDOWN = 0.7
local SIDE_LIFE = 0.8
local SIDE_HOLD = 0.04
local M1_GAP = 0.12
local M1_RESUME = 0.26
local CONSEC_ID = 10466974800
local CONSEC_RANGE = 8.382
local CONSEC_FALLBACK = 1
local FACE_BIND = "CrustFace"

---Extract the numeric asset id out of an animation track.
---@param track AnimationTrack
---@return string?
local function getAnimationId(track)
	local animation = track.Animation
	if not animation then
		return nil
	end

	return animation.AnimationId:match("%d+")
end

---Build a set out of a list of names.
---@param names table
---@return table
local function setOf(names)
	local set = {}
	for _, name in ipairs(names) do
		set[name] = true
	end

	return set
end

-- What the game puts into a character while it does something. Nothing is answered while we are in one of the first
-- states or the enemy is in one of the second.
local IGNORE_LOCAL = setOf({ "Counter", "HunterCounter", "DoingEmote", "CancelEmote", "CancelEmote2", "BeingLaunched", "Ragdoll", "Freeze", "BarrageBind" })
local IGNORE_ENEMY = setOf({ "DoingEmote", "CancelEmote", "CancelEmote2", "BeingLaunched", "Freeze" })

local DOWN_STATES = {
	[Enum.HumanoidStateType.Ragdoll] = true,
	[Enum.HumanoidStateType.FallingDown] = true,
	[Enum.HumanoidStateType.Physics] = true,
	[Enum.HumanoidStateType.Dead] = true,
}

-- Block: every swing owns its own hold, and block is down while any hold is. Block that the player holds with the key
-- is never pressed again or let go of from here.
local Block = { holding = false, holds = {}, pausedUntil = 0 }
local M1 = { nextAt = 0 }
local Shove = { list = {}, again = {}, count = 0 }
local SideDash = { list = {}, count = 0 }
local Consec = { list = {}, count = 0 }
local FrontDash = { list = {}, count = 0 }
local AutoBlock = { list = {}, count = 0 }
local Enemies = { byModel = {}, syncAt = 0 }
local pingAt, pingValue = -1, 0

-- Recorder: one line per event in a ring buffer, exported as JSON lines. It only reads; it never changes a decision.
local RECORDER_MAX = 4000
local RECORDER_FOLDER = FOLDER .. "/logs"
local HIT_WINDOW = 1.2

local Recorder = {
	events = {},
	head = 0,
	size = 0,
	dropped = 0,
	startedAt = os.clock(),
	stats = {},
	swings = {},
	hitTimes = {},
	nextId = 0,
	source = "event",
	candidates = {},
	lastReason = setmetatable({}, { __mode = "k" }),
	frames = { count = 0, total = 0, worst = 0, swept = 0, at = os.clock() },
	frameAll = { count = 0, total = 0, worst = 0 },
}
Crust.recorder = Recorder

---Round a number to some decimal places.
---@param value number
---@param places number
---@return number
local function roundTo(value, places)
	local scale = 10 ^ places
	return math.floor(value * scale + 0.5) / scale
end

---Add one event to the ring.
---@param kind string
---@param fields table?
function Recorder.log(kind, fields)
	if not Settings.recorder then
		return
	end

	fields = fields or {}
	fields.k = kind
	fields.t = roundTo(os.clock() - Recorder.startedAt, 3)

	Recorder.head = Recorder.head % RECORDER_MAX + 1
	if Recorder.size < RECORDER_MAX then
		Recorder.size += 1
	else
		Recorder.dropped += 1
	end

	Recorder.events[Recorder.head] = fields
	Recorder.stats[kind] = (Recorder.stats[kind] or 0) + 1
end

---Add an event with a reason, once per owner until the reason changes.
---@param owner table
---@param kind string
---@param code string
---@param fields table
function Recorder.note(owner, kind, code, fields)
	if not Settings.recorder or Recorder.lastReason[owner] == code then
		return
	end

	Recorder.lastReason[owner] = code
	fields.r = code
	Recorder.stats["R:" .. code] = (Recorder.stats["R:" .. code] or 0) + 1
	Recorder.log(kind, fields)
end

---Note a block key going down or up, from the one place keys are sent.
---@param goal string
---@param ok boolean
function Recorder.key(goal, ok)
	if goal ~= "KeyPress" and goal ~= "KeyRelease" then
		return
	end

	local now = os.clock()
	if goal == "KeyPress" then
		Recorder.pressAt = now
		Recorder.log("PRESS", { ok = ok })
	else
		Recorder.log("RELEASE", { ok = ok, held = Recorder.pressAt and roundTo(now - Recorder.pressAt, 3) or nil })
		Recorder.pressAt = nil
	end
end

---A health drop of ours, with the swings that were in progress and what became of each.
---@param damage number
function Recorder.hit(damage)
	if not Settings.recorder then
		return
	end

	local now = os.clock()
	local character = localPlayer.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local swings, outcome, newest = {}, "MISSED", nil

	for index = #Recorder.swings, 1, -1 do
		local swing = Recorder.swings[index]
		if now - swing.at > HIT_WINDOW then
			break
		end

		local item = swing.item
		table.insert(swings, {
			id = swing.id,
			e = swing.enemy,
			a = swing.anim,
			an = item.animId,
			ts = item.swingStart and roundTo(now - item.swingStart, 3) or nil,
			since = roundTo(now - swing.at, 3),
			pressedAgo = item.holdAt and roundTo(now - item.holdAt, 3) or nil,
			holding = item.holding,
			r = item.reason,
		})
		newest = newest or item
	end

	-- T1: the swing that was newest when the damage came, its age, and which animation it was.
	if newest and newest.animId and newest.swingStart and damage >= M1_MIN_DAMAGE and now - newest.swingStart <= 0.6 then
		local times = Recorder.hitTimes[newest.animId]
		if not times then
			times = {}
			Recorder.hitTimes[newest.animId] = times
		end

		if #times < 200 then
			table.insert(times, roundTo(now - newest.swingStart, 3))
		end
	end

	if newest then
		if newest.holdAt then
			outcome = Block.holding and "INEFFECTIVE" or "RELEASED_EARLY"
		else
			outcome = "IGNORED"
		end
	end

	local near, marker
	if root then
		for model, record in pairs(Enemies.byModel) do
			if record.ready and record.root and record.root.Parent then
				local dx, dz = record.root.Position.X - root.Position.X, record.root.Position.Z - root.Position.Z
				local distance = math.sqrt(dx * dx + dz * dz)
				if not near or distance < near then
					near = distance
				end

				if distance <= 20 and model:FindFirstChild("M1ing") then
					marker = true
				end
			end
		end
	end

	Recorder.stats["HIT:" .. outcome] = (Recorder.stats["HIT:" .. outcome] or 0) + 1
	Recorder.log("HIT", {
		dmg = roundTo(damage, 1),
		o = outcome,
		blk = Block.holding,
		f = userInputService:IsKeyDown(BLOCK_KEY),
		near = near and roundTo(near, 1) or nil,
		mk = marker,
		swings = swings,
	})
end

---Follow the health of one character of ours.
---@param character Model
function Recorder.watch(character)
	local humanoid = character:WaitForChild("Humanoid", 5)
	if not humanoid then
		return
	end

	local last = humanoid.Health
	humanoid.HealthChanged:Connect(function(health)
		local drop = last - health
		last = health
		if drop > 0 and not Crust.dead then
			pcall(Recorder.hit, drop)
		end
	end)
end

---Count one run of the combat step.
---@param seconds number
function Recorder.frame(seconds)
	if not Settings.recorder then
		return
	end

	local frames, all = Recorder.frames, Recorder.frameAll
	frames.count += 1
	frames.total += seconds
	all.count += 1
	all.total += seconds
	if seconds > frames.worst then
		frames.worst = seconds
	end

	if seconds > all.worst then
		all.worst = seconds
	end

	local now = os.clock()
	if now - frames.at >= 5 then
		Recorder.log("FRAME", {
			n = frames.count,
			avgMs = roundTo(frames.total / frames.count * 1000, 3),
			worstMs = roundTo(frames.worst * 1000, 3),
			swept = frames.swept,
		})
		frames.count, frames.total, frames.worst, frames.swept, frames.at = 0, 0, 0, 0, now
	end
end

---The hit times collected so far, per animation id: how many, and the median, least and greatest seconds from the start
---of the swing to the damage.
---@return table
function Recorder.hitTable()
	local rows = {}
	for id, times in pairs(Recorder.hitTimes) do
		local sorted = table.clone(times)
		table.sort(sorted)
		rows[tostring(id)] = {
			n = #sorted,
			median = sorted[math.ceil(#sorted / 2)],
			min = sorted[1],
			max = sorted[#sorted],
		}
	end

	return rows
end

---The counts of the session, for the log file.
---@return table
function Recorder.summary()
	local all = Recorder.frameAll
	return {
		hitTimes = Recorder.hitTable(),
		seconds = roundTo(os.clock() - Recorder.startedAt, 1),
		dropped = Recorder.dropped,
		counts = Recorder.stats,
		candidates = Recorder.candidates,
		frameAvgMs = all.count > 0 and roundTo(all.total / all.count * 1000, 3) or 0,
		frameWorstMs = roundTo(all.worst * 1000, 3),
	}
end

---The session in a few lines of text.
---@return string
function Recorder.report()
	local stats = Recorder.stats
	local summary = Recorder.summary()
	local lines = {
		string.format("[crust] session %ss, %d events kept (%d dropped)", summary.seconds, Recorder.size, Recorder.dropped),
		string.format("[crust] swings %d, presses %d, hits taken %d", stats.SWING or 0, stats.PRESS or 0, stats.HIT or 0),
		string.format(
			"[crust] hits: missed %d, ignored %d, ineffective %d, released early %d",
			stats["HIT:MISSED"] or 0,
			stats["HIT:IGNORED"] or 0,
			stats["HIT:INEFFECTIVE"] or 0,
			stats["HIT:RELEASED_EARLY"] or 0
		),
		string.format("[crust] replays followed %d", stats.REPLAY or 0),
		string.format("[crust] combat step avg %s ms, worst %s ms", summary.frameAvgMs, summary.frameWorstMs),
	}

	local ids = {}
	for id in pairs(Recorder.hitTimes) do
		table.insert(ids, id)
	end

	table.sort(ids)
	for _, id in ipairs(ids) do
		local row = Recorder.hitTable()[tostring(id)]
		table.insert(lines, string.format("[crust] hit time %d: median %s s (min %s, max %s, n %d)%s", id, row.median, row.min, row.max, row.n, HIT_TIMES[id] and "" or "  NEW"))
	end

	local reasons = {}
	for key, count in pairs(stats) do
		if key:sub(1, 2) == "R:" then
			table.insert(reasons, key:sub(3) .. " " .. count)
		end
	end

	table.sort(reasons)
	if #reasons > 0 then
		table.insert(lines, "[crust] reasons: " .. table.concat(reasons, ", "))
	end

	return table.concat(lines, "\n")
end

---Write the ring and the summary to Crust/logs as JSON lines.
---@return string? path
function Recorder.export()
	if not (writefile and makefolder) then
		warn("[crust] this executor cannot write files")
		return nil
	end

	if not (isfolder and isfolder(FOLDER)) then
		makefolder(FOLDER)
	end

	if not (isfolder and isfolder(RECORDER_FOLDER)) then
		makefolder(RECORDER_FOLDER)
	end

	local lines = {}
	local first = Recorder.size < RECORDER_MAX and 1 or Recorder.head % RECORDER_MAX + 1
	for offset = 0, Recorder.size - 1 do
		local event = Recorder.events[(first - 1 + offset) % RECORDER_MAX + 1]
		local success, encoded = pcall(httpService.JSONEncode, httpService, event)
		if success then
			table.insert(lines, encoded)
		end
	end

	table.insert(lines, httpService:JSONEncode({ k = "SUMMARY", data = Recorder.summary() }))

	local path = string.format("%s/session-%d.jsonl", RECORDER_FOLDER, os.time())
	writefile(path, table.concat(lines, "\n"))
	return path
end

---Whether Side Dash M1 is running right now: one of its modes is on, and it was not switched off with its key.
---@return boolean
local function sideOn()
	return (Settings.sideClose or Settings.sideFar) and Crust.sideEnabled
end

---Whether Auto Block is running right now: switched on, and in Hold mode only while its key is down.
---@return boolean
local function active()
	return Settings.autoBlock and (Settings.blockMode ~= "Hold" or Crust.held)
end

---Run one part of the auto block. A failure is warned about, at most every few seconds per part, and does not stop
---the rest.
---@param name string
---@param callback function
local function guard(name, callback, ...)
	local success, message = pcall(callback, ...)
	if success then
		return
	end

	local now = os.clock()
	if now - (Crust.warnedAt[name] or 0) > 5 then
		Crust.warnedAt[name] = now
		warn("[crust] " .. name .. ": " .. tostring(message))
	end
end

---Press or release a key through the remote the game listens to, on our own character.
---@param payload table
---@return boolean
local function send(payload)
	local character = localPlayer.Character
	local communicate = character and character:FindFirstChild("Communicate")
	if not communicate then
		Recorder.key(payload.Goal, false)
		return false
	end

	communicate:FireServer(payload)
	Recorder.key(payload.Goal, true)
	return true
end

---Our own root part.
---@return BasePart?
local function getRoot()
	local character = localPlayer.Character
	return character and character:FindFirstChild("HumanoidRootPart")
end

---Whether we are knocked down or dead, and so cannot act.
---@return boolean
local function selfDown()
	local character = localPlayer.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not humanoid or humanoid.Health <= 0 then
		return true
	end

	local success, humanoidState = pcall(humanoid.GetState, humanoid)
	return success and DOWN_STATES[humanoidState] == true
end

---Whether a model has a child with one of these names.
---@param model Instance
---@param set table
---@return boolean
local function hasChild(model, set)
	for _, child in ipairs(model:GetChildren()) do
		if set[child.Name] then
			return true
		end
	end

	return false
end

---Whether we can answer this enemy at all right now: neither of us is in a state that makes it pointless.
---@param record table
---@return boolean
local function answerable(record)
	local character = localPlayer.Character
	if not character or selfDown() or hasChild(character, IGNORE_LOCAL) then
		return false
	end

	return record.root.Parent ~= nil and record.humanoid.Health > 0 and not hasChild(record.model, IGNORE_ENEMY)
end

---Why a gate is closed for an enemy we could otherwise answer.
---@param record table
---@return string code, string? which
function Recorder.whyBlocked(record)
	local character = localPlayer.Character
	if not character or selfDown() then
		return "GATE_DOWN"
	end

	for _, child in ipairs(character:GetChildren()) do
		if IGNORE_LOCAL[child.Name] then
			return "GATE_LOCAL_STATE", child.Name
		end
	end

	if not record.root.Parent or record.humanoid.Health <= 0 then
		return "GATE_ENEMY_DOWN"
	end

	for _, child in ipairs(record.model:GetChildren()) do
		if IGNORE_ENEMY[child.Name] then
			return "GATE_ENEMY_STATE", child.Name
		end
	end

	return "GATE_OTHER"
end

---The angle between where the enemy faces and the way to us, in degrees.
---@param record table
---@param toMe Vector3
---@return number?
function Recorder.aim(record, toMe)
	local look = record.root.CFrame.LookVector * FLAT
	if look.Magnitude < 0.01 or toMe.Magnitude < 0.01 then
		return nil
	end

	return roundTo(math.deg(math.acos(math.clamp(look.Unit:Dot(toMe.Unit), -1, 1))), 0)
end

---The angle between where we face and the way to the enemy, in degrees.
---@param toMe Vector3 the ground vector from the enemy to us
---@return number?
function Recorder.facing(toMe)
	local root = getRoot()
	if not root or toMe.Magnitude < 0.01 then
		return nil
	end

	local look = root.CFrame.LookVector * FLAT
	if look.Magnitude < 0.01 then
		return nil
	end

	return roundTo(math.deg(math.acos(math.clamp(look.Unit:Dot(-toMe.Unit), -1, 1))), 0)
end

---Record what became of a swing on the frame it was judged and not yet answered, or answered.
---@param item table
---@param record table
---@param toMe Vector3
---@param distance number
---@param later number? the distance in 100 ms at the current speeds
---@param inRange boolean
---@param aimed boolean
---@param ready boolean
---@param focused boolean
---@param now number
function Recorder.decision(item, record, toMe, distance, later, inRange, aimed, ready, focused, now)
	if not Settings.recorder then
		return
	end

	local code, which
	if item.holding then
		code = item.window and "POLICY_WINDOW" or "POLICY_SPAN"
	elseif not inRange then
		code = "OUT_OF_REACH"
	elseif not aimed then
		code = "NOT_AIMED_AT_US"
	elseif not ready then
		code, which = Recorder.whyBlocked(record)
	elseif not focused then
		code = "GATE_FOCUS"
	else
		return
	end

	item.reason = code
	local fields = { id = item.id, d = roundTo(distance, 1), pd = later and roundTo(later, 1) or nil, ang = Recorder.aim(record, toMe), face = Recorder.facing(toMe), x = which }
	if item.holding then
		fields.w = item.window
		fields.seen = roundTo(now - item.startedAt, 3)
		fields.left = roundTo(item.endsAt - now, 3)
	end

	Recorder.note(item, "DECIDE", code, fields)
end

---A swing stopped being followed.
---@param item table
---@param code string
function Recorder.done(item, code)
	if not Settings.recorder then
		return
	end

	Recorder.log("END", { id = item.id, r = code, pressed = item.holdAt ~= nil, held = item.holdAt and roundTo(os.clock() - item.holdAt, 3) or nil })
end

---Say why block was wanted and not pressed.
---@param now number
function Recorder.gate(now)
	if not Settings.recorder or Block.holding then
		Recorder.lastReason[Block] = nil
		return
	end

	local code
	if now < Block.pausedUntil then
		code = "GATE_OWN_M1"
	elseif userInputService:IsKeyDown(BLOCK_KEY) then
		code = "GATE_USER_F"
	elseif selfDown() then
		code = "GATE_DOWN"
	end

	if code then
		Recorder.note(Block, "GATE", code, {})
	else
		Recorder.lastReason[Block] = nil
	end
end

---Press or let go of block to match the holds.
---@param now number
function Block.update(now)
	local wanted = false
	for owner, deadline in pairs(Block.holds) do
		if deadline <= now then
			Block.holds[owner] = nil
		else
			wanted = true
		end
	end

	if wanted then
		Recorder.gate(now)
		if not Block.holding and now >= Block.pausedUntil and not userInputService:IsKeyDown(BLOCK_KEY) and not selfDown() then
			Block.holding = send(PRESS)
		end

		return
	end

	if Block.holding then
		Block.holding = false
		if not userInputService:IsKeyDown(BLOCK_KEY) then
			send(RELEASE)
		end
	end
end

---Hold block for this owner from now.
---@param owner table
---@param seconds number
---@param now number
function Block.hold(owner, seconds, now)
	Block.holds[owner] = now + seconds
	Block.update(now)
end

---Drop one owner's hold.
---@param owner table
---@param now number
function Block.cut(owner, now)
	if Block.holds[owner] ~= nil then
		Block.holds[owner] = nil
		Block.update(now)
	end
end

---Let go of block and keep it down for a moment, so an M1 of ours can go out (the game ignores an M1 while block is up).
---Holds stay in place and block comes back on its own when the pause is over.
---@param seconds number
---@param now number
---@param always boolean? let go even when this script is not holding block
function Block.pause(seconds, now, always)
	if always or Block.holding then
		Block.holding = false
		Block.pausedUntil = now + seconds
		send(RELEASE)
	end
end

---Forget every hold, and let go of block when asked to.
---@param release boolean?
function Block.reset(release)
	table.clear(Block.holds)
	local was = Block.holding
	Block.holding = false
	if was and release and not userInputService:IsKeyDown(BLOCK_KEY) then
		send(RELEASE)
	end
end

---Whether an animation is an M1 swing or an M1 uppercut.
---@param id string
---@return boolean
local function isM1Animation(id)
	local number = tonumber(id)
	return number ~= nil and (M1_IDS[number] == true or UPPERCUT_IDS[number] == true)
end

---The numeric id of an animation track, or nil.
---@param track AnimationTrack
---@return number?
local function animationNumber(track)
	local id = getAnimationId(track)
	return id and tonumber(id) or nil
end

---Half the round trip, so a hold lasts until the server has seen the swing end.
---@param now number
---@return number
local function pingLead(now)
	if now - pingAt >= 0.5 then
		pingAt = now
		local success, value = pcall(function()
			return statsService.Network.ServerStatsItem["Data Ping"]:GetValue()
		end)
		pingValue = success and type(value) == "number" and math.clamp(value / 2000, 0, PING_MAX) or 0
	end

	return pingValue
end

---A swing is followed: note it and keep it for the hits that may follow.
---@param item table
---@param record table
---@param track AnimationTrack?
function Recorder.swingStart(item, record, track)
	Recorder.nextId += 1
	item.id = Recorder.nextId
	if not Settings.recorder then
		return
	end

	local now = os.clock()
	while #Recorder.swings > 0 and now - Recorder.swings[1].at > 3 do
		table.remove(Recorder.swings, 1)
	end

	local anim = track and animationNumber(track) or "marker"
	table.insert(Recorder.swings, { id = item.id, item = item, enemy = record.model.Name, anim = anim, at = now })

	local root = getRoot()
	local distance
	if root and record.root then
		local dx, dz = record.root.Position.X - root.Position.X, record.root.Position.Z - root.Position.Z
		distance = math.sqrt(dx * dx + dz * dz)
	end

	Recorder.log("SWING", {
		id = item.id,
		e = record.model.Name,
		a = anim,
		s = track and Recorder.source or "marker",
		tp = track and roundTo(track.TimePosition, 3) or nil,
		len = track and roundTo(track.Length, 3) or nil,
		spd = track and roundTo(track.Speed, 2) or nil,
		ping = roundTo(item.ping, 3),
		d = distance and roundTo(distance, 1) or nil,
	})
end

---An M1 track the game played again while the last play of it was still remembered: it is a new swing, and it is
---followed like any other. The game reuses one track object for the same animation.
---@param record table
---@param track AnimationTrack
---@param id string
---@return boolean restarted
function AutoBlock.restarted(record, track, id)
	local was = record.blockStart[track]
	if not was or not isM1Animation(id) then
		return false
	end

	local playStart = os.clock() - track.TimePosition / (track.Speed > 0 and track.Speed or 1)
	if playStart - was <= 0.15 then
		return false
	end

	Recorder.log("REPLAY", { e = record.model.Name, a = tonumber(id), gap = roundTo(playStart - was, 3) })
	return true
end

---How far an enemy will be across the ground after some seconds, if it and we keep our speed.
---@param record table
---@param toMe Vector3 the ground vector from the enemy to us
---@param distance number
---@param seconds number
---@return number
local function predictedDistance(record, toMe, distance, seconds)
	if seconds <= 0 or distance < 0.01 then
		return distance
	end

	local root = getRoot()
	if not root then
		return distance
	end

	local closing = ((record.root.AssemblyLinearVelocity - root.AssemblyLinearVelocity) * FLAT):Dot(toMe.Unit)
	return math.max(distance - closing * seconds, 0)
end

---An animation that is not in the M1 list started while the game's M1 marker was on the enemy: a possible missing id.
---@param record table
---@param track AnimationTrack
---@param id string
function Recorder.candidate(record, track, id)
	if not Settings.recorder then
		return
	end

	local marker = record.m1ing
	local number = tonumber(id)
	if not (number and marker and marker.Parent) or OTHER_IDS[number] or track.TimePosition >= 0.3 then
		return
	end

	local seen = Recorder.candidates[number]
	Recorder.candidates[number] = (seen or 0) + 1
	if not seen then
		Recorder.log("CAND", { e = record.model.Name, a = number, tp = roundTo(track.TimePosition, 3) })
	end
end

---Whether an enemy is within this many studs across the ground, without making any vectors.
---@param record table
---@param myPos Vector3
---@param reach number
---@return boolean
local function isNear(record, myPos, reach)
	local position = record.root.Position
	local dx, dz = position.X - myPos.X, position.Z - myPos.Z
	return dx * dx + dz * dz <= reach * reach
end

---How far an enemy is across the ground right now, and the ground vector from it to us.
---@param record table
---@param myPos Vector3
---@return number distance, Vector3 toMe
local function flatOffset(record, myPos)
	local position = record.root.Position
	local toMe = Vector3.new(myPos.X - position.X, 0, myPos.Z - position.Z)
	return toMe.Magnitude, toMe
end

---Whether a swing is meant for us. Up close the enemy is never asked to face us, because an M1 turns toward its target
---while it swings (the log: 7 of 7 hits that an aim test refused inside 9 studs landed); further out only an enemy facing
---clearly away is left alone.
---@param record table
---@param toMe Vector3 the ground vector from the enemy to us
---@param distance number
---@return boolean
local function swingAimed(record, toMe, distance)
	if distance <= AIM_FREE then
		return true
	end

	local look = record.root.CFrame.LookVector * FLAT
	if look.Magnitude < 0.01 then
		return true
	end

	return math.acos(math.clamp(look.Unit:Dot(toMe.Unit), -1, 1)) <= AIM_FAR
end

---Drop one swing's hold.
---@param item table
local function blockCut(item)
	Block.cut(item, os.clock())
end

---Whether a swing was cut short: the enemy was ragdolled, frozen or launched.
---@param record table
---@return boolean
local function swingCancelled(record)
	local model = record.model
	return model:FindFirstChild("Ragdoll") ~= nil or model:FindFirstChild("Freeze") ~= nil or model:FindFirstChild("BeingLaunched") ~= nil
end

---How long block stays up past a swing's end: the window policy ends on its own tail, so only the ping is added.
---@param item table
---@return number
local function settleOf(item)
	return (item.window and 0 or Settings.blockHold / 1000) + item.ping
end

---Put a swing on the window policy once its animation's hit time is known: block goes up shortly before the hit and
---comes down shortly after it, instead of staying up for the whole swing.
---@param item table
---@param now number
local function windowApply(item, now)
	if Settings.blockPolicy ~= "Window" or item.window or not item.animId or not item.swingStart then
		return
	end

	local hit = HIT_TIMES[item.animId]
	if not hit then
		return
	end

	item.window = hit
	item.hitAt = item.swingStart + hit
	item.pressAt = item.hitAt - Settings.windowLead / 1000 - item.ping
	item.endsAt = math.min(item.endsAt, item.hitAt + Settings.windowTail / 1000)

	-- A hold that was started before the animation was known is cut down to the window.
	if item.holding then
		Block.hold(item, math.max(item.endsAt + settleOf(item) - now, 0.02), now)
	end
end

---Judge one swing: block it if it is a threat, and say whether it is over.
---@param item table
---@param now number
---@param myPos Vector3
---@return boolean done
local function blockJudge(item, now, myPos)
	local record, track = item.record, item.track
	if not record.alive or not record.root.Parent or selfDown() then
		Recorder.done(item, "ENEMY_GONE_OR_SELF_DOWN")
		blockCut(item)
		return true
	end

	-- A swing that was cut short stops blocking at once, however much of its track was left.
	if swingCancelled(record) or (track and not track.IsPlaying and now < item.endsAt - CUT_SLACK) then
		Recorder.done(item, "SWING_CANCELLED")
		blockCut(item)
		return true
	end

	local settle = settleOf(item)

	-- The game's own marker ends the swing when it goes, once it has been seen, and never sooner than a minimum hold.
	local marker = item.marker or record.m1ing
	if marker and marker.Parent then
		item.sawMarker = true
	elseif item.sawMarker and not item.gone and (not item.holdAt or now - item.holdAt >= MIN_HOLD) then
		item.gone = now
		item.endsAt = math.min(item.endsAt, now)
		if item.holding then
			Block.hold(item, settle, now)
		end
	end

	if now >= item.endsAt + settle then
		Recorder.done(item, "SWING_END")
		blockCut(item)
		return true
	end

	local distance, toMe = flatOffset(record, myPos)
	if item.holding then
		if distance > item.range + RELEASE_PAST then
			Recorder.done(item, "RELEASE_RANGE")
			blockCut(item)
			return true
		end

		-- A marker lasts as long as the swing does, so its hold is renewed for as long as it is there (a window has its own end).
		if item.marker and not item.gone and not item.window then
			Block.hold(item, MARKER_RENEW + item.ping, now)
		end

		return false
	end

	local lookAhead = Settings.blockPredict / 1000
	local reach = predictedDistance(record, toMe, distance, lookAhead)
	local inRange = distance <= item.range or reach <= item.range
	local later = Settings.recorder and predictedDistance(record, toMe, distance, 0.1) or nil
	local aimed = inRange and swingAimed(record, toMe, distance)
	local ready = aimed and answerable(record)
	local focused = not (isrbxactive and not isrbxactive())
	if aimed and ready and focused and (not item.pressAt or now >= item.pressAt) then
		item.holding = true
		item.holdAt = now
		AutoBlock.count += 1

		if Crust.blockStat then
			Crust.blockStat.Text = string.format("%d blocked  |  last: %s", AutoBlock.count, record.model.Name)
		end

		if item.marker and not item.gone and not item.window then
			Block.hold(item, MARKER_RENEW + item.ping, now)
		else
			Block.hold(item, math.max(item.endsAt + settle - now, settle), now)
		end
	end

	Recorder.decision(item, record, toMe, distance, later, inRange, aimed, ready, focused, now)
	return false
end

---Start following a swing.
---@param record table
---@param track AnimationTrack?
---@param marker Instance?
local function blockAdd(record, track, marker)
	local now = os.clock()
	local item = { record = record, track = track, marker = marker, holding = false, ping = pingLead(now) }
	item.startedAt = now
	item.range = Settings.blockRange
	if track then
		local speed = track.Speed > 0 and track.Speed or 1
		local length = track.Length > 0 and track.Length or FALLBACK
		item.endsAt = now - track.TimePosition / speed + length / speed
		item.animId = animationNumber(track)
		item.swingStart = now - track.TimePosition / speed
		windowApply(item, now)
	else
		item.endsAt = now + MARKER_MAX
	end

	table.insert(AutoBlock.list, item)
	Recorder.swingStart(item, record, track)

	-- Judged on the spot, so the block goes up on the frame the swing is seen.
	local root = getRoot()
	if not root then
		return
	end

	if blockJudge(item, now, root.Position) then
		table.remove(AutoBlock.list, table.find(AutoBlock.list, item))
	end
end

---An enemy played an animation: an M1 swing or an M1 uppercut is followed.
---@param record table
---@param track AnimationTrack
---@param id string
function AutoBlock.onTrack(record, track, id)
	if not active() or not record.ready or not record.alive or not track.IsPlaying then
		return
	end

	-- A track the game plays again is a new swing once the last play of it has restarted.
	if record.blockDone[track] then
		if not AutoBlock.restarted(record, track, id) then
			return
		end

		record.blockDone[track] = nil
	end

	if not isM1Animation(id) then
		Recorder.candidate(record, track, id)
		return
	end

	record.blockDone[track] = true
	record.blockStart[track] = os.clock() - track.TimePosition / (track.Speed > 0 and track.Speed or 1)
	pcall(function()
		local connection
		connection = track.Stopped:Connect(function()
			connection:Disconnect()
			local playStart = record.blockStart[track]
			task.delay(0.3, function()
				-- A newer play of the same track keeps its own mark.
				if record.blockStart[track] == playStart then
					record.blockDone[track] = nil
				end
			end)
		end)
	end)

	-- The marker may have been followed first: the swing is then the same one, now with its real length.
	for _, item in ipairs(AutoBlock.list) do
		if item.record == record and item.marker and not item.track and not item.gone then
			local speed = track.Speed > 0 and track.Speed or 1
			local length = track.Length > 0 and track.Length or FALLBACK
			item.track = track
			item.endsAt = os.clock() - track.TimePosition / speed + length / speed
			item.animId = animationNumber(track)
			item.swingStart = os.clock() - track.TimePosition / speed
			windowApply(item, os.clock())
			Recorder.log("ATTACH", { id = item.id, a = animationNumber(track), tp = roundTo(track.TimePosition, 3) })
			return
		end
	end

	blockAdd(record, track, nil)
end

---The game marked an enemy as in the middle of an M1: followed when nothing else is being followed for it and it is not
---playing an animation that is known to be something else.
---@param record table
---@param marker Instance
function AutoBlock.onMarker(record, marker)
	record.m1ing = marker
	if not active() or not record.ready or not record.alive then
		return
	end

	for _, item in ipairs(AutoBlock.list) do
		if item.record == record and not item.gone then
			return
		end
	end

	-- Read live: the cached list can predate an animation that started after the last scan.
	local success, tracks = pcall(record.source.GetPlayingAnimationTracks, record.source)
	for _, track in ipairs(success and tracks or {}) do
		local number = animationNumber(track)
		if number and track.IsPlaying and OTHER_IDS[number] then
			return
		end
	end

	blockAdd(record, nil, marker)
end

---Let go of every swing.
function AutoBlock.reset()
	for _, item in ipairs(AutoBlock.list) do
		blockCut(item)
	end

	table.clear(AutoBlock.list)
end

---Judge every swing being followed.
---@param now number
---@param root BasePart
function AutoBlock.judge(now, root)
	if #AutoBlock.list == 0 then
		return
	end

	local myPos = root.Position
	for index = #AutoBlock.list, 1, -1 do
		if blockJudge(AutoBlock.list[index], now, myPos) then
			table.remove(AutoBlock.list, index)
		end
	end
end

---Remember that a track was handled, and forget it a moment after it stops: the game plays the same track object again,
---so the next time is seen as a new one.
---@param done table
---@param track AnimationTrack
local function forgetTrack(done, track)
	done[track] = true
	pcall(function()
		local connection
		connection = track.Stopped:Connect(function()
			connection:Disconnect()
			task.delay(0.3, function()
				done[track] = nil
			end)
		end)
	end)
end

-- Shove M1. An enemy's shove is answered with an M1 that cuts it off. The shove is found from its animation or its
-- marker, once, and answered as soon as the enemy is inside the zone (or will be by the time the M1 is judged, as a
-- shove lunges) and facing us, once the delay is up.

local IGNORE_M1 = setOf({ "Counter", "AbsoluteImmortal", "AtomicCounter", "HunterCounter", "UpFrames", "Ragdoll", "ForceField", "CanBringUp" })

---Whether an M1 can land on this enemy.
---@param record table
---@return boolean
local function canM1(record)
	local character = localPlayer.Character
	if character and character:FindFirstChild("CanBringUp") then
		return false
	end

	return not hasChild(record.model, IGNORE_M1)
end

---Send an M1. The game ignores one while block is up, so block is let go of first whenever the player may be holding
---it (the key is down, or this is a touch screen), and picked up again after the swing if the key is still down.
---@param hold number
---@return boolean sent False when the gap after the last M1 has not passed, or we cannot act.
local function sendM1(hold)
	local now = os.clock()
	local character = localPlayer.Character
	if Crust.dead or now < M1.nextAt or not (character and character:FindFirstChild("Communicate")) or selfDown() then
		return false
	end

	M1.nextAt = now + math.max(M1_GAP, hold + 0.02)

	local blocking = userInputService:IsKeyDown(BLOCK_KEY)
	-- Our own block is dropped for the swing and comes back on its own while a hold is still on.
	Block.pause(hold + 0.06, now, blocking or userInputService.TouchEnabled)

	send({ Goal = "LeftClick", Mobile = true })
	task.delay(hold, function()
		-- A click that was started is always finished, even if the script is gone by then.
		send({ Goal = "LeftClickRelease", Mobile = true })
	end)

	if blocking then
		task.delay(M1_RESUME, function()
			if not Crust.dead and userInputService:IsKeyDown(BLOCK_KEY) and not userInputService:GetFocusedTextBox() then
				send(PRESS)
			end
		end)
	end

	return true
end

---How far an enemy is across the ground, or a moment from now when that is nearer, and the way to us.
---@param record table
---@param myPos Vector3
---@return number, Vector3
local function shoveDistance(record, myPos)
	local toMe = (myPos - record.root.Position) * FLAT
	local velocity = record.root.AssemblyLinearVelocity * FLAT
	local ahead = (myPos - (record.root.Position + velocity * SHOVE_LOOKAHEAD)) * FLAT
	return math.min(toMe.Magnitude, ahead.Magnitude), toMe
end

---Whether a shove can be answered now: close enough, aimed our way (not asked of an enemy on top of us), and neither of
---us in a state that makes it pointless.
---@param record table
---@param myPos Vector3
---@return boolean
local function shoveReady(record, myPos)
	local distance, toMe = shoveDistance(record, myPos)
	if distance > SHOVE_RANGE then
		return false
	end

	if distance > SHOVE_CLOSE and toMe.Magnitude > 0.01 then
		local look = record.root.CFrame.LookVector * FLAT
		if look.Magnitude > 0.01 and look.Unit:Dot(toMe.Unit) < SHOVE_AIM then
			return false
		end
	end

	return answerable(record)
end

---Point us at the face lock's enemy. Shift lock (and AutoRotate) turn the character toward the camera every frame, so
---the turn is written again on every step for a short while, the last one after the camera has had its say.
local function faceApply()
	local lock = Shove.face
	if not lock then
		return
	end

	local character = localPlayer.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if os.clock() > lock.untilAt or not root or not humanoid or not lock.root.Parent then
		if humanoid then
			humanoid.AutoRotate = lock.autoRotate
		end

		Shove.face = nil
		pcall(runService.UnbindFromRenderStep, runService, FACE_BIND)
		return
	end

	humanoid.AutoRotate = false
	local offset = (lock.root.Position - root.Position) * FLAT
	if offset.Magnitude > 0.1 then
		root.CFrame = CFrame.new(root.Position, root.Position + offset.Unit)
	end
end

---Turn to the shover for the swing and keep facing it for a moment.
---@param record table
---@param enabled boolean? Whether to turn at all; the Shove M1 setting when left out.
local function shoveTurn(record, enabled)
	if enabled == nil then
		enabled = Settings.shoveFace
	end

	if not enabled then
		return
	end

	local character = localPlayer.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not humanoid then
		return
	end

	local now = os.clock()
	if Shove.face then
		Shove.face.root = record.root
		Shove.face.untilAt = now + SHOVE_FACE_HOLD
	else
		Shove.face = { root = record.root, untilAt = now + SHOVE_FACE_HOLD, autoRotate = humanoid.AutoRotate }
		pcall(runService.BindToRenderStep, runService, FACE_BIND, Enum.RenderPriority.Last.Value, faceApply)
	end

	faceApply()
end

---Answer the shoves being followed whose delay is up and whose enemy is in reach: the nearest first, one click at a
---time.
---@param now number
---@param myPos Vector3
function Shove.answer(now, myPos)
	for index = #Shove.list, 1, -1 do
		local item = Shove.list[index]
		local record, track = item.record, item.track
		local gone = not record.alive or not record.root.Parent
		if track and not track.IsPlaying then
			gone = true
		elseif not track and not (item.marker and item.marker.Parent) then
			gone = true
		elseif now - item.seenAt > SHOVE_LIFE then
			gone = true
		elseif record.shoveAt and record.shoveAt >= item.seenAt then
			-- Another signal already answered this shove.
			gone = true
		end

		if gone then
			table.remove(Shove.list, index)
		end
	end

	if #Shove.list == 0 or now < M1.nextAt or (isrbxactive and not isrbxactive()) then
		return
	end

	local best, bestDistance
	for _, item in ipairs(Shove.list) do
		if now >= item.dueAt and shoveReady(item.record, myPos) and canM1(item.record) then
			local distance = shoveDistance(item.record, myPos)
			if not best or distance < bestDistance then
				best, bestDistance = item, distance
			end
		end
	end

	if not best then
		return
	end

	-- The delay counts from the moment the shove is seen, so a shove that only comes into range later is answered as
	-- soon as it does, with nothing added on top.
	local record = best.record
	shoveTurn(record)
	if not sendM1(SHOVE_HOLD) then
		return
	end

	record.shoveAt = now
	table.insert(Shove.again, { record = record, track = best.track, marker = best.marker, at = now + SHOVE_REPEAT, until_ = best.seenAt + SHOVE_LIFE + 0.3 })
	if best.track then
		forgetTrack(record.shoveDone, best.track)
	end

	if best.marker then
		record.shoveDone[best.marker] = true
	end

	table.remove(Shove.list, table.find(Shove.list, best))
	Shove.count += 1

	if Crust.shoveStat then
		Crust.shoveStat.Text = string.format("%d answered  |  %d ms", Shove.count, math.floor((os.clock() - best.seenAt) * 1000 + 0.5))
	end
end

---A shove that is still going a moment after the M1 went out was not stopped (the click was dropped, or the enemy
---was not yet hittable): swing once more.
---@param now number
---@param myPos Vector3
function Shove.repeatPass(now, myPos)
	for index = #Shove.again, 1, -1 do
		local item = Shove.again[index]
		local record = item.record
		local going = (item.track and item.track.IsPlaying) or (item.marker and item.marker.Parent)
		if not going or not record.alive or not record.root.Parent or now > item.until_ then
			table.remove(Shove.again, index)
		elseif now >= item.at and now >= M1.nextAt and shoveReady(record, myPos) and canM1(record) then
			shoveTurn(record)
			if sendM1(SHOVE_HOLD) then
				table.remove(Shove.again, index)
			end
		end
	end
end

---Answer on this very frame, for a shove whose event has just fired.
local function shoveNow()
	local root = getRoot()
	if root and #Shove.list > 0 then
		Shove.answer(os.clock(), root.Position)
	end
end

---An enemy played an animation. A shove is queued, once, whether or not it is in range yet.
---@param record table
---@param track AnimationTrack
---@param id string
function Shove.onTrack(record, track, id)
	if not Settings.shoveM1 or not record.ready or not record.alive or tonumber(id) ~= SHOVE_ID or record.shoveDone[track] then
		return
	end

	for _, item in ipairs(Shove.list) do
		if item.track == track then
			return
		end
	end

	local now = os.clock()
	if record.shoveAt and now - record.shoveAt < SHOVE_COOLDOWN then
		forgetTrack(record.shoveDone, track)
		return
	end

	local seenAt = now - track.TimePosition
	table.insert(Shove.list, { record = record, track = track, seenAt = seenAt, dueAt = seenAt + Settings.shoveDelay / 1000 })
	shoveNow()
end

---A shove marker is in the enemy: it appeared just now, or it is found there by the scan. It is followed for as long as
---it is there. If the animation already queued this shove, or this marker was answered, nothing happens.
---@param record table
---@param marker Instance
function Shove.onMarker(record, marker)
	if not Settings.shoveM1 or not record.ready or not record.alive or record.shoveDone[marker] then
		return
	end

	local now = os.clock()
	if record.shoveAt and now - record.shoveAt < SHOVE_COOLDOWN then
		record.shoveDone[marker] = true
		return
	end

	for _, item in ipairs(Shove.list) do
		if item.record == record then
			return
		end
	end

	table.insert(Shove.list, { record = record, marker = marker, seenAt = now, dueAt = now + Settings.shoveDelay / 1000 })
	shoveNow()
end

---Forget everything a shove was about to do.
function Shove.reset()
	table.clear(Shove.list)
	table.clear(Shove.again)
	if Shove.face then
		Shove.face.untilAt = 0
		faceApply()
	end
end

-- Side Dash M1. An enemy's side dash is answered with an M1 on the very frame it is seen, which is when the game lets the
-- M1 catch it: one that waits for the dash to end misses. The dash is found from its animation or its marker, once, and
-- answered as soon as the enemy is inside a mode's range (close first, then far), facing us, and that mode's delay is up.

---The delay, in seconds, of the mode that covers a dash this far away, or nothing when neither does.
---@param distance number
---@return number?
local function sideDelay(distance)
	if Settings.sideClose and distance <= Settings.sideCloseRange then
		return Settings.sideCloseDelay / 1000
	end

	if Settings.sideFar and distance <= Settings.sideFarRange then
		return Settings.sideFarDelay / 1000
	end

	return nil
end

---Whether a track is a side dash: by its animation, or by its name for a dash whose id is not known.
---@param track AnimationTrack
---@param id string
---@return boolean
local function sideTrack(track, id)
	if SIDE_IDS[tonumber(id) or 0] then
		return true
	end

	local name = string.lower(track.Name)
	return name:find("side", 1, true) ~= nil and name:find("dash", 1, true) ~= nil
end

---Answer the dashes being followed whose mode covers them and whose delay is up: the nearest first, one click at a time.
---@param now number
---@param myPos Vector3
function SideDash.answer(now, myPos)
	for index = #SideDash.list, 1, -1 do
		local item = SideDash.list[index]
		local record, track = item.record, item.track
		local gone = not record.alive or not record.root.Parent or now - item.seenAt > SIDE_LIFE
		if track and not track.IsPlaying then
			gone = true
		elseif not track and not (item.marker and item.marker.Parent) then
			gone = true
		elseif record.sideAt and record.sideAt >= item.seenAt then
			-- Another signal already answered this dash.
			gone = true
		end

		if gone then
			table.remove(SideDash.list, index)
		end
	end

	if #SideDash.list == 0 or now < M1.nextAt or (isrbxactive and not isrbxactive()) then
		return
	end

	local best, bestDistance
	for _, item in ipairs(SideDash.list) do
		local record = item.record
		local distance = flatOffset(record, myPos)
		local delay = sideDelay(distance)
		if delay and now >= item.seenAt + delay and answerable(record) and canM1(record) then
			if not best or distance < bestDistance then
				best, bestDistance = item, distance
			end
		end
	end

	if not best then
		return
	end

	local record = best.record
	shoveTurn(record, Settings.sideFace)
	if not sendM1(SIDE_HOLD) then
		return
	end

	record.sideAt = now
	table.remove(SideDash.list, table.find(SideDash.list, best))
	SideDash.count += 1

	if Crust.sideStat then
		Crust.sideStat.Text = string.format("%d caught  |  %d ms after the dash began", SideDash.count, math.floor((os.clock() - best.seenAt) * 1000 + 0.5))
	end
end

---Answer on this very frame, for a dash whose event has just fired.
local function sideNow()
	local root = getRoot()
	if root and #SideDash.list > 0 then
		SideDash.answer(os.clock(), root.Position)
	end
end

---Queue a dash once, whether or not it is in range yet, and answer it at once if it can be.
---@param record table
---@param item table
local function sideQueue(record, item)
	for _, queued in ipairs(SideDash.list) do
		if queued.record == record then
			return
		end
	end

	table.insert(SideDash.list, item)

	local root = getRoot()
	if root and Crust.sideStat then
		local distance = flatOffset(record, root.Position)
		Crust.sideStat.Text = string.format("seen %s at %d studs  |  %d caught", item.track and "track" or "marker", math.floor(distance + 0.5), SideDash.count)
	end

	sideNow()
end

---An enemy played an animation.
---@param record table
---@param track AnimationTrack
---@param id string
function SideDash.onTrack(record, track, id)
	if not sideOn() or not record.ready or not record.alive or record.sideDone[track] or not sideTrack(track, id) then
		return
	end

	forgetTrack(record.sideDone, track)

	local now = os.clock()
	if record.sideAt and now - record.sideAt < SIDE_COOLDOWN then
		return
	end

	sideQueue(record, { record = record, track = track, seenAt = now - track.TimePosition })
end

---A side dash marker is in the enemy: it appeared just now, or it is found there by the scan.
---@param record table
---@param marker Instance
function SideDash.onMarker(record, marker)
	if not sideOn() or not record.ready or not record.alive or record.sideDone[marker] then
		return
	end

	record.sideDone[marker] = true

	local now = os.clock()
	if record.sideAt and now - record.sideAt < SIDE_COOLDOWN then
		return
	end

	sideQueue(record, { record = record, marker = marker, seenAt = now })
end

---Forget everything a dash was about to do.
function SideDash.reset()
	table.clear(SideDash.list)
end

-- Consecutive Block. A string of punches is blocked from the first frame it is aimed at us in reach, and the block is
-- let go of a moment before the string ends, so the player can M1 back in its endlag. The hold is renewed every frame
-- instead of held open, so nothing can leave block stuck, and the aim test is the one the auto block uses.

---Let go of one string's block.
---@param item table
local function consecRelease(item)
	Block.cut(item, os.clock())
end

---Follow a string from the moment it starts.
---@param record table
---@param track AnimationTrack
---@param id string
function Consec.onTrack(record, track, id)
	if not Settings.consecBlock or not record.ready or not record.alive or tonumber(id) ~= CONSEC_ID or record.consecDone[track] then
		return
	end

	for _, item in ipairs(Consec.list) do
		if item.track == track then
			return
		end
	end

	forgetTrack(record.consecDone, track)

	local now = os.clock()
	local speed = track.Speed > 0 and track.Speed or 1
	local length = track.Length > 0 and track.Length or CONSEC_FALLBACK
	local began = now - track.TimePosition / speed
	table.insert(Consec.list, { record = record, track = track, holding = false, endsAt = began + length / speed, ping = pingLead(now) })

	-- Judged on the spot, so the block goes up on the frame the string is seen.
	local root = getRoot()
	if root then
		Consec.judge(now, root)
	end
end

---Block the strings that are aimed at us in reach, and finish the ones that are over.
---@param now number
---@param root BasePart
function Consec.judge(now, root)
	if not Settings.consecBlock then
		if #Consec.list > 0 then
			Consec.reset()
		end

		return
	end

	local myPos = root.Position

	for index = #Consec.list, 1, -1 do
		local item = Consec.list[index]
		local record, track = item.record, item.track
		local over = not track.IsPlaying or now >= item.endsAt - Settings.consecLead / 1000
		local dead = not record.alive or not record.root.Parent or selfDown() or swingCancelled(record)
		if dead or over then
			if item.holding then
				consecRelease(item)
			end

			table.remove(Consec.list, index)
		else
			local distance, toMe = flatOffset(record, myPos)
			if item.holding then
				if distance > CONSEC_RANGE + RELEASE_PAST then
					item.holding = false
					consecRelease(item)
				else
					Block.hold(item, MARKER_RENEW + item.ping, now)
				end
			else
				local aimed = distance <= CONSEC_RANGE and swingAimed(record, toMe, distance)
				if aimed and answerable(record) and not (isrbxactive and not isrbxactive()) then
					item.holding = true
					Consec.count += 1
					Block.hold(item, MARKER_RENEW + item.ping, now)
				end
			end
		end
	end
end

---Let go of everything.
function Consec.reset()
	for _, item in ipairs(Consec.list) do
		if item.holding then
			consecRelease(item)
		end
	end

	table.clear(Consec.list)
end

-- Front Dash Block. An enemy that dashes straight at us is blocked from the first frame it is seen. A dash is told by
-- how it moves, so no animation id is needed: it is fast, it heads for us and it moves the way it faces (a side dash
-- moves across us, a back dash away). Its animation is told as well when the track is named like one. Hold time Inf keeps
-- block up until the dash has slowed down; a number lets go after that long. M1 on end sends an M1 the frame block goes.
local FRONT_SPEED = 35
local FRONT_END_SPEED = 20
local FRONT_CLOSING = 0.75
local FRONT_FACING = 0.6
local FRONT_MIN = 0.12
local FRONT_MAX = 1.2
local FRONT_RENEW = 0.12
local FRONT_COOLDOWN = 0.6
local FRONT_M1_RANGE = 10
local FRONT_M1_WINDOW = 0.2
local FRONT_M1_HOLD = 0.04
local FRONT_IDS = {}

---How an enemy moves across the ground right now: its speed, how much of it is toward us, how much of it is the way it
---faces, and how far away it is.
---@param record table
---@param myPos Vector3
---@return number speed, number closing, number facing, number distance
local function frontMotion(record, myPos)
	local distance, toMe = flatOffset(record, myPos)
	local velocity = record.root.AssemblyLinearVelocity * FLAT
	local speed = velocity.Magnitude
	if distance < 0.01 or speed < 0.01 then
		return 0, 0, 0, distance
	end

	local direction = velocity.Unit
	local look = record.root.CFrame.LookVector * FLAT
	local facing = look.Magnitude > 0.01 and direction:Dot(look.Unit) or 0
	return speed, direction:Dot(toMe.Unit), facing, distance
end

---Whether a dash of this enemy is already followed.
---@param record table
---@return boolean
local function frontFollowed(record)
	for _, item in ipairs(FrontDash.list) do
		if item.record == record then
			return true
		end
	end

	return false
end

---Follow a dash from this frame: block goes up now, and stays up for the hold time or for as long as the dash lasts.
---@param record table
---@param source string
---@param now number
---@param speed number
---@param distance number
local function frontStart(record, source, now, speed, distance)
	local item = { record = record, startedAt = now, ping = pingLead(now) }
	if Settings.frontHold > 0 then
		item.holdFor = Settings.frontHold / 1000
		Block.hold(item, item.holdFor, now)
	else
		Block.hold(item, FRONT_RENEW + item.ping, now)
	end

	table.insert(FrontDash.list, item)
	FrontDash.count += 1

	if Crust.frontStat then
		Crust.frontStat.Text = string.format("%d blocked  |  last: %s", FrontDash.count, record.model.Name)
	end

	if Settings.recorder then
		-- The animations the dasher is playing, so the dash animation can be learned from the log.
		local ids = {}
		pcall(function()
			for _, track in ipairs(record.source:GetPlayingAnimationTracks()) do
				table.insert(ids, animationNumber(track))
			end
		end)

		Recorder.log("FRONT", { e = record.model.Name, src = source, spd = roundTo(speed, 1), d = roundTo(distance, 1), ids = ids })
	end
end

---Send the M1 that ends a dash, when the enemy is close and nothing stops it.
---@param item table
---@param now number
---@param myPos Vector3
---@return boolean sent
local function frontM1(item, now, myPos)
	local record = item.record
	if not Settings.frontM1 or not record.alive or not record.root.Parent or not answerable(record) or not canM1(record) then
		return false
	end

	if flatOffset(record, myPos) > FRONT_M1_RANGE or (isrbxactive and not isrbxactive()) then
		return false
	end

	return sendM1(FRONT_M1_HOLD)
end

---The hold is over: let go of block, and M1 on the same frame when that is wanted.
---@param item table
---@param now number
---@param myPos Vector3
local function frontEnd(item, now, myPos)
	Block.cut(item, now)
	item.record.frontAt = now
	item.ended = true
	item.m1Until = now + FRONT_M1_WINDOW

	if not Settings.frontM1 or frontM1(item, now, myPos) then
		item.m1Until = now - 1
	end
end

---Follow the dashes being blocked, and find new ones.
---@param now number
---@param myPos Vector3
function FrontDash.judge(now, myPos)
	for index = #FrontDash.list, 1, -1 do
		local item = FrontDash.list[index]
		local record = item.record
		local done = false

		if item.ended then
			-- An M1 that could not go out on the frame block did (the gap after our last M1) is tried for a moment.
			done = now > item.m1Until or frontM1(item, now, myPos)
		elseif not record.alive or not record.root.Parent or selfDown() or swingCancelled(record) then
			Block.cut(item, now)
			done = true
		else
			local age = now - item.startedAt
			if item.holdFor then
				if age >= item.holdFor then
					frontEnd(item, now, myPos)
				end
			else
				local speed, closing = frontMotion(record, myPos)
				if speed >= FRONT_END_SPEED and closing > 0 then
					item.movingAt = now
				end

				if age >= FRONT_MAX or (age >= FRONT_MIN and now - (item.movingAt or item.startedAt) > 0.05) then
					frontEnd(item, now, myPos)
				else
					Block.hold(item, FRONT_RENEW + item.ping, now)
				end
			end
		end

		if done then
			table.remove(FrontDash.list, index)
		end
	end

	if isrbxactive and not isrbxactive() then
		return
	end

	for _, record in pairs(Enemies.byModel) do
		if record.ready and record.alive and record.root.Parent and (not record.frontAt or now - record.frontAt >= FRONT_COOLDOWN)
			and isNear(record, myPos, Settings.frontRange) and not frontFollowed(record) then
			local speed, closing, facing, distance = frontMotion(record, myPos)
			if speed >= FRONT_SPEED and closing >= FRONT_CLOSING and facing >= FRONT_FACING and distance <= Settings.frontRange
				and answerable(record) and not swingCancelled(record) then
				frontStart(record, "motion", now, speed, distance)
			end
		end
	end
end

---An enemy played an animation. A dash animation that is named like a front dash starts the block at once.
---@param record table
---@param track AnimationTrack
---@param id string
function FrontDash.onTrack(record, track, id)
	if not Settings.frontDash or not record.ready or not record.alive or record.frontDone[track] then
		return
	end

	local name = string.lower(track.Name)
	local named = name:find("dash", 1, true) ~= nil and (name:find("front", 1, true) ~= nil or name:find("forward", 1, true) ~= nil)
	if not (named or FRONT_IDS[tonumber(id) or 0]) then
		return
	end

	forgetTrack(record.frontDone, track)

	local now = os.clock()
	local root = getRoot()
	if not root or frontFollowed(record) or (record.frontAt and now - record.frontAt < FRONT_COOLDOWN) or not answerable(record) then
		return
	end

	local distance = flatOffset(record, root.Position)
	if distance <= Settings.frontRange and not (isrbxactive and not isrbxactive()) then
		frontStart(record, "animation", now, record.root.AssemblyLinearVelocity.Magnitude, distance)
	end
end

---Let go of every dash being followed.
function FrontDash.reset()
	for _, item in ipairs(FrontDash.list) do
		Block.cut(item, os.clock())
	end

	table.clear(FrontDash.list)
end

---Hand one track to the features that are not part of the M1 block. An error in them stays in them.
---@param record table
---@param track AnimationTrack
---@param id string
local function legacyOnTrack(record, track, id)
	Shove.onTrack(record, track, id)
	SideDash.onTrack(record, track, id)
	Consec.onTrack(record, track, id)
	FrontDash.onTrack(record, track, id)
end

---Drop what Shove and Side Dash were about to do when they are switched off.
local function legacyReset()
	if not Settings.shoveM1 and (#Shove.list > 0 or #Shove.again > 0) then
		Shove.reset()
	end

	if not sideOn() and #SideDash.list > 0 then
		SideDash.reset()
	end

	if not Settings.frontDash and #FrontDash.list > 0 then
		FrontDash.reset()
	end
end

---Answer with the features that are not part of the M1 block.
---@param now number
---@param root BasePart
---@param myPos Vector3
local function legacyAnswer(now, root, myPos)
	if Settings.shoveM1 then
		Shove.answer(now, myPos)
		Shove.repeatPass(now, myPos)
	end

	if sideOn() then
		SideDash.answer(now, myPos)
	end

	Consec.judge(now, root)

	if Settings.frontDash then
		FrontDash.judge(now, myPos)
	end
end

---How far from us an enemy must be for the features that are not part of the M1 block to read it, or nothing when none
---of them is on.
---@return number?
local function legacyReach()
	local reach
	if Settings.shoveM1 then
		reach = SHOVE_RANGE
	end

	if Settings.consecBlock then
		reach = math.max(reach or 0, CONSEC_RANGE)
	end

	if Settings.frontDash then
		reach = math.max(reach or 0, Settings.frontRange)
	end

	if sideOn() then
		if Settings.sideClose then
			reach = math.max(reach or 0, Settings.sideCloseRange)
		end

		if Settings.sideFar then
			reach = math.max(reach or 0, Settings.sideFarRange)
		end
	end

	return reach and reach + SLACK
end

---Hand an animation an enemy is playing to the features that want it. An event is handed to both sides; a sweep hands
---it only to the side whose reach the enemy is inside.
---@param record table
---@param track AnimationTrack
---@param toBlock boolean? false to leave it from the M1 block
---@param toLegacy boolean? false to leave it from the other features
local function dispatchTrack(record, track, toBlock, toLegacy)
	if not track.IsPlaying then
		return
	end

	local id = getAnimationId(track)
	if not id then
		return
	end

	if toBlock ~= false then
		AutoBlock.onTrack(record, track, id)
	end

	if toLegacy ~= false and (Settings.shoveM1 or sideOn() or Settings.consecBlock or Settings.frontDash) then
		guard("legacy", legacyOnTrack, record, track, id)
	end
end

---Read every enemy near enough once, and find the swings, shoves and strings nothing announced. The M1 block reads the
---enemies inside its own reach, and the other features the ones inside theirs, so one feature's range never widens the
---other's sweep.
---@param now number
---@param myPos Vector3
local function scan(now, myPos)
	local wantBlock, wantShove = active(), Settings.shoveM1
	local wantSide = sideOn()
	local legacy = legacyReach()
	if not (wantBlock or legacy) then
		return
	end

	Enemies.sync(now)

	-- The look-ahead may count an enemy that is further out now, so the block's sweep reaches as far as it could.
	local blockReach = wantBlock and (Settings.blockRange + SLACK + Settings.blockPredict / 1000 * 60) or nil
	for _, record in pairs(Enemies.byModel) do
		if record.ready and record.alive and record.root.Parent then
			local nearBlock = blockReach ~= nil and isNear(record, myPos, blockReach)
			local nearLegacy = legacy ~= nil and isNear(record, myPos, legacy)
			if nearBlock or nearLegacy then
				Recorder.source = "sweep"
				Recorder.frames.swept += 1
				for _, track in ipairs(record.source:GetPlayingAnimationTracks()) do
					dispatchTrack(record, track, nearBlock, nearLegacy)
				end

				Recorder.source = "event"

				if nearBlock then
					local marker = record.model:FindFirstChild("M1ing")
					record.m1ing = marker
					if marker then
						AutoBlock.onMarker(record, marker)
					end
				end

				if nearLegacy and wantShove then
					local marker = record.model:FindFirstChild("Shove", true)
					if marker then
						guard("legacy", Shove.onMarker, record, marker)
					end
				end

				if nearLegacy and wantSide then
					local marker = record.model:FindFirstChild(SIDE_MARKER)
					if marker then
						guard("legacy", SideDash.onMarker, record, marker)
					end
				end
			end
		end
	end
end

---One pass of every feature: find, judge, answer, and keep block in step with the holds. The M1 block and the legacy
---features run in their own guards, so a failure in one never stops the other or leaves block stuck down.
---@param now number
local function combatStep(now)
	guard("legacy", faceApply)

	if not active() and #AutoBlock.list > 0 then
		AutoBlock.reset()
	end

	guard("legacy", legacyReset)

	local root = getRoot()
	if not root then
		return
	end

	local myPos = root.Position
	guard("scan", scan, now, myPos)
	guard("judge", AutoBlock.judge, now, root)
	guard("legacy", legacyAnswer, now, root, myPos)
	guard("hold", Block.update, now)
end

---Listen to one fighter.
---@param model Instance
function Enemies.add(model)
	if Crust.dead or Enemies.byModel[model] or not model:IsA("Model") or model == localPlayer.Character then
		return
	end

	if playersService:GetPlayerFromCharacter(model) == localPlayer then
		return
	end

	local record = { model = model, alive = true, ready = false, connections = {}, listened = {}, blockDone = setmetatable({}, { __mode = "k" }), blockStart = setmetatable({}, { __mode = "k" }), shoveDone = setmetatable({}, { __mode = "k" }), sideDone = setmetatable({}, { __mode = "k" }), consecDone = setmetatable({}, { __mode = "k" }), frontDone = setmetatable({}, { __mode = "k" }) }
	Enemies.byModel[model] = record

	task.spawn(function()
		local humanoid = model:WaitForChild("Humanoid", 5)
		local root = model:WaitForChild("HumanoidRootPart", 5)

		-- The wait can end after the fighter is gone, or after it was removed by hand: then there is nothing to keep.
		if Crust.dead or Enemies.byModel[model] ~= record or not humanoid or not root then
			if Enemies.byModel[model] == record then
				Enemies.remove(model)
			end

			return
		end

		record.humanoid = humanoid
		record.root = root
		record.source = humanoid:FindFirstChildOfClass("Animator") or humanoid

		local function listen(source)
			if record.listened[source] then
				return
			end

			record.listened[source] = true
			table.insert(record.connections, source.AnimationPlayed:Connect(function(track)
				guard("animation", dispatchTrack, record, track)
			end))
		end

		listen(record.source)
		table.insert(record.connections, humanoid.ChildAdded:Connect(function(child)
			if child:IsA("Animator") then
				record.source = child
				listen(child)
			end
		end))
		table.insert(record.connections, model.DescendantAdded:Connect(function(instance)
			if instance.Name == "M1ing" and instance.Parent == model then
				guard("marker", AutoBlock.onMarker, record, instance)
			elseif instance.Name == "Shove" then
				guard("marker", Shove.onMarker, record, instance)
			elseif instance.Name == SIDE_MARKER and instance.Parent == model then
				guard("marker", SideDash.onMarker, record, instance)
			end
		end))
		table.insert(record.connections, humanoid.Died:Connect(function()
			record.alive = false
		end))

		record.ready = true
	end)
end

---Let go of one fighter and everything that was following it.
---@param model Instance
function Enemies.remove(model)
	local record = Enemies.byModel[model]
	if not record then
		return
	end

	record.alive = false
	for _, connection in ipairs(record.connections) do
		connection:Disconnect()
	end

	for index = #Shove.list, 1, -1 do
		if Shove.list[index].record == record then
			table.remove(Shove.list, index)
		end
	end

	for index = #SideDash.list, 1, -1 do
		if SideDash.list[index].record == record then
			table.remove(SideDash.list, index)
		end
	end

	Enemies.byModel[model] = nil
end

---Match the folder against the records: add what is missing, drop what has left the game.
---@param now number
function Enemies.sync(now)
	local live = Enemies.live
	if not live or now - Enemies.syncAt < SYNC then
		return
	end

	Enemies.syncAt = now
	for _, model in ipairs(live:GetChildren()) do
		Enemies.add(model)
	end

	for model in pairs(Enemies.byModel) do
		if not model.Parent then
			Enemies.remove(model)
		end
	end
end

---Start following the folder the fighters stand in.
function Enemies.start()
	task.spawn(function()
		local live = workspace:WaitForChild("Live", 15)
		if Crust.dead or not live then
			return
		end

		Enemies.live = live
		for _, model in ipairs(live:GetChildren()) do
			Enemies.add(model)
		end

		connect(live.ChildAdded, Enemies.add)
		connect(live.ChildRemoved, Enemies.remove)
	end)
end

---Run the auto block once per frame.
local function onStep()
	local began = os.clock()
	guard("combat", combatStep, began)
	Recorder.frame(os.clock() - began)
end

---Start the combat code: the fighters, the two passes of every frame, and a clean slate for every new character.
local function startCombat()
	Enemies.start()

	-- Every health drop of ours is recorded with the swings that were in progress.
	if localPlayer.Character then
		task.spawn(Recorder.watch, localPlayer.Character)
	end

	connect(localPlayer.CharacterAdded, function(character)
		task.spawn(Recorder.watch, character)
	end)

	-- A new character starts with nothing held.
	connect(localPlayer.CharacterRemoving, function()
		AutoBlock.reset()
		Shove.reset()
		SideDash.reset()
		Consec.reset()
		FrontDash.reset()
		Block.reset(false)
	end)

	connect(runService.PreSimulation, onStep)
	connect(runService.Heartbeat, onStep)
end

---Let go of every swing and of block, and stop following the fighters.
local function stopCombat()
	Crust.held = false
	AutoBlock.reset()
	Shove.reset()
	SideDash.reset()
	Consec.reset()
	FrontDash.reset()
	Block.reset(true)

	for model in pairs(Enemies.byModel) do
		Enemies.remove(model)
	end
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
	elseif Settings.shoveKey ~= "None" and input.KeyCode.Name == Settings.shoveKey then
		Gui.set("shoveM1", not Settings.shoveM1)
		Gui.toast("Shove M1 " .. (Settings.shoveM1 and "on" or "off"))
	elseif Settings.frontKey ~= "None" and input.KeyCode.Name == Settings.frontKey then
		Gui.set("frontDash", not Settings.frontDash)
		Gui.toast("Front Dash Block " .. (Settings.frontDash and "on" or "off"))
	elseif Settings.consecKey ~= "None" and input.KeyCode.Name == Settings.consecKey then
		Gui.set("consecBlock", not Settings.consecBlock)
		Gui.toast("Consecutive Block " .. (Settings.consecBlock and "on" or "off"))
	elseif Settings.sideKey ~= "None" and input.KeyCode.Name == Settings.sideKey then
		Crust.sideEnabled = not Crust.sideEnabled
		Gui.toast("Side Dash M1 " .. (Crust.sideEnabled and "on" or "off"))
	elseif Settings.blockKey ~= "None" and input.KeyCode.Name == Settings.blockKey then
		if Settings.blockMode == "Hold" then
			Crust.held = true
		else
			Gui.set("autoBlock", not Settings.autoBlock)
			Gui.toast("Auto Block " .. (Settings.autoBlock and "on" or "off"))
		end
	end
end

-- Main.

---Stop everything and clean up.
function Crust.detach()
	Crust.dead = true
	stopCombat()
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
	startCombat()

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

		if input.UserInputType == Enum.UserInputType.Keyboard and input.KeyCode.Name == Settings.blockKey then
			Crust.held = false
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
