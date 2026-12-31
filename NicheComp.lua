-- Check for table that is shared between executions.
if not shared then
	return warn("No shared, no script.")
end

-- Detach the previous run before this one starts.
if shared.Boomy then
	shared.Boomy.detach()
end

-- Services.
local playersService = game:GetService("Players")
local userInputService = game:GetService("UserInputService")
local tweenService = game:GetService("TweenService")
local httpService = game:GetService("HttpService")
local runService = game:GetService("RunService")
local statsService = game:GetService("Stats")
local coreGui = game:GetService("CoreGui")
local textChatService = game:GetService("TextChatService")
local replicatedStorage = game:GetService("ReplicatedStorage")

-- Constants.
local VERSION = "1.0"
local PANIC_KEY = Enum.KeyCode.End
local ASSET_FOLDER = "Boomy"
local CONFIG_PATH = "Boomy/config.json"
local BACKGROUND_PATH = "Boomy/background_v1.jpg"
local MACRO_PATH = "Boomy/macros.json"
local STEP_TYPES = { "Key", "Hold", "Wait", "M1", "M2", "Chat" }
local MACRO_MODES = { "Once", "Loop", "Hold" }
local MACRO_HINTS = {
	Once = "Runs the steps once per press.",
	Loop = "Press to start, press again to stop.",
	Hold = "Repeats while the key is held down.",
}
local WINDOW_SIZE = Vector2.new(800, 470)
local SIDEBAR_WIDTH = 176
local FAST = TweenInfo.new(0.14, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)

-- Module tables.
local Boomy = { dead = false, held = false }
local Maid = {}
Maid.__index = Maid
local Config = {}
local Gui = { refreshers = {}, tabs = {}, themed = {}, dragging = nil, capture = nil }
local Macros = { list = {}, selected = 1, counter = 0 }
local Notify = { lastText = nil, lastAt = 0, order = 0 }
local AutoBlock = { list = {}, count = 0 }

-- State.
local localPlayer = playersService.LocalPlayer
local boomyMaid
local backgroundData

-- A short line under each page name.
local PAGE_NOTES = {
	Combat = "Lock on to an opponent and track them",
	Auto = "Hands-off M1 chains and defense",
	Macros = "Build your own key and chat sequences",
	Movement = "Positioning tricks",
	Settings = "Interface and saved config",
}

-- Colors.
local COLORS = {
	bg = Color3.fromRGB(10, 7, 18),
	panel = Color3.fromRGB(18, 13, 30),
	field = Color3.fromRGB(32, 24, 52),
	line = Color3.fromRGB(70, 54, 112),
	text = Color3.fromRGB(238, 233, 250),
	dim = Color3.fromRGB(156, 146, 184),
	accent = Color3.fromRGB(150, 90, 255),
	accentSoft = Color3.fromRGB(104, 62, 190),
	off = Color3.fromRGB(64, 56, 90),
}

-- Accent colors the menu can wear: the main color and a softer one for buttons.
local THEMES = {
	Purple = { Color3.fromRGB(150, 90, 255), Color3.fromRGB(104, 62, 190) },
	Blue = { Color3.fromRGB(72, 142, 255), Color3.fromRGB(46, 92, 190) },
	Cyan = { Color3.fromRGB(48, 200, 230), Color3.fromRGB(30, 130, 160) },
	Pink = { Color3.fromRGB(255, 94, 172), Color3.fromRGB(190, 60, 126) },
	Red = { Color3.fromRGB(255, 86, 98), Color3.fromRGB(190, 54, 66) },
	Green = { Color3.fromRGB(64, 212, 134), Color3.fromRGB(40, 152, 94) },
	Orange = { Color3.fromRGB(255, 152, 62), Color3.fromRGB(190, 106, 36) },
}

-- Settings: the defaults, the range of each slider and the options of each dropdown.
local DEFAULTS = {
	lockOn = true,
	lockKey = "T",
	lockMode = "Hold",
	lockSmooth = 35,
	lockPredict = 60,
	lockRange = 120,
	faceTarget = true,
	autoM1 = false,
	m1Key = "G",
	m1Delay = 90,
	m1Range = 12,
	autoBlock = false,
	blockKey = "None",
	blockMode = "Toggle",
	blockRange = 12,
	blockHold = 40,
	dashPredict = true,
	shoveM1 = false,
	shoveDelay = 0,
	shoveFace = true,
	consecBlock = false,
	consecLead = 50,
	predictRange = 28,
	antiRagdoll = false,
	teleportBehind = false,
	teleportKey = "V",
	teleportDistance = 4,
	menuKey = "RightShift",
	notifications = true,
	animLogger = false,
	dim = 15,
	hubName = "BOOMY",
	tagline = "TSB  ·  Competitive",
	accent = "Purple",
	uiScale = 100,
}

local RANGES = {
	lockSmooth = { 0, 95 },
	lockPredict = { 0, 300 },
	lockRange = { 20, 300 },
	m1Delay = { 30, 300 },
	m1Range = { 4, 30 },
	blockRange = { 5, 30 },
	blockHold = { 0, 150 },
	predictRange = { 8, 40 },
	shoveDelay = { 0, 150 },
	consecLead = { 0, 200 },
	teleportDistance = { 2, 12 },
	dim = { 0, 80 },
	uiScale = { 70, 130 },
}

local OPTIONS = {
	lockMode = { "Hold", "Toggle" },
	blockMode = { "Toggle", "Hold" },
	accent = { "Purple", "Blue", "Cyan", "Pink", "Red", "Green", "Orange" },
}

local Settings = {}
for name, value in pairs(DEFAULTS) do
	Settings[name] = value
end

-- Maid.

---Create a maid that cleans connections, instances, drawings and functions together.
---@return table
function Maid.new()
	return setmetatable({ tasks = {} }, Maid)
end

---Hold on to a task until the maid is cleaned.
---@param task any
---@return any
function Maid:add(task)
	table.insert(self.tasks, task)
	return task
end

---Clean every task, newest first.
function Maid:clean()
	for index = #self.tasks, 1, -1 do
		local task = table.remove(self.tasks, index)
		local kind = typeof(task)
		if kind == "RBXScriptConnection" then
			task:Disconnect()
		elseif kind == "function" then
			pcall(task)
		elseif kind == "Instance" then
			pcall(task.Destroy, task)
		else
			pcall(function()
				task:Remove()
			end)
		end
	end
end

-- Config.

local keyCodes = nil

---The key a name stands for, or nil. Only names the game's own key list holds are real; Unknown is not a key.
---@param name any
---@return Enum.KeyCode?
local function keyCodeOf(name)
	if type(name) ~= "string" then
		return nil
	end

	if not keyCodes then
		keyCodes = {}
		for _, item in ipairs(Enum.KeyCode:GetEnumItems()) do
			if item ~= Enum.KeyCode.Unknown then
				keyCodes[item.Name] = item
			end
		end
	end

	return keyCodes[name]
end

---Read a settings file and keep only the valid values, clamped into their ranges.
---@param path string
---@return table?
function Config.read(path)
	if not (isfile and readfile and isfile(path)) then
		return nil
	end

	local ok, decoded = pcall(function()
		return httpService:JSONDecode(readfile(path))
	end)

	if not ok or type(decoded) ~= "table" then
		return nil
	end

	local clean = {}
	for name, default in pairs(DEFAULTS) do
		local value = decoded[name]
		if type(value) == type(default) then
			-- A saved key has to be a real key (or None), otherwise the default stays.
			if string.sub(name, -3) == "Key" and value ~= "None" and not keyCodeOf(value) then
				value = default
			end

			if RANGES[name] then
				value = math.clamp(value, RANGES[name][1], RANGES[name][2])
			elseif OPTIONS[name] and not table.find(OPTIONS[name], value) then
				value = default
			end

			clean[name] = value
		end
	end

	return clean
end

---Load saved settings over the defaults.
function Config.load()
	local saved = Config.read(CONFIG_PATH)
	if not saved then
		return
	end

	for name, value in pairs(saved) do
		Settings[name] = value
	end
end

---Save the settings a moment after the last change.
function Config.queueSave()
	if not writefile then
		return
	end

	Config.saveId = (Config.saveId or 0) + 1
	local id = Config.saveId
	task.delay(0.5, function()
		if Config.saveId ~= id then
			return
		end

		pcall(function()
			if makefolder and isfolder and not isfolder(ASSET_FOLDER) then
				makefolder(ASSET_FOLDER)
			end

			writefile(CONFIG_PATH, httpService:JSONEncode(Settings))
		end)
	end)
end

-- Assets.

---Write the background image next to the config on first run and return an asset the GUI can show.
---@return string?
local function loadBackground()
	if not (backgroundData and writefile and getcustomasset and isfile) then
		return nil
	end

	local ok, asset = pcall(function()
		if makefolder and isfolder and not isfolder(ASSET_FOLDER) then
			makefolder(ASSET_FOLDER)
		end

		if not isfile(BACKGROUND_PATH) then
			local decode = (crypt and crypt.base64decode) or base64decode
			writefile(BACKGROUND_PATH, decode(backgroundData))
		end

		return getcustomasset(BACKGROUND_PATH)
	end)

	return ok and asset or nil
end

-- Gui helpers.

---Make an instance with properties and a parent.
---@param class string
---@param props table
---@param parent Instance?
---@return Instance
local function create(class, props, parent)
	local instance = Instance.new(class)
	for name, value in pairs(props) do
		instance[name] = value
	end

	instance.Parent = parent
	return instance
end

---Round the corners of an instance.
---@param instance Instance
---@param radius number
local function corner(instance, radius)
	create("UICorner", { CornerRadius = UDim.new(0, radius) }, instance)
end

