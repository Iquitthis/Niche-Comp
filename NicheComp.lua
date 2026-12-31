-- Check for table that is shared between executions.
if not shared then
	return warn("No shared, no script.")
end

-- Module table.
local Kami = {}

-- Services.
local playersService = game:GetService("Players")
local runService = game:GetService("RunService")
local userInputService = game:GetService("UserInputService")
local httpService = game:GetService("HttpService")
local tweenService = game:GetService("TweenService")
local coreGuiService = game:GetService("CoreGui")

-- Constants.
local CONFIG_FOLDER = "Kami"
local CONFIG_PATH = "Kami/config.json"
local BLOCK_KEYCODE = 0x46
local LEARN_ROWS = 9
local FLICK_BIND = "KamiFlick"

local COLORS = {
	window = Color3.fromRGB(20, 20, 24),
	sidebar = Color3.fromRGB(26, 26, 31),
	panel = Color3.fromRGB(32, 32, 38),
	accent = Color3.fromRGB(122, 92, 255),
	off = Color3.fromRGB(58, 58, 68),
	text = Color3.fromRGB(235, 235, 240),
	muted = Color3.fromRGB(140, 140, 152),
	m1 = Color3.fromRGB(70, 150, 255),
	uppercut = Color3.fromRGB(255, 150, 70),
}

-- Settings.
local settings = {
	autoBlock = true,
	blockM1 = true,
	blockUppercutM1 = true,
	range = 14,
	facingCheck = true,
	reactionDelay = 0,
	holdTime = 0.3,
	flick = true,
	flickStrength = 0.6,
	flickDuration = 0.12,
	learn = false,
	autoBlockKey = "V",
	menuKey = "RightShift",
	m1Animations = {},
	uppercutAnimations = {},
}

-- State.
local localPlayer = playersService.LocalPlayer
local state = {
	blocking = false,
	blockUntil = 0,
	capturing = nil,
	renderers = {},
	watchers = {},
	learnRows = {},
	learnOrder = {},
	learnCounter = 0,
	connections = {},
	gui = nil,
	status = nil,
}

---Persist settings to disk.
local function saveSettings()
	pcall(function()
		if not isfolder(CONFIG_FOLDER) then
			makefolder(CONFIG_FOLDER)
		end

		writefile(CONFIG_PATH, httpService:JSONEncode(settings))
	end)
end

---Load settings from disk and merge into defaults.
local function loadSettings()
	local success, decoded = pcall(function()
		if not isfile(CONFIG_PATH) then
			return nil
		end

		return httpService:JSONDecode(readfile(CONFIG_PATH))
	end)

	if not success or type(decoded) ~= "table" then
		return
	end

	for key, value in pairs(decoded) do
		if type(settings[key]) == type(value) then
			settings[key] = value
		end
	end

	settings.learn = false
end

---Resolve a key name from settings into a KeyCode.
---@param name string
---@return EnumItem?
local function resolveKey(name)
	return Enum.KeyCode[name]
end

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

---Update the status label in the title bar.
local function refreshStatus()
	if not state.status then
		return
	end

	state.status.Text = settings.autoBlock and "AUTO BLOCK  ON" or "AUTO BLOCK  OFF"
	state.status.TextColor3 = settings.autoBlock and COLORS.accent or COLORS.muted
end

---Hold the block key for the given duration, extending an active hold.
---@param duration number
local function block(duration)
	local releaseAt = os.clock() + duration
	if releaseAt > state.blockUntil then
		state.blockUntil = releaseAt
	end

	if state.blocking then
		return
	end

	state.blocking = true
	keypress(BLOCK_KEYCODE)

	task.spawn(function()
		while os.clock() < state.blockUntil do
			task.wait()
		end

		keyrelease(BLOCK_KEYCODE)
		state.blocking = false
	end)
end