---Outline an instance.
---@param instance Instance
---@param color Color3
---@param transparency number
---@return UIStroke
local function outline(instance, color, transparency)
	return create("UIStroke", { Color = color, Transparency = transparency, Thickness = 1, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, instance)
end

---Play a short tween.
---@param instance Instance
---@param props table
local function animate(instance, props)
	tweenService:Create(instance, FAST, props):Play()
end

---Remember an instance property that follows the accent color, and return the instance.
---@param instance Instance
---@param property string
---@param colorName string
---@return Instance
local function themed(instance, property, colorName)
	table.insert(Gui.themed, { instance, property, colorName })
	return instance
end

---A text label with the look every label here shares.
---@param parent Instance
---@param props table
---@return TextLabel
local function label(parent, props)
	local base = {
		BackgroundTransparency = 1,
		Font = Enum.Font.BuilderSansMedium,
		TextSize = 14,
		TextColor3 = COLORS.text,
		TextXAlignment = Enum.TextXAlignment.Left,
		Text = "",
	}

	for name, value in pairs(props) do
		base[name] = value
	end

	return create("TextLabel", base, parent)
end

---A row inside a card.
---@param body Frame
---@param height number
---@return Frame
local function row(body, height)
	return create("Frame", { Size = UDim2.new(1, 0, 0, height), BackgroundTransparency = 1, LayoutOrder = #body:GetChildren() }, body)
end

---Whether an input is a mouse press or a touch.
---@param input InputObject
---@return boolean
local function isPointer(input)
	return input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch
end

-- Gui state.

---Change a setting, redraw what shows it and save.
---@param key string
---@param value any
function Gui.set(key, value)
	if Settings[key] == value then
		return
	end

	Settings[key] = value
	for _, refresh in ipairs(Gui.refreshers[key] or {}) do
		refresh()
	end

	Config.queueSave()
end

---Redraw a control whenever its setting changes.
---@param key string
---@param refresh function
function Gui.bindRefresh(key, refresh)
	Gui.refreshers[key] = Gui.refreshers[key] or {}
	table.insert(Gui.refreshers[key], refresh)
end

-- Gui controls.

---A group of rows under a heading.
---@param column Frame
---@param title string
---@return Frame
function Gui.card(column, title)
	local body = create("Frame", {
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundColor3 = COLORS.panel,
		BackgroundTransparency = 0.24,
		BorderSizePixel = 0,
		LayoutOrder = #column:GetChildren(),
	}, column)
	corner(body, 10)
	outline(body, COLORS.line, 0.62)
	create("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder }, body)
	create("UIPadding", { PaddingBottom = UDim.new(0, 12) }, body)

	local header = create("Frame", { Size = UDim2.new(1, 0, 0, 42), BackgroundTransparency = 1, LayoutOrder = 0 }, body)
	local tick = create("Frame", { Position = UDim2.fromOffset(16, 16), Size = UDim2.fromOffset(3, 12), BackgroundColor3 = COLORS.accent, BorderSizePixel = 0 }, header)
	corner(tick, 2)
	themed(tick, "BackgroundColor3", "accent")
	label(header, {
		Position = UDim2.fromOffset(27, 0),
		Size = UDim2.new(1, -43, 1, 0),
		Text = string.upper(title),
		Font = Enum.Font.BuilderSansBold,
		TextSize = 12,
		TextColor3 = COLORS.dim,
	})

	return body
end

---A switch bound to a setting.
---@param body Frame
---@param title string
---@param key string
function Gui.toggle(body, title, key)
	local line = row(body, 38)
	label(line, { Position = UDim2.fromOffset(16, 0), Size = UDim2.new(1, -80, 1, 0), Text = title })

	local pill = create("Frame", {
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -16, 0.5, 0),
		Size = UDim2.fromOffset(40, 22),
		BackgroundColor3 = COLORS.off,
		BorderSizePixel = 0,
	}, line)
	corner(pill, 11)
	local knob = create("Frame", {
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, 3, 0.5, 0),
		Size = UDim2.fromOffset(16, 16),
		BackgroundColor3 = COLORS.text,
		BorderSizePixel = 0,
	}, pill)
	corner(knob, 8)

	local function refresh(instant)
		local on = Settings[key] == true
		local color = on and COLORS.accent or COLORS.off
		local position = on and UDim2.new(1, -19, 0.5, 0) or UDim2.new(0, 3, 0.5, 0)
		if instant == true then
			pill.BackgroundColor3 = color
			knob.Position = position
			return
		end

		animate(pill, { BackgroundColor3 = color })
		animate(knob, { Position = position })
	end

	Gui.bindRefresh(key, refresh)
	refresh(true)

	local hit = create("TextButton", { Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Text = "", AutoButtonColor = false }, line)
	boomyMaid:add(hit.MouseButton1Click:Connect(function()
		Gui.set(key, not Settings[key])
	end))
end

---A slider bound to a setting.
---@param body Frame
---@param title string
---@param key string
---@param suffix string
function Gui.slider(body, title, key, suffix)
	local minimum, maximum = RANGES[key][1], RANGES[key][2]
	local line = row(body, 54)
	label(line, { Position = UDim2.fromOffset(16, 6), Size = UDim2.new(1, -100, 0, 18), Text = title })
	local value = label(line, {
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -16, 0, 6),
		Size = UDim2.fromOffset(80, 18),
		TextXAlignment = Enum.TextXAlignment.Right,
		TextColor3 = COLORS.dim,
		TextSize = 13,
	})

	local hit = create("TextButton", { Position = UDim2.fromOffset(16, 31), Size = UDim2.new(1, -32, 0, 16), BackgroundTransparency = 1, Text = "", AutoButtonColor = false }, line)
	local track = create("Frame", {
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.fromScale(0, 0.5),
		Size = UDim2.new(1, 0, 0, 4),
		BackgroundColor3 = COLORS.field,
		BorderSizePixel = 0,
	}, hit)
	corner(track, 2)
	local fill = create("Frame", { Size = UDim2.fromScale(0, 1), BackgroundColor3 = COLORS.accent, BorderSizePixel = 0 }, track)
	corner(fill, 2)
	themed(fill, "BackgroundColor3", "accent")
	local knob = create("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0, 0.5),
		Size = UDim2.fromOffset(14, 14),
		BackgroundColor3 = COLORS.text,
		BorderSizePixel = 0,
		ZIndex = 2,
	}, track)
	corner(knob, 7)

	local function refresh()
		local alpha = math.clamp((Settings[key] - minimum) / (maximum - minimum), 0, 1)
		fill.Size = UDim2.fromScale(alpha, 1)
		knob.Position = UDim2.fromScale(alpha, 0.5)
		value.Text = Settings[key] .. suffix
	end

	Gui.bindRefresh(key, refresh)
	refresh()

	boomyMaid:add(hit.InputBegan:Connect(function(input)
		if input.UserInputType ~= Enum.UserInputType.MouseButton1 and input.UserInputType ~= Enum.UserInputType.Touch then
			return
		end

		local function drag(position)
			local alpha = math.clamp((position.X - track.AbsolutePosition.X) / math.max(track.AbsoluteSize.X, 1), 0, 1)
			Gui.set(key, math.floor(minimum + (maximum - minimum) * alpha + 0.5))
		end

		Gui.dragging = drag
		drag(input.Position)
	end))
end

---A dropdown bound to a setting that takes one of a list of options.
---@param body Frame
---@param title string
---@param key string
function Gui.dropdown(body, title, key)
	local holder = create("Frame", {
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = 1,
		LayoutOrder = #body:GetChildren(),
	}, body)
	create("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder }, holder)

	local line = row(holder, 38)
	line.LayoutOrder = 0
	label(line, { Position = UDim2.fromOffset(16, 0), Size = UDim2.new(1, -140, 1, 0), Text = title })
	local button = create("TextButton", {
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -16, 0.5, 0),
		Size = UDim2.fromOffset(116, 26),
		BackgroundColor3 = COLORS.field,
		BorderSizePixel = 0,
		TextColor3 = COLORS.text,
		Font = Enum.Font.BuilderSansMedium,
		TextSize = 12,
		AutoButtonColor = false,
		Text = "",
	}, line)
	corner(button, 6)
	outline(button, COLORS.line, 0.5)

	local list = create("Frame", {
		Size = UDim2.new(1, -32, 0, 0),
		Position = UDim2.fromOffset(16, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundColor3 = COLORS.field,
		BorderSizePixel = 0,
		Visible = false,
		LayoutOrder = 1,
	}, holder)
	corner(list, 6)
	create("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder }, list)

	local function refresh()
		button.Text = Settings[key] .. "  v"
	end

	Gui.bindRefresh(key, refresh)
	refresh()

	for index, option in ipairs(OPTIONS[key]) do
		local choice = create("TextButton", {
			Size = UDim2.new(1, 0, 0, 28),
			BackgroundTransparency = 1,
			Text = option,
			TextColor3 = COLORS.text,
			Font = Enum.Font.BuilderSansMedium,
			TextSize = 12,
			AutoButtonColor = false,
			LayoutOrder = index,
		}, list)
		boomyMaid:add(choice.MouseButton1Click:Connect(function()
			list.Visible = false
			Gui.set(key, option)
		end))
	end

	boomyMaid:add(button.MouseButton1Click:Connect(function()
		list.Visible = not list.Visible
	end))
end

---A key box that picks a new key when pressed.
---@param body Frame
---@param title string
---@param key string
function Gui.keybind(body, title, key)
	local line = row(body, 38)
	label(line, { Position = UDim2.fromOffset(16, 0), Size = UDim2.new(1, -110, 1, 0), Text = title })
	local button = create("TextButton", {
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -16, 0.5, 0),
		Size = UDim2.fromOffset(84, 26),
		BackgroundColor3 = COLORS.field,
		BorderSizePixel = 0,
		TextColor3 = COLORS.accent,
		Font = Enum.Font.BuilderSansBold,
		TextSize = 12,
		AutoButtonColor = false,
		Text = "",
	}, line)
	corner(button, 6)
	outline(button, COLORS.line, 0.5)

	local function refresh()
		button.Text = Settings[key]
	end

	Gui.bindRefresh(key, refresh)
	refresh()
	themed(button, "TextColor3", "accent")

	boomyMaid:add(button.MouseButton1Click:Connect(function()
		button.Text = "..."
		Gui.capture = function(code)
			Gui.capture = nil
			if code ~= Enum.KeyCode.Escape and code ~= Enum.KeyCode.Unknown then
				Gui.set(key, code.Name)
			end

			refresh()
		end
	end))
end

---A full width button.
---@param body Frame
---@param text string
---@param callback function
function Gui.button(body, text, callback)
	local line = row(body, 42)
	local button = create("TextButton", {
		Position = UDim2.fromOffset(16, 6),
		Size = UDim2.new(1, -32, 0, 30),
		BackgroundColor3 = COLORS.accentSoft,
		BorderSizePixel = 0,
		Text = text,
		TextColor3 = COLORS.text,
		Font = Enum.Font.BuilderSansBold,
		TextSize = 12,
		AutoButtonColor = false,
	}, line)
	corner(button, 7)
	themed(button, "BackgroundColor3", "accentSoft")

	boomyMaid:add(button.MouseEnter:Connect(function()
		animate(button, { BackgroundColor3 = COLORS.accent })
	end))
	boomyMaid:add(button.MouseLeave:Connect(function()
		animate(button, { BackgroundColor3 = COLORS.accentSoft })
	end))
	boomyMaid:add(button.MouseButton1Click:Connect(callback))
end

---A line of small dim text.
---@param body Frame
---@param text string
function Gui.note(body, text)
	local line = row(body, 26)
	return label(line, { Position = UDim2.fromOffset(16, 0), Size = UDim2.new(1, -32, 1, 0), Text = text, TextColor3 = COLORS.dim, TextSize = 12 })
end

---A text box bound to a text setting.
---@param body Frame
---@param title string
---@param key string
---@param maxLength number
function Gui.input(body, title, key, maxLength)
	local line = row(body, 38)
	label(line, { Position = UDim2.fromOffset(16, 0), Size = UDim2.fromOffset(90, 38), Text = title })
	local box = create("TextBox", {
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -16, 0.5, 0),
		Size = UDim2.new(1, -128, 0, 26),
		BackgroundColor3 = COLORS.field,
		BorderSizePixel = 0,
		Text = Settings[key],
		TextColor3 = COLORS.text,
		Font = Enum.Font.BuilderSansMedium,
		TextSize = 13,
		ClearTextOnFocus = false,
		TextXAlignment = Enum.TextXAlignment.Left,
	}, line)
	corner(box, 6)
	outline(box, COLORS.line, 0.5)
	create("UIPadding", { PaddingLeft = UDim.new(0, 8), PaddingRight = UDim.new(0, 8) }, box)

	Gui.bindRefresh(key, function()
		box.Text = Settings[key]
	end)

	boomyMaid:add(box.FocusLost:Connect(function()
		local text = box.Text:sub(1, maxLength)
		box.Text = text
		Gui.set(key, text)
	end))