---Pull the camera toward the attacker for a short window.
---@param targetRoot BasePart
local function flickTo(targetRoot)
	runService:UnbindFromRenderStep(FLICK_BIND)

	local endsAt = os.clock() + settings.flickDuration

	runService:BindToRenderStep(FLICK_BIND, Enum.RenderPriority.Camera.Value + 1, function()
		local camera = workspace.CurrentCamera
		if os.clock() >= endsAt or not camera or not targetRoot.Parent then
			runService:UnbindFromRenderStep(FLICK_BIND)
			return
		end

		local goal = CFrame.lookAt(camera.CFrame.Position, targetRoot.Position)
		camera.CFrame = camera.CFrame:Lerp(goal, settings.flickStrength)
	end)
end

---Check whether an attacker is close enough and facing us.
---@param attacker Player
---@return BasePart?
local function getThreatRoot(attacker)
	local myCharacter = localPlayer.Character
	local myRoot = myCharacter and myCharacter:FindFirstChild("HumanoidRootPart")
	local theirCharacter = attacker.Character
	local theirRoot = theirCharacter and theirCharacter:FindFirstChild("HumanoidRootPart")
	if not (myRoot and theirRoot) then
		return nil
	end

	local offset = myRoot.Position - theirRoot.Position
	if offset.Magnitude > settings.range then
		return nil
	end

	if settings.facingCheck and offset.Magnitude > 0.01 then
		if theirRoot.CFrame.LookVector:Dot(offset.Unit) < 0.25 then
			return nil
		end
	end

	return theirRoot
end

local pushLearn

---Handle an animation started by another player.
---@param attacker Player
---@param track AnimationTrack
local function onAnimationPlayed(attacker, track)
	local id = getAnimationId(track)
	if not id then
		return
	end

	if settings.learn then
		pushLearn(attacker.Name, id, track.Name)
	end

	if not settings.autoBlock then
		return
	end

	local isM1 = settings.blockM1 and settings.m1Animations[id]
	local isUppercutM1 = settings.blockUppercutM1 and settings.uppercutAnimations[id]
	if not (isM1 or isUppercutM1) then
		return
	end

	local function react()
		local threatRoot = getThreatRoot(attacker)
		if not threatRoot then
			return
		end

		block(settings.holdTime)

		if settings.flick then
			flickTo(threatRoot)
		end
	end

	if settings.reactionDelay > 0 then
		task.delay(settings.reactionDelay / 1000, react)
		return
	end

	react()
end

---Watch a character's animator for attack animations.
---@param player Player
---@param character Model
local function watchCharacter(player, character)
	local humanoid = character:WaitForChild("Humanoid", 10)
	if not humanoid then
		return
	end

	local animator = humanoid:WaitForChild("Animator", 10)
	if not animator then
		return
	end

	if state.watchers[player] then
		state.watchers[player]:Disconnect()
	end

	state.watchers[player] = animator.AnimationPlayed:Connect(function(track)
		onAnimationPlayed(player, track)
	end)
end

---Start watching a player across respawns.
---@param player Player
local function watchPlayer(player)
	if player == localPlayer then
		return
	end

	table.insert(state.connections, player.CharacterAdded:Connect(function(character)
		task.spawn(watchCharacter, player, character)
	end))

	if player.Character then
		task.spawn(watchCharacter, player, player.Character)
	end
end

-- GUI helpers.

---Create an instance with properties.
---@param className string
---@param properties table
---@param parent Instance?
---@return Instance
local function create(className, properties, parent)
	local instance = Instance.new(className)
	for key, value in pairs(properties) do
		instance[key] = value
	end

	instance.Parent = parent
	return instance
end

---Round a frame's corners.
local function corner(instance, radius)
	create("UICorner", { CornerRadius = UDim.new(0, radius) }, instance)
end

---Create a labelled row inside a page.
local function createRow(page, text, height)
	local row = create("Frame", {
		Size = UDim2.new(1, -8, 0, height or 38),
		BackgroundColor3 = COLORS.panel,
		BorderSizePixel = 0,
	}, page)
	corner(row, 6)

	create("TextLabel", {
		Size = UDim2.new(1, -80, 0, 38),
		Position = UDim2.fromOffset(12, 0),
		BackgroundTransparency = 1,
		Text = text,
		TextColor3 = COLORS.text,
		TextXAlignment = Enum.TextXAlignment.Left,
		Font = Enum.Font.GothamMedium,
		TextSize = 13,
	}, row)

	return row
end

---Add a switch row bound to a boolean setting.
local function addToggle(page, text, key, onChange)
	local row = createRow(page, text)
	local button = create("TextButton", {
		Size = UDim2.fromOffset(40, 20),
		Position = UDim2.new(1, -52, 0, 9),
		Text = "",
		AutoButtonColor = false,
		BorderSizePixel = 0,
	}, row)
	corner(button, 10)

	local knob = create("Frame", {
		Size = UDim2.fromOffset(16, 16),
		BackgroundColor3 = COLORS.text,
		BorderSizePixel = 0,
	}, button)
	corner(knob, 8)

	local function render()
		local enabled = settings[key]
		button.BackgroundColor3 = enabled and COLORS.accent or COLORS.off
		knob.Position = enabled and UDim2.fromOffset(22, 2) or UDim2.fromOffset(2, 2)
	end

	button.MouseButton1Click:Connect(function()
		settings[key] = not settings[key]
		render()
		saveSettings()
		refreshStatus()

		if onChange then
			onChange()
		end
	end)

	state.renderers[key] = render
	render()
end

---Add a slider row bound to a numeric setting.
local function addSlider(page, text, key, minimum, maximum, step, suffix)
	local row = createRow(page, text, 52)

	local valueLabel = create("TextLabel", {
		Size = UDim2.fromOffset(70, 38),
		Position = UDim2.new(1, -82, 0, 0),
		BackgroundTransparency = 1,
		TextColor3 = COLORS.muted,
		TextXAlignment = Enum.TextXAlignment.Right,
		Font = Enum.Font.Gotham,
		TextSize = 12,
	}, row)

	local track = create("Frame", {
		Size = UDim2.new(1, -24, 0, 4),
		Position = UDim2.new(0, 12, 1, -14),
		BackgroundColor3 = COLORS.off,
		BorderSizePixel = 0,
	}, row)
	corner(track, 2)

	local fill = create("Frame", {
		Size = UDim2.fromScale(0, 1),
		BackgroundColor3 = COLORS.accent,
		BorderSizePixel = 0,
	}, track)
	corner(fill, 2)

	local hitbox = create("TextButton", {
		Size = UDim2.new(1, 0, 0, 24),
		Position = UDim2.new(0, 0, 1, -24),
		BackgroundTransparency = 1,
		Text = "",
	}, row)

	local function render()
		local alpha = (settings[key] - minimum) / (maximum - minimum)
		fill.Size = UDim2.fromScale(math.clamp(alpha, 0, 1), 1)
		valueLabel.Text = tostring(settings[key]) .. suffix
	end

	local function setFromX(x)
		local alpha = math.clamp((x - track.AbsolutePosition.X) / track.AbsoluteSize.X, 0, 1)
		local value = minimum + (maximum - minimum) * alpha
		value = math.floor(value / step + 0.5) * step
		settings[key] = tonumber(string.format("%.3f", value))
		render()
	end

	local dragging = false

	table.insert(state.connections, hitbox.InputBegan:Connect(function(input)
		if input.UserInputType ~= Enum.UserInputType.MouseButton1 then
			return
		end

		dragging = true
		setFromX(input.Position.X)
	end))

	table.insert(state.connections, userInputService.InputChanged:Connect(function(input)
		if dragging and input.UserInputType == Enum.UserInputType.MouseMovement then
			setFromX(input.Position.X)
		end
	end))

	table.insert(state.connections, userInputService.InputEnded:Connect(function(input)
		if dragging and input.UserInputType == Enum.UserInputType.MouseButton1 then
			dragging = false
			saveSettings()
		end
	end))

	render()
end