end

-- Gui window.

---Show one tab's page and light up its button.
---@param name string
function Gui.setTab(name)
	for tabName, entry in pairs(Gui.tabs) do
		local active = tabName == name
		entry.page.Visible = active
		animate(entry.button, { BackgroundTransparency = active and 0.78 or 1 })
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
		Size = UDim2.new(1, 0, 0, 40),
		BackgroundColor3 = COLORS.accent,
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Text = "",
		AutoButtonColor = false,
		LayoutOrder = order,
	}, Gui.tabList)
	corner(button, 8)
	local bar = create("Frame", {
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, 0, 0.5, 0),
		Size = UDim2.fromOffset(3, 18),
		BackgroundColor3 = COLORS.accent,
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
	}, button)
	corner(bar, 2)
	themed(bar, "BackgroundColor3", "accent")
	themed(button, "BackgroundColor3", "accent")
	local text = label(button, {
		Position = UDim2.fromOffset(16, 0),
		Size = UDim2.new(1, -20, 1, 0),
		Text = name,
		TextColor3 = COLORS.dim,
		Font = Enum.Font.BuilderSansBold,
		TextSize = 14,
	})

	local page = create("ScrollingFrame", {
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ScrollBarThickness = 2,
		ScrollBarImageColor3 = COLORS.accent,
		CanvasSize = UDim2.new(),
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		ScrollingDirection = Enum.ScrollingDirection.Y,
		Visible = false,
	}, Gui.content)
	create("UIPadding", { PaddingRight = UDim.new(0, 8), PaddingBottom = UDim.new(0, 4) }, page)
	create("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 16) }, page)

	local columns = {}
	for index = 1, 2 do
		local column = create("Frame", {
			Size = UDim2.new(0.5, -8, 0, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			BackgroundTransparency = 1,
			LayoutOrder = index,
		}, page)
		create("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 12) }, column)
		columns[index] = column
	end

	Gui.tabs[name] = { page = page, button = button, bar = bar, text = text }
	boomyMaid:add(button.MouseButton1Click:Connect(function()
		Gui.setTab(name)
	end))

	return columns[1], columns[2]
end

---Show or hide the window.
---@param open boolean
function Gui.setOpen(open)
	Gui.window.Visible = open
end

---Build the window: the picture, the sidebar, the title strip and every page.
function Gui.build()
	local screen = create("ScreenGui", { Name = "Boomy", ResetOnSpawn = false, IgnoreGuiInset = true, DisplayOrder = 100 })
	screen.Parent = (gethui and gethui()) or coreGui
	Gui.gui = boomyMaid:add(screen)

	Gui.window = create("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(WINDOW_SIZE.X, WINDOW_SIZE.Y),
		BackgroundColor3 = COLORS.bg,
		BorderSizePixel = 0,
		Active = true,
	}, screen)
	corner(Gui.window, 14)
	local scale = create("UIScale", {}, Gui.window)
	Gui.bindRefresh("uiScale", function()
		scale.Scale = Settings.uiScale / 100
	end)
	scale.Scale = Settings.uiScale / 100
	themed(outline(Gui.window, COLORS.accent, 0.55), "Color", "accent")

	-- The picture fills the window, then a dark purple wash keeps the text readable.
	local asset = loadBackground()
	if asset then
		local picture = create("ImageLabel", {
			Size = UDim2.fromScale(1, 1),
			BackgroundTransparency = 1,
			Image = asset,
			ScaleType = Enum.ScaleType.Crop,
		}, Gui.window)
		corner(picture, 14)
	end

	local wash = create("Frame", { Size = UDim2.fromScale(1, 1), BackgroundColor3 = COLORS.bg, BorderSizePixel = 0 }, Gui.window)
	corner(wash, 14)
	create("UIGradient", {
		Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.1),
			NumberSequenceKeypoint.new(0.25, 0.4),
			NumberSequenceKeypoint.new(1, 0.62),
		}),
	}, wash)

	local dim = create("Frame", { Size = UDim2.fromScale(1, 1), BackgroundColor3 = COLORS.bg, BorderSizePixel = 0 }, Gui.window)
	corner(dim, 14)
	local function refreshDim()
		dim.BackgroundTransparency = 1 - Settings.dim / 100
	end

	Gui.bindRefresh("dim", refreshDim)
	refreshDim()

	-- Sidebar.
	local sidebar = create("Frame", { Size = UDim2.new(0, SIDEBAR_WIDTH, 1, 0), BackgroundColor3 = COLORS.bg, BackgroundTransparency = 0.35, BorderSizePixel = 0 }, Gui.window)
	corner(sidebar, 14)
	create("Frame", { AnchorPoint = Vector2.new(1, 0), Position = UDim2.fromScale(1, 0), Size = UDim2.new(0, 14, 1, 0), BackgroundColor3 = COLORS.bg, BackgroundTransparency = 0.35, BorderSizePixel = 0 }, sidebar)
	create("Frame", { AnchorPoint = Vector2.new(1, 0), Position = UDim2.fromScale(1, 0), Size = UDim2.new(0, 1, 1, 0), BackgroundColor3 = COLORS.line, BackgroundTransparency = 0.5, BorderSizePixel = 0 }, sidebar)

	Gui.logo = label(sidebar, { Position = UDim2.fromOffset(22, 20), Size = UDim2.new(1, -30, 0, 30), Text = Settings.hubName, Font = Enum.Font.BuilderSansExtraBold, TextSize = 26, TextColor3 = COLORS.text })
	Gui.tagline = label(sidebar, { Position = UDim2.fromOffset(22, 52), Size = UDim2.new(1, -30, 0, 14), Text = Settings.tagline, TextSize = 12, TextColor3 = COLORS.accent })
	themed(Gui.tagline, "TextColor3", "accent")
	Gui.bindRefresh("hubName", function()
		Gui.logo.Text = Settings.hubName
	end)
	Gui.bindRefresh("tagline", function()
		Gui.tagline.Text = Settings.tagline
	end)

	Gui.tabList = create("Frame", { Position = UDim2.fromOffset(12, 92), Size = UDim2.new(1, -24, 1, -150), BackgroundTransparency = 1 }, sidebar)
	create("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 4) }, Gui.tabList)

	label(sidebar, { AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 22, 1, -16), Size = UDim2.new(1, -30, 0, 14), Text = "v" .. VERSION .. "  ·  " .. Settings.menuKey .. " to hide", TextSize = 11, TextColor3 = COLORS.dim })

	-- Title strip: drags the window and holds the page name and the close button.
	local strip = create("Frame", { Position = UDim2.fromOffset(SIDEBAR_WIDTH, 0), Size = UDim2.new(1, -SIDEBAR_WIDTH, 0, 62), BackgroundTransparency = 1, Active = true }, Gui.window)
	Gui.title = label(strip, { Position = UDim2.fromOffset(22, 12), Size = UDim2.new(1, -90, 0, 24), Text = "", Font = Enum.Font.BuilderSansBold, TextSize = 21 })
	Gui.subtitle = label(strip, { Position = UDim2.fromOffset(22, 36), Size = UDim2.new(1, -90, 0, 16), Text = "", TextSize = 12, TextColor3 = COLORS.dim })

	local close = create("TextButton", {
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -18, 0.5, 0),
		Size = UDim2.fromOffset(30, 30),
		BackgroundColor3 = COLORS.field,
		BackgroundTransparency = 0.3,
		BorderSizePixel = 0,
		Text = "x",
		TextColor3 = COLORS.dim,
		Font = Enum.Font.BuilderSansBold,
		TextSize = 13,
		AutoButtonColor = false,
	}, strip)
	corner(close, 8)
	boomyMaid:add(close.MouseEnter:Connect(function()
		animate(close, { BackgroundColor3 = COLORS.accentSoft, TextColor3 = COLORS.text })
	end))
	boomyMaid:add(close.MouseLeave:Connect(function()
		animate(close, { BackgroundColor3 = COLORS.field, TextColor3 = COLORS.dim })
	end))
	boomyMaid:add(close.MouseButton1Click:Connect(function()
		Boomy.detach()
	end))

	boomyMaid:add(strip.InputBegan:Connect(function(input)
		if input.UserInputType ~= Enum.UserInputType.MouseButton1 then
			return
		end

		local startInput, startPosition = input.Position, Gui.window.Position
		Gui.dragging = function(position)
			local delta = position - startInput
			Gui.window.Position = UDim2.new(startPosition.X.Scale, startPosition.X.Offset + delta.X, startPosition.Y.Scale, startPosition.Y.Offset + delta.Y)
		end
	end))

	-- Content area.
	Gui.content = create("Frame", { Position = UDim2.fromOffset(SIDEBAR_WIDTH + 20, 66), Size = UDim2.new(1, -SIDEBAR_WIDTH - 32, 1, -80), BackgroundTransparency = 1, ClipsDescendants = true }, Gui.window)

	-- Combat.
	local left, right = Gui.addPage("Combat", 1)
	local lockOn = Gui.card(left, "Lock-on")
	Gui.toggle(lockOn, "Enabled", "lockOn")
	Gui.keybind(lockOn, "Lock key", "lockKey")
	Gui.dropdown(lockOn, "Mode", "lockMode")
	Gui.toggle(lockOn, "Face target", "faceTarget")
	local tracking = Gui.card(right, "Tracking")
	Gui.slider(tracking, "Smoothness", "lockSmooth", "%")
	Gui.slider(tracking, "Prediction", "lockPredict", " ms")
	Gui.slider(tracking, "Lock range", "lockRange", " studs")

	-- Auto.
	left, right = Gui.addPage("Auto", 2)
	local m1 = Gui.card(left, "Auto M1")
	Gui.toggle(m1, "Enabled", "autoM1")
	Gui.keybind(m1, "Hold key", "m1Key")
	Gui.slider(m1, "Delay", "m1Delay", " ms")
	Gui.slider(m1, "Range", "m1Range", " studs")
	local shove = Gui.card(left, "Shove M1")
	Gui.toggle(shove, "Enabled", "shoveM1")
	Gui.toggle(shove, "Face enemy", "shoveFace")
	Gui.slider(shove, "Delay", "shoveDelay", " ms")
	Gui.note(shove, "Cuts off an enemy shove with an M1 the frame it is seen, through your own block, once it is near and facing you.")
	local consec = Gui.card(left, "Consecutive block")
	Gui.toggle(consec, "Enabled", "consecBlock")
	Gui.slider(consec, "Unblock lead", "consecLead", " ms")
	Gui.note(consec, "Blocks a set of consecutive punches from the first frame it is aimed at you, and lets go a moment before it ends so your next M1 is free.")
	local block = Gui.card(right, "Auto block")
	Gui.toggle(block, "Enabled", "autoBlock")
	Gui.keybind(block, "Block key", "blockKey")
	Gui.dropdown(block, "Key mode", "blockMode")
	Gui.slider(block, "Range", "blockRange", " studs")
	Gui.slider(block, "Hold", "blockHold", " ms")
	Gui.toggle(block, "Dash predict", "dashPredict")
	Gui.slider(block, "Predict range", "predictRange", " studs")
	Boomy.blockStat = Gui.note(block, string.format("%d blocked", AutoBlock.count))
	Gui.note(block, "Hold: how long block stays up after a swing. Dash predict: an M1 right out of a side dash (hook dash, long arms) is blocked at once, from Predict range.")
	local detect = Gui.card(right, "Detection")
	Gui.note(detect, "Blocks M1 swings and M1 uppercuts, including M1s out of side dashes.")
	Gui.toggle(detect, "Animation logger", "animLogger")
	Gui.note(detect, "Logs animation ids to find new moves.")

	-- Macros.
	left, right = Gui.addPage("Macros", 3)
	Gui.buildMacros(left, right)

	-- Movement.
	left, right = Gui.addPage("Movement", 4)
	local tricks = Gui.card(left, "Tricks")
	Gui.toggle(tricks, "Anti ragdoll", "antiRagdoll")
	Gui.toggle(tricks, "Teleport behind", "teleportBehind")
	Gui.keybind(tricks, "Teleport key", "teleportKey")
	Gui.slider(tricks, "Distance behind", "teleportDistance", " studs")

	-- Settings.
	left, right = Gui.addPage("Settings", 5)
	local appearance = Gui.card(left, "Appearance")
	Gui.input(appearance, "Hub name", "hubName", 14)
	Gui.input(appearance, "Tagline", "tagline", 26)
	Gui.dropdown(appearance, "Accent color", "accent")
	Gui.slider(appearance, "Menu scale", "uiScale", "%")
	Gui.slider(appearance, "Background dim", "dim", "%")
	Gui.bindRefresh("accent", Gui.applyTheme)

	local interface = Gui.card(right, "Interface")
	Gui.keybind(interface, "Menu key", "menuKey")
	Gui.toggle(interface, "Notifications", "notifications")
	local data = Gui.card(right, "Config")
	Gui.note(data, "Saved automatically in Boomy/config.json")
	Gui.button(data, "Reset all settings", function()
		for name, default in pairs(DEFAULTS) do
			Gui.set(name, default)
		end

		Notify.show("Settings reset")
	end)
	Gui.note(data, "Panic key: End (removes Boomy instantly)")

	Gui.setTab("Combat")

	-- Toasts stack in the bottom right corner.
	Gui.toasts = create("Frame", {
		AnchorPoint = Vector2.new(1, 1),
		Position = UDim2.new(1, -20, 1, -20),
		Size = UDim2.fromOffset(250, 300),
		BackgroundTransparency = 1,
	}, screen)
	create("UIListLayout", {
		HorizontalAlignment = Enum.HorizontalAlignment.Right,
		VerticalAlignment = Enum.VerticalAlignment.Bottom,
		SortOrder = Enum.SortOrder.LayoutOrder,
		Padding = UDim.new(0, 6),
	}, Gui.toasts)

	-- Dragging follows the pointer wherever it goes.
	boomyMaid:add(userInputService.InputChanged:Connect(function(input)
		if Gui.dragging and input.UserInputType == Enum.UserInputType.MouseMovement then
			Gui.dragging(input.Position)
		end
	end))