---Add a keybind row bound to a key-name setting.
local function addKeybind(page, text, key, onChange)
	local row = createRow(page, text)
	local button = create("TextButton", {
		Size = UDim2.fromOffset(90, 24),
		Position = UDim2.new(1, -102, 0, 7),
		BackgroundColor3 = COLORS.off,
		BorderSizePixel = 0,
		TextColor3 = COLORS.text,
		Font = Enum.Font.GothamMedium,
		TextSize = 12,
	}, row)
	corner(button, 5)

	local function render()
		button.Text = settings[key]
	end

	button.MouseButton1Click:Connect(function()
		button.Text = "..."
		state.capturing = { key = key, render = render, onChange = onChange }
	end)

	render()
end

---Add a section header.
local function addHeader(page, text)
	create("TextLabel", {
		Size = UDim2.new(1, -8, 0, 22),
		BackgroundTransparency = 1,
		Text = text,
		TextColor3 = COLORS.muted,
		TextXAlignment = Enum.TextXAlignment.Left,
		Font = Enum.Font.GothamBold,
		TextSize = 11,
	}, page)
end

---Create a scrolling page.
local function createPage(parent)
	local page = create("ScrollingFrame", {
		Size = UDim2.new(1, -170, 1, -50),
		Position = UDim2.fromOffset(160, 44),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ScrollBarThickness = 3,
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		CanvasSize = UDim2.new(),
		Visible = false,
	}, parent)

	create("UIListLayout", { Padding = UDim.new(0, 6), SortOrder = Enum.SortOrder.LayoutOrder }, page)
	return page
end

---Style a learn row according to its assignment.
local function renderLearnRow(entry)
	local id = entry.id
	local tag = ""
	local color = COLORS.panel

	if settings.m1Animations[id] then
		tag = "[M1]  "
		color = COLORS.m1
	elseif settings.uppercutAnimations[id] then
		tag = "[M1 UPPERCUT]  "
		color = COLORS.uppercut
	end

	entry.button.Text = tag .. id .. "  |  " .. entry.trackName .. "  |  " .. entry.attackerName
	entry.button.BackgroundColor3 = color
end

---Log an animation into the learn list.
---@param attackerName string
---@param id string
---@param trackName string
pushLearn = function(attackerName, id, trackName)
	if not state.learnList then
		return
	end

	local existing = state.learnRows[id]
	if existing then
		existing.attackerName = attackerName
		renderLearnRow(existing)
		return
	end

	state.learnCounter -= 1

	local button = create("TextButton", {
		Size = UDim2.new(1, -8, 0, 28),
		LayoutOrder = state.learnCounter,
		BackgroundColor3 = COLORS.panel,
		BorderSizePixel = 0,
		TextColor3 = COLORS.text,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextTruncate = Enum.TextTruncate.AtEnd,
		Font = Enum.Font.Gotham,
		TextSize = 12,
	}, state.learnList)
	corner(button, 6)
	create("UIPadding", { PaddingLeft = UDim.new(0, 10) }, button)

	local entry = { id = id, trackName = trackName, attackerName = attackerName, button = button }
	state.learnRows[id] = entry
	table.insert(state.learnOrder, 1, id)

	button.MouseButton1Click:Connect(function()
		settings.uppercutAnimations[id] = nil
		settings.m1Animations[id] = not settings.m1Animations[id] or nil
		renderLearnRow(entry)
		saveSettings()
	end)

	button.MouseButton2Click:Connect(function()
		settings.m1Animations[id] = nil
		settings.uppercutAnimations[id] = not settings.uppercutAnimations[id] or nil
		renderLearnRow(entry)
		saveSettings()
	end)

	renderLearnRow(entry)

	if #state.learnOrder > LEARN_ROWS then
		local oldestId = table.remove(state.learnOrder)
		state.learnRows[oldestId].button:Destroy()
		state.learnRows[oldestId] = nil
	end
end

---Build the application window.
local function buildGui()
	local guiParent = gethui and gethui() or coreGuiService

	local screenGui = create("ScreenGui", {
		Name = "Kami",
		ResetOnSpawn = false,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
	}, guiParent)
	state.gui = screenGui

	local window = create("Frame", {
		Size = UDim2.fromOffset(580, 380),
		Position = UDim2.new(0.5, -290, 0.5, -190),
		BackgroundColor3 = COLORS.window,
		BorderSizePixel = 0,
		ClipsDescendants = true,
	}, screenGui)
	corner(window, 10)
	create("UIStroke", { Color = Color3.fromRGB(48, 48, 58), Thickness = 1 }, window)

	local titleBar = create("Frame", {
		Size = UDim2.new(1, 0, 0, 40),
		BackgroundColor3 = COLORS.sidebar,
		BorderSizePixel = 0,
	}, window)
	corner(titleBar, 10)

	-- Hides the rounded bottom corners of the title bar.
	create("Frame", {
		Size = UDim2.new(1, 0, 0, 10),
		Position = UDim2.new(0, 0, 1, -10),
		BackgroundColor3 = COLORS.sidebar,
		BorderSizePixel = 0,
	}, titleBar)

	create("Frame", {
		Size = UDim2.fromOffset(8, 8),
		Position = UDim2.fromOffset(14, 16),
		BackgroundColor3 = COLORS.accent,
		BorderSizePixel = 0,
	}, titleBar)

	create("TextLabel", {
		Size = UDim2.fromOffset(120, 40),
		Position = UDim2.fromOffset(30, 0),
		BackgroundTransparency = 1,
		Text = "KAMI",
		TextColor3 = COLORS.text,
		TextXAlignment = Enum.TextXAlignment.Left,
		Font = Enum.Font.GothamBlack,
		TextSize = 16,
	}, titleBar)

	state.status = create("TextLabel", {
		Size = UDim2.fromOffset(200, 40),
		Position = UDim2.new(1, -290, 0, 0),
		BackgroundTransparency = 1,
		TextXAlignment = Enum.TextXAlignment.Right,
		Font = Enum.Font.GothamBold,
		TextSize = 11,
	}, titleBar)
	refreshStatus()

	---Create a title bar window control.
	local function createControl(text, offset, hoverColor)
		local control = create("TextButton", {
			Size = UDim2.fromOffset(28, 24),
			Position = UDim2.new(1, offset, 0, 8),
			BackgroundColor3 = COLORS.sidebar,
			BorderSizePixel = 0,
			Text = text,
			TextColor3 = COLORS.muted,
			Font = Enum.Font.GothamBold,
			TextSize = 14,
			AutoButtonColor = false,
		}, titleBar)
		corner(control, 5)

		control.MouseEnter:Connect(function()
			tweenService:Create(control, TweenInfo.new(0.12), { BackgroundColor3 = hoverColor, TextColor3 = COLORS.text }):Play()
		end)

		control.MouseLeave:Connect(function()
			tweenService:Create(control, TweenInfo.new(0.12), { BackgroundColor3 = COLORS.sidebar, TextColor3 = COLORS.muted }):Play()
		end)

		return control
	end

	local minimizeButton = createControl("–", -66, COLORS.panel)
	local closeButton = createControl("×", -34, Color3.fromRGB(200, 60, 70))

	closeButton.MouseButton1Click:Connect(function()
		Kami.detach()
	end)

	create("TextLabel", {
		Size = UDim2.fromOffset(140, 18),
		Position = UDim2.new(0, 10, 1, -24),
		BackgroundTransparency = 1,
		Text = "Kami  v0.2",
		TextColor3 = COLORS.muted,
		TextXAlignment = Enum.TextXAlignment.Center,
		Font = Enum.Font.Gotham,
		TextSize = 11,
	}, window)

	local sidebar = create("Frame", {
		Size = UDim2.new(0, 140, 1, -50),
		Position = UDim2.fromOffset(10, 44),
		BackgroundColor3 = COLORS.sidebar,
		BorderSizePixel = 0,
	}, window)
	corner(sidebar, 8)
	create("UIListLayout", { Padding = UDim.new(0, 4) }, sidebar)
	create("UIPadding", { PaddingTop = UDim.new(0, 6), PaddingLeft = UDim.new(0, 6), PaddingRight = UDim.new(0, 6) }, sidebar)

	local pages, tabButtons, tabBars = {}, {}, {}
	local currentTab = nil

	local function selectTab(name)
		currentTab = name

		for pageName, page in pairs(pages) do
			local active = pageName == name
			local button = tabButtons[pageName]

			tabBars[pageName].Visible = active
			tweenService:Create(button, TweenInfo.new(0.15), {
				BackgroundColor3 = active and COLORS.panel or COLORS.sidebar,
				TextColor3 = active and COLORS.text or COLORS.muted,
			}):Play()

			if active and not state.minimized then
				page.Position = UDim2.fromOffset(172, 44)
				page.Visible = true
				tweenService:Create(page, TweenInfo.new(0.18, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
					Position = UDim2.fromOffset(160, 44),
				}):Play()
			else
				page.Visible = false
			end
		end
	end

	minimizeButton.MouseButton1Click:Connect(function()
		state.minimized = not state.minimized

		if state.minimized then
			sidebar.Visible = false
			for _, page in pairs(pages) do
				page.Visible = false
			end

			tweenService:Create(window, TweenInfo.new(0.2, Enum.EasingStyle.Quad), { Size = UDim2.fromOffset(580, 40) }):Play()
			return
		end

		tweenService:Create(window, TweenInfo.new(0.2, Enum.EasingStyle.Quad), { Size = UDim2.fromOffset(580, 380) }):Play()
		task.delay(0.15, function()
			sidebar.Visible = true
			selectTab(currentTab)
		end)
	end)

	local function addTab(name)
		local page = createPage(window)
		pages[name] = page

		local button = create("TextButton", {
			Size = UDim2.new(1, 0, 0, 32),
			BackgroundColor3 = COLORS.sidebar,
			BorderSizePixel = 0,
			Text = "   " .. name,
			TextColor3 = COLORS.muted,
			TextXAlignment = Enum.TextXAlignment.Left,
			Font = Enum.Font.GothamMedium,
			TextSize = 13,
			AutoButtonColor = false,
		}, sidebar)
		corner(button, 6)
		tabButtons[name] = button

		local bar = create("Frame", {
			Size = UDim2.fromOffset(3, 16),
			Position = UDim2.fromOffset(0, 8),
			BackgroundColor3 = COLORS.accent,
			BorderSizePixel = 0,
			Visible = false,
		}, button)
		corner(bar, 2)
		tabBars[name] = bar

		button.MouseEnter:Connect(function()
			if currentTab ~= name then
				tweenService:Create(button, TweenInfo.new(0.12), { BackgroundColor3 = COLORS.panel }):Play()
			end
		end)

		button.MouseLeave:Connect(function()
			if currentTab ~= name then
				tweenService:Create(button, TweenInfo.new(0.12), { BackgroundColor3 = COLORS.sidebar }):Play()
			end
		end)

		button.MouseButton1Click:Connect(function()
			selectTab(name)
		end)

		return page
	end

	local combat = addTab("Combat")
	addHeader(combat, "AUTO BLOCK")
	addToggle(combat, "Auto Block", "autoBlock")
	addToggle(combat, "Block M1", "blockM1")
	addToggle(combat, "Block M1 Uppercut", "blockUppercutM1")
	addKeybind(combat, "Auto Block Keybind", "autoBlockKey")
	addHeader(combat, "CAMERA MACRO")
	addToggle(combat, "Flick To Attacker On Block", "flick")
	addSlider(combat, "Flick Strength", "flickStrength", 0.1, 1, 0.05, "")
	addSlider(combat, "Flick Duration", "flickDuration", 0.04, 0.4, 0.01, "s")

	local tuning = addTab("Tuning")
	addHeader(tuning, "DETECTION")
	addSlider(tuning, "Range", "range", 4, 30, 1, " studs")
	addToggle(tuning, "Require Attacker Facing You", "facingCheck")
	addHeader(tuning, "TIMING")
	addSlider(tuning, "Reaction Delay", "reactionDelay", 0, 200, 5, "ms")
	addSlider(tuning, "Block Hold Time", "holdTime", 0.1, 1, 0.05, "s")

	local learn = addTab("Learn")
	addHeader(learn, "Left click = M1  |  Right click = M1 Uppercut  |  Click again to clear")
	addToggle(learn, "Learn Mode", "learn")
	state.learnList = create("Frame", {
		Size = UDim2.new(1, -8, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = 1,
	}, learn)
	create("UIListLayout", { Padding = UDim.new(0, 4), SortOrder = Enum.SortOrder.LayoutOrder }, state.learnList)

	local interface = addTab("Interface")
	addHeader(interface, "MENU")
	addKeybind(interface, "Toggle Menu Keybind", "menuKey")

	selectTab("Combat")

	local dragStart, startPosition
	table.insert(state.connections, titleBar.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 then
			dragStart = input.Position
			startPosition = window.Position
		end
	end))

	table.insert(state.connections, userInputService.InputChanged:Connect(function(input)
		if dragStart and input.UserInputType == Enum.UserInputType.MouseMovement then
			local delta = input.Position - dragStart
			window.Position = UDim2.new(
				startPosition.X.Scale,
				startPosition.X.Offset + delta.X,
				startPosition.Y.Scale,
				startPosition.Y.Offset + delta.Y
			)
		end
	end))

	table.insert(state.connections, userInputService.InputEnded:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 then
			dragStart = nil
		end
	end))

	state.window = window