end

-- Macros.

---Turn what was typed into a key name Roblox knows, or nil when there is no such key.
---@param text string
---@return string?
function Macros.keyName(text)
	text = tostring(text):gsub("%s", "")
	if text == "" then
		return nil
	end

	local digits = { "One", "Two", "Three", "Four", "Five", "Six", "Seven", "Eight", "Nine" }
	if text:match("^%d$") then
		return text == "0" and "Zero" or digits[tonumber(text)]
	end

	local name = #text == 1 and text:upper() or (text:sub(1, 1):upper() .. text:sub(2))
	local ok, code = pcall(function()
		return Enum.KeyCode[name]
	end)

	return ok and code and name or nil
end

---The virtual key code of a key name, for executors whose key functions take numbers.
---@param name string
---@return number?
function Macros.vk(name)
	if #name == 1 then
		return string.byte(name)
	end

	local map = {
		Zero = 0x30, One = 0x31, Two = 0x32, Three = 0x33, Four = 0x34, Five = 0x35, Six = 0x36, Seven = 0x37, Eight = 0x38, Nine = 0x39,
		Space = 0x20, Tab = 0x09, Return = 0x0D, LeftShift = 0xA0, LeftControl = 0xA2, LeftAlt = 0xA4,
	}

	return map[name]
end

---Push a key down. Executors differ on what the key functions take, so both forms are tried.
---@param name string
function Macros.press(name)
	if not keypress then
		return
	end

	if not pcall(keypress, Enum.KeyCode[name]) then
		local vk = Macros.vk(name)
		if vk then
			pcall(keypress, vk)
		end
	end
end

---Let a key go.
---@param name string
function Macros.release(name)
	if not keyrelease then
		return
	end

	if not pcall(keyrelease, Enum.KeyCode[name]) then
		local vk = Macros.vk(name)
		if vk then
			pcall(keyrelease, vk)
		end
	end
end

---Send a chat message, through the new chat when the game uses it and the old one otherwise.
---@param text string
function Macros.chat(text)
	if text == "" then
		return
	end

	pcall(function()
		local channels = textChatService:FindFirstChild("TextChannels")
		local general = channels and channels:FindFirstChild("RBXGeneral")
		if textChatService.ChatVersion == Enum.ChatVersion.TextChatService and general then
			general:SendAsync(text)
			return
		end

		local events = replicatedStorage:FindFirstChild("DefaultChatSystemChatEvents")
		local say = events and events:FindFirstChild("SayMessageRequest")
		if say then
			say:FireServer(text, "All")
		end
	end)
end

---Do one step. The milliseconds are the hold time for Hold, the length of a Wait, and the pause after anything else.
---@param step table
function Macros.perform(step)
	local kind = step.type
	if kind == "Key" then
		Macros.press(step.value)
		task.wait(0.03)
		Macros.release(step.value)
	elseif kind == "Hold" then
		Macros.press(step.value)
		task.wait(step.ms / 1000)
		Macros.release(step.value)
		return
	elseif kind == "M1" then
		if mouse1click then
			mouse1click()
		end
	elseif kind == "M2" then
		if mouse2click then
			mouse2click()
		end
	elseif kind == "Chat" then
		Macros.chat(step.value)
	end

	task.wait(step.ms / 1000)
end

---Start a macro. A macro that is already running is left alone.
---@param macro table
function Macros.start(macro)
	if macro.runId then
		return
	end

	Macros.counter = Macros.counter + 1
	local id = Macros.counter
	macro.runId = id

	task.spawn(function()
		repeat
			for _, step in ipairs(macro.steps) do
				if macro.runId ~= id then
					break
				end

				Macros.perform(step)
			end

			task.wait()
		until macro.mode == "Once" or macro.runId ~= id

		if macro.runId == id then
			macro.runId = nil
		end
	end)
end

---Stop a macro.
---@param macro table
function Macros.stop(macro)
	macro.runId = nil
end

---Stop every macro.
function Macros.stopAll()
	for _, macro in ipairs(Macros.list) do
		macro.runId = nil
	end
end

---A key went down or up: start, toggle or stop the macros bound to it.
---@param name string
---@param down boolean
function Macros.onKey(name, down)
	for _, macro in ipairs(Macros.list) do
		if macro.key == name then
			if down then
				if macro.mode == "Loop" and macro.runId then
					Macros.stop(macro)
				else
					Macros.start(macro)
				end
			elseif macro.mode == "Hold" then
				Macros.stop(macro)
			end
		end
	end
end

---Make a new empty macro and select it.
function Macros.new()
	table.insert(Macros.list, { name = "Macro " .. (#Macros.list + 1), key = "None", mode = "Once", steps = {} })
	Macros.selected = #Macros.list
end

---Save the macros.
function Macros.save()
	if not writefile then
		return
	end

	local clean = {}
	for _, macro in ipairs(Macros.list) do
		table.insert(clean, { name = macro.name, key = macro.key, mode = macro.mode, steps = macro.steps })
	end

	pcall(function()
		if makefolder and isfolder and not isfolder(ASSET_FOLDER) then
			makefolder(ASSET_FOLDER)
		end

		writefile(MACRO_PATH, httpService:JSONEncode(clean))
	end)
end

---Load the saved macros, keeping only what is valid, or start with one example.
function Macros.load()
	Macros.list = {}

	if isfile and readfile and isfile(MACRO_PATH) then
		local ok, decoded = pcall(function()
			return httpService:JSONDecode(readfile(MACRO_PATH))
		end)

		if ok and type(decoded) == "table" then
			for _, entry in ipairs(decoded) do
				if type(entry) == "table" and type(entry.name) == "string" then
					local macro = {
						name = entry.name:sub(1, 24),
						key = type(entry.key) == "string" and entry.key or "None",
						mode = table.find(MACRO_MODES, entry.mode) and entry.mode or "Once",
						steps = {},
					}

					for _, step in ipairs(type(entry.steps) == "table" and entry.steps or {}) do
						if type(step) == "table" and table.find(STEP_TYPES, step.type) then
							table.insert(macro.steps, {
								type = step.type,
								value = type(step.value) == "string" and step.value or "",
								ms = math.clamp(tonumber(step.ms) or 0, 0, 10000),
							})
						end
					end

					table.insert(Macros.list, macro)
				end
			end

			return
		end
	end

	table.insert(Macros.list, {
		name = "Example combo",
		key = "None",
		mode = "Once",
		steps = {
			{ type = "Key", value = "One", ms = 120 },
			{ type = "M1", value = "", ms = 90 },
			{ type = "M1", value = "", ms = 90 },
			{ type = "Key", value = "Two", ms = 0 },
		},
	})
end

-- Macro gui.

---Remove everything inside a container except its layout and padding.
---@param container Instance
local function clearChildren(container)
	for _, child in ipairs(container:GetChildren()) do
		if not child:IsA("UIListLayout") and not child:IsA("UIPadding") then
			child:Destroy()
		end
	end
end

---A small button.
---@param parent Instance
---@param props table
---@return TextButton
local function smallButton(parent, props)
	local base = {
		BackgroundColor3 = COLORS.field,
		BorderSizePixel = 0,
		TextColor3 = COLORS.text,
		Font = Enum.Font.BuilderSansBold,
		TextSize = 12,
		AutoButtonColor = false,
	}

	for name, value in pairs(props) do
		base[name] = value
	end

	local button = create("TextButton", base, parent)
	corner(button, 6)
	return button
end

---A small text box.
---@param parent Instance
---@param props table
---@return TextBox
local function smallBox(parent, props)
	local base = {
		BackgroundColor3 = COLORS.field,
		BorderSizePixel = 0,
		TextColor3 = COLORS.text,
		PlaceholderColor3 = COLORS.dim,
		Font = Enum.Font.BuilderSansMedium,
		TextSize = 13,
		ClearTextOnFocus = false,
	}

	for name, value in pairs(props) do
		base[name] = value
	end

	local box = create("TextBox", base, parent)
	corner(box, 6)
	return box
end

---A row of buttons that share the width.
---@param body Frame
---@param actions table
function Gui.actions(body, actions)
	local line = row(body, 42)
	create("UIListLayout", {
		FillDirection = Enum.FillDirection.Horizontal,
		VerticalAlignment = Enum.VerticalAlignment.Center,
		HorizontalAlignment = Enum.HorizontalAlignment.Center,
		SortOrder = Enum.SortOrder.LayoutOrder,
		Padding = UDim.new(0, 6),
	}, line)

	for index, action in ipairs(actions) do
		local button = smallButton(line, {
			Size = UDim2.new(1 / #actions, -6, 0, 28),
			Text = action[1],
			LayoutOrder = index,
			BackgroundColor3 = action[3] and COLORS.accentSoft or COLORS.field,
		})

		if action[3] then
			themed(button, "BackgroundColor3", "accentSoft")
		end

		boomyMaid:add(button.MouseButton1Click:Connect(action[2]))
	end
end

---Rebuild the editor for the selected macro.
function Gui.buildEditor()
	local macroMaid = Gui.macroMaid
	local macro = Macros.list[Macros.selected]
	if not macro then
		Gui.note(Gui.editor, "Create a macro to edit it.")
		return
	end

	-- Name.
	local line = row(Gui.editor, 40)
	local nameBox = smallBox(line, { Position = UDim2.fromOffset(16, 7), Size = UDim2.new(1, -32, 0, 28), Text = macro.name, PlaceholderText = "Macro name", TextXAlignment = Enum.TextXAlignment.Left })
	create("UIPadding", { PaddingLeft = UDim.new(0, 10) }, nameBox)
	macroMaid:add(nameBox.FocusLost:Connect(function()
		macro.name = (nameBox.Text ~= "" and nameBox.Text or macro.name):sub(1, 24)
		Macros.save()
		Gui.refreshMacros()
	end))

	-- Trigger key.
	line = row(Gui.editor, 38)
	label(line, { Position = UDim2.fromOffset(16, 0), Size = UDim2.new(1, -110, 1, 0), Text = "Trigger key" })
	local keyButton = smallButton(line, { AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -16, 0.5, 0), Size = UDim2.fromOffset(84, 26), Text = macro.key, TextColor3 = COLORS.accent })
	macroMaid:add(keyButton.MouseButton1Click:Connect(function()
		keyButton.Text = "..."
		Gui.capture = function(code)
			Gui.capture = nil
			macro.key = code == Enum.KeyCode.Escape and "None" or code.Name
			Macros.save()
			Gui.refreshMacros()
		end
	end))

	-- Mode.
	line = row(Gui.editor, 38)
	label(line, { Position = UDim2.fromOffset(16, 0), Size = UDim2.new(1, -110, 1, 0), Text = "Mode" })
	local modeButton = smallButton(line, { AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -16, 0.5, 0), Size = UDim2.fromOffset(84, 26), Text = macro.mode })
	macroMaid:add(modeButton.MouseButton1Click:Connect(function()
		macro.mode = MACRO_MODES[(table.find(MACRO_MODES, macro.mode) % #MACRO_MODES) + 1]
		Macros.stop(macro)
		Macros.save()
		Gui.refreshMacros()
	end))
	Gui.note(Gui.editor, MACRO_HINTS[macro.mode])

	-- Steps.
	line = row(Gui.editor, 30)
	label(line, { Position = UDim2.fromOffset(16, 6), Size = UDim2.new(1, -32, 0, 18), Text = "STEPS   type  ·  key or text  ·  ms", TextSize = 11, TextColor3 = COLORS.dim, Font = Enum.Font.BuilderSansBold })

	for index, step in ipairs(macro.steps) do
		line = row(Gui.editor, 36)
		local needsValue = step.type == "Key" or step.type == "Hold" or step.type == "Chat"

		local typeButton = smallButton(line, { Position = UDim2.fromOffset(16, 5), Size = UDim2.fromOffset(60, 26), Text = step.type, TextColor3 = COLORS.accent })
		macroMaid:add(typeButton.MouseButton1Click:Connect(function()
			step.type = STEP_TYPES[(table.find(STEP_TYPES, step.type) % #STEP_TYPES) + 1]
			if step.type == "Key" or step.type == "Hold" then
				step.value = Macros.keyName(step.value) or "One"
			elseif step.type ~= "Chat" then
				step.value = ""
			end

			Macros.save()
			Gui.refreshMacros()
		end))

		local valueBox = smallBox(line, {
			Position = UDim2.fromOffset(82, 5),
			Size = UDim2.fromOffset(104, 26),
			Text = needsValue and step.value or "",
			PlaceholderText = step.type == "Chat" and "message" or (needsValue and "key" or ""),
			TextEditable = needsValue,
			BackgroundTransparency = needsValue and 0 or 0.7,
			TextXAlignment = Enum.TextXAlignment.Left,
		})
		create("UIPadding", { PaddingLeft = UDim.new(0, 8), PaddingRight = UDim.new(0, 8) }, valueBox)
		macroMaid:add(valueBox.FocusLost:Connect(function()
			if step.type == "Chat" then
				step.value = valueBox.Text:sub(1, 120)
			else
				local name = Macros.keyName(valueBox.Text)
				if name then
					step.value = name
				else
					Notify.show("Unknown key: " .. valueBox.Text)
				end

				valueBox.Text = step.value
			end

			Macros.save()
		end))

		local msBox = smallBox(line, { Position = UDim2.fromOffset(192, 5), Size = UDim2.fromOffset(52, 26), Text = tostring(step.ms), PlaceholderText = "ms", TextXAlignment = Enum.TextXAlignment.Center })
		macroMaid:add(msBox.FocusLost:Connect(function()
			step.ms = math.clamp(math.floor(tonumber(msBox.Text) or step.ms), 0, 10000)
			msBox.Text = tostring(step.ms)
			Macros.save()
		end))

		local remove = smallButton(line, { Position = UDim2.fromOffset(250, 5), Size = UDim2.fromOffset(26, 26), Text = "x", TextColor3 = COLORS.dim })
		macroMaid:add(remove.MouseButton1Click:Connect(function()
			table.remove(macro.steps, index)
			Macros.save()
			Gui.refreshMacros()
		end))
	end

	line = row(Gui.editor, 42)
	local add = smallButton(line, { Position = UDim2.fromOffset(16, 6), Size = UDim2.new(1, -32, 0, 30), Text = "+ Add step", TextColor3 = COLORS.accent })
	macroMaid:add(add.MouseButton1Click:Connect(function()
		table.insert(macro.steps, { type = "Key", value = "One", ms = 100 })
		Macros.save()
		Gui.refreshMacros()
	end))
end

---Rebuild the macro list and the editor.
function Gui.refreshMacros()
	Gui.macroMaid:clean()
	clearChildren(Gui.macroList)
	clearChildren(Gui.editor)

	for index, macro in ipairs(Macros.list) do
		local selected = index == Macros.selected
		local entry = create("TextButton", {
			Size = UDim2.new(1, 0, 0, 32),
			BackgroundColor3 = selected and COLORS.accent or COLORS.field,
			BackgroundTransparency = selected and 0.78 or 0.45,
			BorderSizePixel = 0,
			Text = "",
			AutoButtonColor = false,
			LayoutOrder = index,
		}, Gui.macroList)
		corner(entry, 7)
		label(entry, { Position = UDim2.fromOffset(12, 0), Size = UDim2.new(1, -92, 1, 0), Text = macro.name, TextTruncate = Enum.TextTruncate.AtEnd })
		label(entry, {
			AnchorPoint = Vector2.new(1, 0),
			Position = UDim2.new(1, -10, 0, 0),
			Size = UDim2.fromOffset(74, 32),
			Text = macro.key,
			TextXAlignment = Enum.TextXAlignment.Right,
			TextColor3 = macro.runId and COLORS.accent or COLORS.dim,
			TextSize = 12,
		})

		Gui.macroMaid:add(entry.MouseButton1Click:Connect(function()
			Macros.selected = index
			Gui.refreshMacros()
		end))
	end

	Gui.buildEditor()
end

---Build the macro page: the list on the left, the editor on the right.
---@param left Frame
---@param right Frame
function Gui.buildMacros(left, right)
	Gui.macroMaid = Maid.new()
	boomyMaid:add(function()
		Macros.stopAll()
		Gui.macroMaid:clean()
	end)

	local listCard = Gui.card(left, "Your macros")
	Gui.macroList = create("Frame", { Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundTransparency = 1, LayoutOrder = 1 }, listCard)
	create("UIPadding", { PaddingLeft = UDim.new(0, 16), PaddingRight = UDim.new(0, 16), PaddingBottom = UDim.new(0, 8) }, Gui.macroList)
	create("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 4) }, Gui.macroList)

	Gui.actions(listCard, {
		{ "New", function()
			Macros.new()
			Macros.save()
			Gui.refreshMacros()
		end, true },
		{ "Delete", function()
			local macro = Macros.list[Macros.selected]
			if not macro then
				return
			end

			Macros.stop(macro)
			table.remove(Macros.list, Macros.selected)
			Macros.selected = math.clamp(Macros.selected, 1, math.max(#Macros.list, 1))
			Macros.save()
			Gui.refreshMacros()
		end },
		{ "Run", function()
			local macro = Macros.list[Macros.selected]
			if not macro then
				return
			end

			if macro.runId then
				Macros.stop(macro)
			else
				Macros.start(macro)
			end

			Gui.refreshMacros()
		end },
	})
	Gui.note(listCard, "Run again to stop a looping macro.")

	local editorCard = Gui.card(right, "Editor")
	Gui.editor = create("Frame", { Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundTransparency = 1, LayoutOrder = 1 }, editorCard)
	create("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder }, Gui.editor)

	Gui.refreshMacros()
end

-- Theme.

---Apply the chosen accent color to the palette and to everything that follows it.
function Gui.applyTheme()
	local theme = THEMES[Settings.accent] or THEMES.Purple
	COLORS.accent, COLORS.accentSoft = theme[1], theme[2]

	for _, entry in ipairs(Gui.themed) do
		local instance = entry[1]
		if instance.Parent then
			instance[entry[2]] = COLORS[entry[3]]
		end
	end

	for key, list in pairs(Gui.refreshers) do
		if key ~= "accent" then
			for _, refresh in ipairs(list) do
				refresh()
			end
		end
	end

	if Gui.macroList then
		Gui.refreshMacros()
	end
end

-- Notify.

---Show a short message in the corner. The same message is not repeated within a second.
---@param message string
function Notify.show(message)
	if not Settings.notifications or not Gui.toasts then
		return
	end

	local now = os.clock()
	if Notify.lastText == message and now - Notify.lastAt < 1 then
		return
	end

	Notify.lastText, Notify.lastAt = message, now
	Notify.order = Notify.order + 1

	local toast = create("Frame", { Size = UDim2.fromOffset(230, 34), BackgroundColor3 = COLORS.panel, BackgroundTransparency = 0.1, BorderSizePixel = 0, LayoutOrder = Notify.order }, Gui.toasts)
	corner(toast, 8)
	local edge = outline(toast, COLORS.accent, 0.4)
	local bar = create("Frame", { Position = UDim2.fromOffset(0, 8), Size = UDim2.fromOffset(3, 18), BackgroundColor3 = COLORS.accent, BorderSizePixel = 0 }, toast)
	corner(bar, 2)
	local text = label(toast, { Position = UDim2.fromOffset(16, 0), Size = UDim2.new(1, -26, 1, 0), Text = message, TextSize = 12 })

	task.delay(2.4, function()
		pcall(function()
			local info = TweenInfo.new(0.3)
			tweenService:Create(toast, info, { BackgroundTransparency = 1 }):Play()
			tweenService:Create(edge, info, { Transparency = 1 }):Play()
			tweenService:Create(bar, info, { BackgroundTransparency = 1 }):Play()
			tweenService:Create(text, info, { TextTransparency = 1 }):Play()
			task.wait(0.35)
			toast:Destroy()
		end)
	end)
end

-- Auto Block.

-- Block is the F key.
local BLOCK_KEY = Enum.KeyCode.F
local PRESS = { Goal = "KeyPress", Key = BLOCK_KEY }
local RELEASE = { Goal = "KeyRelease", Key = BLOCK_KEY }

-- Auto Block: the animations of plain M1 swings and of the M1 uppercut (the uppercut move is not among them); the
-- animations that are something else; how often the fighters in the folder are matched against the ones listened to;
-- how far past the range enemies are still watched; how wide the aim cone is (widened by how much of the view our body
-- fills, never past the maximum) and how wide it is up close; how far in front of us an enemy must be (the cosine of
-- the angle, since block only stops blows from the front) and how near counts as overlapping; how far past the range a
-- held block lasts; how long a swing's track may stop before its end and still count as cut short; how long a marker's
-- hold is renewed for, and the longest a marker swing is followed; how long a swing lasts when its track does not say;
-- the most the ping adds to a hold; how far ahead an enemy's position is read; and the shortest hold the marker may end.
local UPPERCUT_IDS = { [10503381238] = true, [13379003796] = true }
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
local OTHER_IDS = { [10471336737] = true, [10466974800] = true }
local SYNC = 1
local SLACK = 10
local FLAT = Vector3.new(1, 0, 1)
local AIM = math.rad(70)
local AIM_MAX = math.rad(115)
local AIM_CLOSE = math.rad(110)
local HITBOX = 2.5
local CLOSE = 5
local FRONT = -0.2
local OVERLAP = 2
local RELEASE_PAST = 8
local CUT_SLACK = 0.04
local MARKER_RENEW = 0.12
local MARKER_MAX = 1
local FALLBACK = 0.5
local PING_MAX = 0.1
local DASH_IDS = { [10480793962] = true, [10480796021] = true }
local DASH_MARKERS = { SideDash = true }
local HOOK_WINDOW = 0.7
-- Shove M1: the shove animation, how much the enemy must face us (the cosine of the angle) and how near it may be to
-- not need to, how long before the same enemy is answered again, how long a shove stays worth answering (a late M1 is
-- only a wasted swing), how far ahead an enemy is judged, and how long the click is held. M1: the gap between two M1s
-- and how long block waits to come back after an M1. Consecutive Block: the string's animation, how far away it is
-- blocked, and how long a string lasts when its track does not say.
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
local M1_GAP = 0.12
local M1_RESUME = 0.26
local CONSEC_ID = 10466974800
local CONSEC_RANGE = 8.382
local CONSEC_FALLBACK = 1
local LOOKAHEAD = 0.2
local MIN_HOLD = 0.1
local MOVING = 6
local FRONT_MOVING = -0.5
local AIM_MOVING = math.rad(12)

local function connect(signal, callback)
	return boomyMaid:add(signal:Connect(callback))
end

---Run one part of the combat code. A failure is warned about (at most every few seconds per part) and does not stop
---the rest.
---@param name string
---@param callback function
local function guard(name, callback, ...)
	local ok, message = pcall(callback, ...)
	if not ok then
		local now = os.clock()
		Boomy.warnedAt = Boomy.warnedAt or {}
		if now - (Boomy.warnedAt[name] or 0) > 5 then
			Boomy.warnedAt[name] = now
			warn("[boomy] " .. name .. ": " .. tostring(message))
		end
	end
end

---Whether Auto Block is running right now: switched on, and in Hold mode only while its key is down.
---@return boolean
local function active()
	return Settings.autoBlock and (Settings.blockMode ~= "Hold" or Boomy.held)
end

---The remote the game listens to, on our own character.
---@return RemoteEvent?
local function getCommunicate()
	local character = localPlayer.Character
	return character and character:FindFirstChild("Communicate")
end

---Fire the remote.
---@param payload table
---@return boolean
local function send(payload)
	local communicate = getCommunicate()
	if not communicate then
		return false
	end

	communicate:FireServer(payload)
	return true
end

---Where we stand, or nil while there is no character.
---@return Vector3?
local function getSelf()
	local character = localPlayer.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	return root and root.Position
end

---How fast we are moving across the ground.
---@return Vector3
local function getSelfVelocity()
	local character = localPlayer.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	return root and root.AssemblyLinearVelocity * FLAT or Vector3.zero
end

---The way we face, flat on the ground.
---@return Vector3?
local function getSelfLook()
	local character = localPlayer.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	return root and root.CFrame.LookVector * FLAT
end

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

---Whether we are knocked down or dead, and so cannot act.
---@return boolean
local function selfDown()
	local character = localPlayer.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not humanoid or humanoid.Health <= 0 then
		return true
	end

	local ok, state = pcall(humanoid.GetState, humanoid)
	return ok and DOWN_STATES[state] == true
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

-- Block: every swing owns its own hold, and block is down while any hold is. Block that the player holds with the key is
-- never pressed again or let go of from here.
local Block = { holding = false, holds = {}, pausedUntil = 0 }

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

local Shove = { list = {}, again = {}, count = 0, lag = "none yet" }
local Consec = { list = {}, count = 0 }

-- Enemies: every fighter in the Live folder is listened to. A model that goes away, or whose character is replaced, has
-- all of its connections let go of, and the folder is matched against the records once a second, so no fighter is missed
-- and no record outlives its model.
local Enemies = { byModel = {}, syncAt = 0 }

---Listen to one fighter.
---@param model Instance
function Enemies.add(model)
	if Boomy.dead or Enemies.byModel[model] or not model:IsA("Model") or model == localPlayer.Character then
		return
	end

	if playersService:GetPlayerFromCharacter(model) == localPlayer then
		return
	end

	local record = { model = model, alive = true, ready = false, connections = {}, listened = {}, blockDone = setmetatable({}, { __mode = "k" }), shoveDone = setmetatable({}, { __mode = "k" }), consecDone = setmetatable({}, { __mode = "k" }) }
	Enemies.byModel[model] = record

	task.spawn(function()
		local humanoid = model:WaitForChild("Humanoid", 5)
		local root = model:WaitForChild("HumanoidRootPart", 5)

		-- The wait can end after the fighter is gone, or after it was removed by hand: then there is nothing to keep.
		if Boomy.dead or Enemies.byModel[model] ~= record or not humanoid or not root then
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
				guard("animation", AutoBlock.onTrack, record, track)
				guard("animation", Shove.onTrack, record, track)
				guard("animation", Consec.onTrack, record, track)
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
			elseif DASH_MARKERS[instance.Name] and instance.Parent == model then
				AutoBlock.predict(record)
			elseif instance.Name == "Shove" then
				guard("marker", Shove.onMarker, record, instance)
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
		if Boomy.dead or not live then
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

---The tracks an enemy is playing. They are read once per frame (in the pass before physics) and the pass after it
---reuses them: events cover anything that starts in between.
---@param record table
---@return table
local function playingTracks(record)
	if not record.tracks or (Boomy.fresh and record.tracksPass ~= Boomy.pass) then
		record.tracks = record.source:GetPlayingAnimationTracks()
		record.tracksPass = Boomy.pass
	end

	return record.tracks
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

-- Auto Block. Only M1 swings and M1 uppercuts are answered (the uppercut move, shoves, strings and everything else are
-- left alone). A swing is blocked on the frame its animation starts, or the frame the enemy's M1 marker appears,
-- whichever the game shows first. Block only stops blows from the front, so an enemy is a threat only while it is in
-- front of us, aimed at us, and (where it will be when the blow lands) in reach. Every swing owns its own hold, so a
-- chain of M1s is one unbroken block. A hold ends when the swing does: when the game takes the enemy's M1 marker away,
-- when its track ends (plus the tail and half the ping), or at once when the swing is cut short (the track stops early,
-- or the enemy is ragdolled, frozen or launched).

local pingAt, pingValue = -1, 0

---Half the round trip, so a hold lasts until the server has seen the swing end.
---@param now number
---@return number
local function pingLead(now)
	if now - pingAt >= 0.5 then
		pingAt = now
		local ok, value = pcall(function()
			return statsService.Network.ServerStatsItem["Data Ping"]:GetValue()
		end)
		pingValue = ok and type(value) == "number" and math.clamp(value / 2000, 0, PING_MAX) or 0
	end

	return pingValue
end

---The id of an animation track, or nil.
---@param track AnimationTrack
---@return number?
local function animationId(track)
	return tonumber(string.match(track.Animation and track.Animation.AnimationId or "", "%d+"))
end

---Whether a blow from this enemy can be stopped by blocking and is meant for us: in front of us, aimed at us (the cone
---widens with how much of the view our body fills), at this distance. While we move the facing the server has is
---older than ours and the enemy's aim is stale by the time the blow lands, so both tests give a little.
---@param record table
---@param toMe Vector3 the ground vector from the enemy to us
---@param myLook Vector3?
---@param distance number
---@param moving boolean
---@return boolean
local function blockAimed(record, toMe, myLook, distance, moving)
	if toMe.Magnitude < 0.01 then
		return true
	end

	local front = moving and FRONT_MOVING or FRONT
	if distance > OVERLAP and myLook and myLook.Magnitude > 0.01 and myLook.Unit:Dot(-toMe.Unit) < front then
		return false
	end

	local look = record.root.CFrame.LookVector * FLAT
	if look.Magnitude < 0.01 then
		return true
	end

	local limit = distance <= CLOSE and AIM_CLOSE or math.min(AIM + math.atan(HITBOX / distance), AIM_MAX)
	if moving then
		limit = math.min(limit + AIM_MOVING, math.rad(150))
	end

	return math.acos(math.clamp(look.Unit:Dot(toMe.Unit), -1, 1)) <= limit
end

---Where the two of us are in relation to each other when the blow lands, counting both our movements and the delay the
---replication adds: the ground vector from the enemy to us, now and then, and the nearer of the two distances.
---@param record table
---@param myPos Vector3
---@param myVelocity Vector3
---@param seconds number
---@param ping number
---@return number distance, Vector3 now, Vector3 later
local function threatGeometry(record, myPos, myVelocity, seconds, ping)
	local position = record.root.Position
	local velocity = record.root.AssemblyLinearVelocity
	local ahead = math.clamp(seconds, 0, LOOKAHEAD) + ping
	local nowX, nowZ = myPos.X - position.X, myPos.Z - position.Z
	local laterX = nowX + (myVelocity.X - velocity.X) * ahead
	local laterZ = nowZ + (myVelocity.Z - velocity.Z) * ahead
	local distance = math.min(math.sqrt(nowX * nowX + nowZ * nowZ), math.sqrt(laterX * laterX + laterZ * laterZ))
	return distance, Vector3.new(nowX, 0, nowZ), Vector3.new(laterX, 0, laterZ)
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

---Judge one swing: block it if it is a threat, and say whether it is over.
---@param item table
---@param now number
---@param myPos Vector3
---@param myLook Vector3?
---@param myVelocity Vector3
---@return boolean done
local function blockJudge(item, now, myPos, myLook, myVelocity)
	local record, track = item.record, item.track
	if not record.alive or not record.root.Parent or selfDown() then
		blockCut(item)
		return true
	end

	-- A swing that was cut short stops blocking at once, however much of its track was left.
	if swingCancelled(record) or (track and not track.IsPlaying and now < item.endsAt - CUT_SLACK) then
		blockCut(item)
		return true
	end

	local tail = Settings.blockHold / 1000
	local settle = tail + item.ping

	-- An M1 thrown early in a side dash is the same hook dash: the dash may be seen a frame after the swing, or still be
	-- going when it starts, so this is checked every frame rather than once.
	if not item.hooked and Settings.dashPredict and record.sideDashAt and record.sideDashAt >= item.startedAt - HOOK_WINDOW then
		item.hooked = true
		item.range = math.max(Settings.predictRange, Settings.blockRange)
	end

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
		blockCut(item)
		return true
	end

	local distance, toNow, toLater = threatGeometry(record, myPos, myVelocity, item.endsAt - now, item.ping)
	if item.holding then
		if distance > item.range + RELEASE_PAST then
			blockCut(item)
			return true
		end

		-- A marker lasts as long as the swing does, so its hold is renewed for as long as it is there.
		if item.marker and not item.gone then
			Block.hold(item, MARKER_RENEW + item.ping, now)
		end

		return false
	end

	local moving = myVelocity.Magnitude > MOVING or record.root.AssemblyLinearVelocity.Magnitude > MOVING * 2
	local aimed = distance <= item.range
		and (item.hooked or blockAimed(record, toNow, myLook, toNow.Magnitude, moving) or (moving and blockAimed(record, toLater, myLook, toLater.Magnitude, true)))
	if aimed and answerable(record) and not (isrbxactive and not isrbxactive()) then
		item.holding = true
		item.holdAt = now
		AutoBlock.count += 1
		if Boomy.blockStat then
			Boomy.blockStat.Text = string.format("%d blocked", AutoBlock.count)
		end

		if item.marker and not item.gone then
			Block.hold(item, MARKER_RENEW + item.ping, now)
		else
			Block.hold(item, math.max(item.endsAt + settle - now, settle), now)
		end
	end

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
	else
		item.endsAt = now + MARKER_MAX
	end

	table.insert(AutoBlock.list, item)
	local myPos = getSelf()
	if myPos and blockJudge(item, now, myPos, getSelfLook(), getSelfVelocity()) then
		table.remove(AutoBlock.list, table.find(AutoBlock.list, item))
	end
end

---An enemy played an animation: an M1 swing or an M1 uppercut is followed.
---@param record table
---@param track AnimationTrack
function AutoBlock.onTrack(record, track)
	if not active() or not record.ready or not record.alive or record.blockDone[track] or not track.IsPlaying then
		return
	end

	local id = animationId(track)
	if not id or not (M1_IDS[id] or UPPERCUT_IDS[id]) then
		return
	end

	record.blockDone[track] = true
	pcall(function()
		local connection
		connection = track.Stopped:Connect(function()
			connection:Disconnect()
			task.delay(0.3, function()
				record.blockDone[track] = nil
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
	local ok, tracks = pcall(record.source.GetPlayingAnimationTracks, record.source)
	for _, track in ipairs(ok and tracks or {}) do
		local id = animationId(track)
		if id and track.IsPlaying and OTHER_IDS[id] then
			return
		end
	end

	blockAdd(record, nil, marker)
end

-- Dash predict. Hook dashes and long arms: an enemy side dashes and M1s out of it, from further than a plain swing
-- reaches. A side dash on its own is left alone. The enemy is only remembered as having side dashed, and an M1 that
-- starts out of that dash is blocked at once, from as far as Predict range, without the facing test (a dash ends at an
-- angle and the swing still lands).

---An enemy side dashed (its animation or the game's marker is there now).
---@param record table
function AutoBlock.predict(record)
	record.sideDashAt = os.clock()
end

---Find swings nothing announced, judge every swing being followed, and keep block in step with the holds.
---@param now number
---@param myPos Vector3?
function AutoBlock.step(now, myPos)
	if not active() then
		if #AutoBlock.list > 0 then
			AutoBlock.reset()
		end

		return
	end

	if not myPos then
		return
	end

	if Boomy.fresh then
		Enemies.sync(now)
		local reach = Settings.blockRange + SLACK
		if Settings.dashPredict then
			reach = math.max(reach, Settings.predictRange)
		end

		for _, record in pairs(Enemies.byModel) do
			if record.ready and record.alive and record.root.Parent and isNear(record, myPos, reach) then
				for _, track in ipairs(playingTracks(record)) do
					AutoBlock.onTrack(record, track)
					if Settings.dashPredict and track.IsPlaying and DASH_IDS[animationId(track) or 0] then
						AutoBlock.predict(record)
					end
				end

				if Settings.dashPredict then
					for name in pairs(DASH_MARKERS) do
						if record.model:FindFirstChild(name) then
							AutoBlock.predict(record)
						end
					end
				end

				local marker = record.model:FindFirstChild("M1ing")
				record.m1ing = marker
				if marker then
					AutoBlock.onMarker(record, marker)
				end
			end
		end
	end

	if #AutoBlock.list == 0 then
		return
	end

	local myLook = getSelfLook()
	local myVelocity = getSelfVelocity()
	for index = #AutoBlock.list, 1, -1 do
		if blockJudge(AutoBlock.list[index], now, myPos, myLook, myVelocity) then
			table.remove(AutoBlock.list, index)
		end
	end
end

---Let go of every swing.
function AutoBlock.reset()
	for _, item in ipairs(AutoBlock.list) do
		blockCut(item)
	end


	table.clear(AutoBlock.list)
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

local M1 = { nextAt = 0 }

---Send an M1. The game ignores one while block is up, so block is let go of first whenever the player may be holding
---it (the key is down, or this is a touch screen), and picked up again after the swing if the key is still down.
---@param hold number
---@return boolean sent False when the gap after the last M1 has not passed, or we cannot act.
local function sendM1(hold)
	local now = os.clock()
	if Boomy.dead or now < M1.nextAt or not getCommunicate() or selfDown() then
		return false
	end

	M1.nextAt = now + math.max(M1_GAP, hold + 0.02)
	local blocking = userInputService:IsKeyDown(BLOCK_KEY)
	if blocking or userInputService.TouchEnabled or Block.holding then
		-- Our own block is dropped for the swing and comes back on its own while a hold is still on.
		Block.holding = false
		Block.pausedUntil = now + hold + 0.06
		send(RELEASE)
	end

	send({ Goal = "LeftClick", Mobile = true })
	task.delay(hold, function()
		-- A click that was started is always finished, even if the script is gone by then.
		send({ Goal = "LeftClickRelease", Mobile = true })
	end)

	if blocking then
		task.delay(M1_RESUME, function()
			if not Boomy.dead and userInputService:IsKeyDown(BLOCK_KEY) and not userInputService:GetFocusedTextBox() then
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

---A shove is answered once. The track of an animation the game plays again is the same object, so it is forgotten a
---moment after it stops, and the next shove is seen as a new one.
---@param record table
---@param track AnimationTrack
local function shoveFinished(record, track)
	record.shoveDone[track] = true
	pcall(function()
		local connection
		connection = track.Stopped:Connect(function()
			connection:Disconnect()
			task.delay(0.3, function()
				record.shoveDone[track] = nil
			end)
		end)
	end)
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
		pcall(runService.UnbindFromRenderStep, runService, "BoomyFace")
		return
	end

	humanoid.AutoRotate = false
	local target = lock.root.Position
	if lock.lead and lock.lead > 0 then
		-- Aim a little ahead of a dasher, never more than a few studs.
		local ahead = lock.root.AssemblyLinearVelocity * FLAT * lock.lead
		if ahead.Magnitude > 3 then
			ahead = ahead.Unit * 3
		end

		target = target + ahead
	end

	local offset = (target - root.Position) * FLAT
	if offset.Magnitude > 0.1 then
		root.CFrame = CFrame.new(root.Position, root.Position + offset.Unit)
	end
end

---Turn to the shover (or the dasher) for the swing and keep facing it for a moment. `flag` is the setting that allows
---it, and `lead` how far ahead of a dasher to aim.
---@param record table
---@param lead number?
---@param flag string?
local function shoveTurn(record, lead, flag)
	if not Settings[flag or "shoveFace"] then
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
		Shove.face.lead = lead
		Shove.face.untilAt = now + SHOVE_FACE_HOLD
	else
		Shove.face = { root = record.root, lead = lead, untilAt = now + SHOVE_FACE_HOLD, autoRotate = humanoid.AutoRotate }
		pcall(runService.BindToRenderStep, runService, "BoomyFace", Enum.RenderPriority.Last.Value, faceApply)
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
		shoveFinished(record, best.track)
	end

	if best.marker then
		record.shoveDone[best.marker] = true
	end

	table.remove(Shove.list, table.find(Shove.list, best))
	Shove.count += 1
	Shove.lag = string.format("%d answered, last sent %d ms after seen", Shove.count, math.floor((os.clock() - best.seenAt) * 1000 + 0.5))
end

---A shove that is still going a moment after the M1 went out was not stopped (the click was dropped, or the enemy
---was not yet hittable): swing once more.
---@param now number
---@param myPos Vector3
function Shove.repeatPass(now, myPos)
	for index = #Shove.again, 1, -1 do
		local item = Shove.again[index]
		local record = item.record
		local active = (item.track and item.track.IsPlaying) or (item.marker and item.marker.Parent)
		if not active or not record.alive or not record.root.Parent or now > item.until_ then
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
	local myPos = getSelf()
	if myPos and #Shove.list > 0 then
		Shove.answer(os.clock(), myPos)
	end
end

---An enemy played an animation. A shove is queued, once, whether or not it is in range yet.
---@param record table
---@param track AnimationTrack
function Shove.onTrack(record, track)
	if not Settings.shoveM1 or not record.ready or not record.alive then
		return
	end

	local id = tonumber(string.match(track.Animation and track.Animation.AnimationId or "", "%d+"))
	if id ~= SHOVE_ID or record.shoveDone[track] or not track.IsPlaying then
		return
	end

	for _, item in ipairs(Shove.list) do
		if item.track == track then
			return
		end
	end

	local now = os.clock()
	if record.shoveAt and now - record.shoveAt < SHOVE_COOLDOWN then
		shoveFinished(record, track)
		return
	end

	table.insert(Shove.list, { record = record, track = track, seenAt = now - track.TimePosition, dueAt = now - track.TimePosition + Settings.shoveDelay / 1000 })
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

---Look for shoves nothing announced, and send the answers whose delay is up.
---@param now number
---@param myPos Vector3?
function Shove.step(now, myPos)
	faceApply()
	if not Settings.shoveM1 then
		if #Shove.list > 0 then
			table.clear(Shove.list)
		end

		return
	end

	if not myPos then
		return
	end

	-- Persistent detection: nothing depends on an event arriving. Every frame, each enemy near enough has its playing
	-- animations listed and its character searched for the shove marker, so a shove is found whether its event fired
	-- or not, and whichever of the two shows first.
	if Boomy.fresh then
		Enemies.sync(now)
		for _, record in pairs(Enemies.byModel) do
			if record.ready and record.alive and record.root.Parent and isNear(record, myPos, SHOVE_RANGE + SLACK) then
				for _, track in ipairs(playingTracks(record)) do
					Shove.onTrack(record, track)
				end

				local marker = record.model:FindFirstChild("Shove", true)
				if marker then
					Shove.onMarker(record, marker)
				end
			end
		end
	end

	Shove.answer(now, myPos)
	Shove.repeatPass(now, myPos)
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

-- Consecutive Block. A string of punches is blocked from the first frame it is aimed at us in reach, and the block is
-- let go of a moment before the string ends, so the player can M1 back in its endlag. Detection reads the enemy's playing
-- animations every frame, as the shove does, and answers on the frame the animation event fires.

---Let go of block if we are the ones holding it.
local function consecRelease(item)
	Block.cut(item, os.clock())
end

---Forget a finished string's track a moment after it stops, since the game plays the same track object again.
---@param record table
---@param track AnimationTrack
local function consecFinished(record, track)
	record.consecDone[track] = true
	pcall(function()
		local connection
		connection = track.Stopped:Connect(function()
			connection:Disconnect()
			task.delay(0.3, function()
				record.consecDone[track] = nil
			end)
		end)
	end)
end

---The string has ended (or is about to): let go of block so the player can M1 back.
---@param item table
local function consecFinish(item)
	if item.holding then
		consecRelease(item)
	end
end

---Follow a string from the moment it starts.
---@param record table
---@param track AnimationTrack
function Consec.onTrack(record, track)
	if not Settings.consecBlock or not record.ready or not record.alive or record.consecDone[track] or not track.IsPlaying then
		return
	end

	local id = tonumber(string.match(track.Animation and track.Animation.AnimationId or "", "%d+"))
	if id ~= CONSEC_ID then
		return
	end

	for _, item in ipairs(Consec.list) do
		if item.track == track then
			return
		end
	end

	consecFinished(record, track)
	local now = os.clock()
	local speed = track.Speed > 0 and track.Speed or 1
	local length = track.Length > 0 and track.Length or CONSEC_FALLBACK
	local began = now - track.TimePosition / speed
	table.insert(Consec.list, { record = record, track = track, holding = false, endsAt = began + length / speed })
	local myPos = getSelf()
	if myPos then
		Consec.step(now, myPos)
	end
end

---Block the strings that are aimed at us in reach, and finish the ones that are over.
---@param now number
---@param myPos Vector3?
function Consec.step(now, myPos)
	if not Settings.consecBlock then
		if #Consec.list > 0 then
			Consec.reset()
		end

		return
	end

	if not myPos then
		return
	end

	if Boomy.fresh then
		Enemies.sync(now)
		for _, record in pairs(Enemies.byModel) do
			if record.ready and record.alive and record.root.Parent and isNear(record, myPos, CONSEC_RANGE + SLACK) then
				for _, track in ipairs(playingTracks(record)) do
					Consec.onTrack(record, track)
				end
			end
		end
	end

	for index = #Consec.list, 1, -1 do
		local item = Consec.list[index]
		local record, track = item.record, item.track
		local over = not track.IsPlaying or now >= item.endsAt - Settings.consecLead / 1000
		local dead = not record.alive or not record.root.Parent or selfDown()
		if dead then
			if item.holding then
				consecRelease(item)
			end

			table.remove(Consec.list, index)
		elseif over then
			consecFinish(item)
			table.remove(Consec.list, index)
		elseif not item.holding then
			-- Blocks once the string is aimed at us in reach, and keeps it up until it ends.
			local distance, toMe = shoveDistance(record, myPos)
			local aimed = distance <= SHOVE_CLOSE or toMe.Magnitude < 0.01 or (record.root.CFrame.LookVector * FLAT).Unit:Dot(toMe.Unit) >= SHOVE_AIM
			if distance <= CONSEC_RANGE and aimed and answerable(record) and not (isrbxactive and not isrbxactive()) then
				item.holding = true
				Consec.count += 1
				Block.hold(item, math.huge, now)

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

---Start the combat code: the fighters, the two passes of every frame, and a clean slate for every new character.
local function startCombat()
	Enemies.start()

	-- A new character starts with nothing held.
	connect(localPlayer.CharacterRemoving, function()
		AutoBlock.reset()
		Shove.reset()
		Consec.reset()
		Block.reset(false)
	end)

	-- One pass of Auto Block. The pass before physics reads the animations and markers (and so sees a swing a frame
	-- sooner); the pass after it only judges what is already followed.
	local function frameStep(fresh)
		local now = os.clock()
		Boomy.fresh = fresh
		if fresh then
			Boomy.pass = (Boomy.pass or 0) + 1
		end

		guard("autoblock", AutoBlock.step, now, getSelf())
		guard("shove", Shove.step, now, getSelf())
		guard("consec", Consec.step, now, getSelf())
		guard("block", Block.update, now)
	end

	connect(runService.PreSimulation, function()
		frameStep(true)
	end)
	connect(runService.Heartbeat, function()
		frameStep(false)
	end)
end

---Let go of every swing and of block, and stop following the fighters. Run when Boomy is removed.
local function stopCombat()
	Boomy.dead = true
	Boomy.held = false
	AutoBlock.reset()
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
		Boomy.detach()
		return
	end

	if processed then
		return
	end

	if input.UserInputType == Enum.UserInputType.Keyboard then
		if input.KeyCode.Name == Settings.menuKey then
			Gui.setOpen(not Gui.window.Visible)
		elseif input.KeyCode.Name == Settings.blockKey then
			if Settings.blockMode == "Hold" then
				Boomy.held = true
			else
				Gui.set("autoBlock", not Settings.autoBlock)
				Notify.show("Auto block " .. (Settings.autoBlock and "on" or "off"))
			end
		end

		Macros.onKey(input.KeyCode.Name, true)
	end
end

---A key or button ended.
---@param input InputObject
local function onInputEnded(input)
	if Gui.dragging and input.UserInputType == Enum.UserInputType.MouseButton1 then
		Gui.dragging = nil
	end

	if input.UserInputType == Enum.UserInputType.Keyboard then
		if input.KeyCode.Name == Settings.blockKey then
			Boomy.held = false
		end

		Macros.onKey(input.KeyCode.Name, false)
	end
end

-- Main.

---Stop everything and clean up.
function Boomy.detach()
	-- Everything combat holds is let go of before the maid takes the connections away.
	stopCombat()
	if boomyMaid then
		boomyMaid:clean()
	end

	shared.Boomy = nil
end

---Start every system.
local function initializeScript()
	boomyMaid = Maid.new()
	Config.load()
	Macros.load()
	Gui.applyTheme()
	Gui.build()
	startCombat()

	boomyMaid:add(userInputService.InputBegan:Connect(onInputBegan))
	boomyMaid:add(userInputService.InputEnded:Connect(onInputEnded))

	Notify.show("Boomy loaded  ·  " .. Settings.menuKey .. " to hide")
end

---@param error string
local function onInitializeError(error)
	warn("Failed to initialize.")
	warn(error)
	warn(debug.traceback())
	Boomy.detach()
end

backgroundData = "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"

shared.Boomy = Boomy
xpcall(initializeScript, onInitializeError)