end

---Handle global hotkeys and keybind capture.
---@param input InputObject
---@param processed boolean
local function onInputBegan(input, processed)
	if input.UserInputType ~= Enum.UserInputType.Keyboard then
		return
	end

	if state.capturing then
		local capture = state.capturing
		state.capturing = nil

		if input.KeyCode ~= Enum.KeyCode.Escape then
			settings[capture.key] = input.KeyCode.Name
			saveSettings()
		end

		capture.render()
		return
	end

	if processed then
		return
	end

	if input.KeyCode == resolveKey(settings.autoBlockKey) then
		settings.autoBlock = not settings.autoBlock
		if state.renderers.autoBlock then
			state.renderers.autoBlock()
		end

		refreshStatus()
		saveSettings()
		return
	end

	if input.KeyCode == resolveKey(settings.menuKey) and state.window then
		state.window.Visible = not state.window.Visible
	end
end

---Tear everything down.
function Kami.detach()
	runService:UnbindFromRenderStep(FLICK_BIND)

	if state.blocking then
		keyrelease(BLOCK_KEYCODE)
		state.blocking = false
	end

	for _, connection in ipairs(state.connections) do
		connection:Disconnect()
	end

	for _, connection in pairs(state.watchers) do
		connection:Disconnect()
	end

	if state.gui then
		state.gui:Destroy()
	end

	shared.Kami = nil
end

---Initialize the script.
function Kami.init()
	loadSettings()
	buildGui()

	for _, player in ipairs(playersService:GetPlayers()) do
		watchPlayer(player)
	end

	table.insert(state.connections, playersService.PlayerAdded:Connect(watchPlayer))
	table.insert(state.connections, playersService.PlayerRemoving:Connect(function(player)
		if state.watchers[player] then
			state.watchers[player]:Disconnect()
			state.watchers[player] = nil
		end
	end))
	table.insert(state.connections, userInputService.InputBegan:Connect(onInputBegan))
end

---@param error string
local function onInitializeError(error)
	warn("Kami failed to initialize.")
	warn(error)
	warn(debug.traceback())
	Kami.detach()
end

-- Singleton.
if shared.Kami then
	shared.Kami.detach()
end

shared.Kami = Kami

xpcall(Kami.init, onInitializeError)
