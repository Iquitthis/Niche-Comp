-- Niche Comp: Side Dash M1, Shove M1, Consecutive Block and Auto Block (M1 swings and M1 uppercuts), plus the backdash-cancel macros.

if not shared then
	return warn("No shared, no script.")
end

if shared.NicheComp then
	pcall(shared.NicheComp.detach)
end

local NicheComp = { connections = {}, pages = {}, tabs = {}, painters = {}, dead = false, held = {} }

-- Constants.
local WINDOW = Vector2.new(520, 330)
local FOLDER = "NicheComp"
local LOGO_FILE = FOLDER .. "/logo.jpg"
local POPPINS = "rbxasset://fonts/families/Poppins.json"
local COLORS = {
	window = Color3.fromRGB(14, 14, 16),
	sidebar = Color3.fromRGB(10, 10, 12),
	card = Color3.fromRGB(21, 21, 24),
	active = Color3.fromRGB(34, 34, 38),
	stroke = Color3.fromRGB(50, 50, 56),
	accent = Color3.fromRGB(196, 48, 60),
	text = Color3.fromRGB(226, 226, 226),
	dim = Color3.fromRGB(128, 128, 128),
	on = Color3.fromRGB(94, 203, 119),
}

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
-- Shove M1: the shove animation, how much the enemy must face us (the cosine of the angle) and how near it may be to
-- not need to, how long before the same enemy is answered again, how long a shove stays worth answering (a late M1 is
-- only a wasted swing), how far ahead an enemy is judged, and how long the click is held. M1: the gap between two M1s,
-- how long a click is held, and how long block waits to come back after an M1. Consecutive Block: the string's
-- animation, how far away it is blocked, and how long a string lasts when its track does not say.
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
-- Side Dash M1: the two animations of a side dash; how old a dash may be when it is first seen and still be answered, and
-- how long it stays worth answering (a late M1 is only a wasted swing); how long before the same enemy is answered
-- again; how far ahead an enemy is judged; how much a far dash must face us (the cosine of the angle) and how fast it
-- may already be running off; how far ahead of a dasher we aim; and how long the click is held.
local SIDE_IDS = { [10480793962] = true, [10480796021] = true }
local SIDE_WINDOW = 0.2
local SIDE_LIFE = 0.4
local SIDE_COOLDOWN = 0.3
local SIDE_LOOKAHEAD = 0.1
local SIDE_AIM = 0.2
local SIDE_AWAY = 8
local SIDE_FACE_LEAD = 0.06
local SIDE_HOLD = 0.04
local M1_GAP = 0.12
local M1_RESUME = 0.26
local CONSEC_ID = 10466974800
local CONSEC_RANGE = 8.382
local CONSEC_FALLBACK = 1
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
local LOOKAHEAD = 0.2
local MIN_HOLD = 0.1
local MOVING = 6
local FRONT_MOVING = -0.5
local AIM_MOVING = math.rad(12)

-- Services.
local userInputService = game:GetService("UserInputService")
local runService = game:GetService("RunService")
local coreGui = game:GetService("CoreGui")
local playersService = game:GetService("Players")
local httpService = game:GetService("HttpService")
local statsService = game:GetService("Stats")

-- State.
local settings = {
	shoveM1 = false,
	keyShove = "None",
	holdShove = false,
	shoveDelay = 0,
	shoveFace = true,
	sideM1 = false,
	keySide = "None",
	holdSide = false,
	sideFace = true,
	sideClose = true,
	closeRange = 15,
	closeDelay = 0,
	sideFar = true,
	farRange = 40,
	farDelay = 0,
	consecBlock = false,
	keyConsec = "None",
	holdConsec = false,
	consecLead = 50,
	autoBlock = false,
	keyBlock = "None",
	holdMode = false,
	blockRange = 12,
	blockTail = 40,
	keyMenu = "B",
	keyCombo2 = "None",
	keyCombo3 = "None",
}
local localPlayer = playersService.LocalPlayer
local capture = nil

-- The features of the Combat tab: the setting that switches each on, its key, and the setting that makes the key a hold.
-- In Hold mode the checkbox is the master switch and the feature runs only while its key is down.
local FEATURES = {
	{ flag = "shoveM1", name = "Shove M1", short = "Shove", key = "keyShove", hold = "holdShove" },
	{ flag = "consecBlock", name = "Consecutive Block", short = "Consec", key = "keyConsec", hold = "holdConsec" },
	{ flag = "autoBlock", name = "Auto Block", short = "Block", key = "keyBlock", hold = "holdMode" },
	{ flag = "sideM1", name = "Side Dash M1", short = "Side", key = "keySide", hold = "holdSide" },
}
local HOLD_OF = {}
for _, feature in ipairs(FEATURES) do
	HOLD_OF[feature.flag] = feature.hold
end

---Whether a feature is running right now: switched on, and in Hold mode only while its key is down.
---@param flag string
---@return boolean
local function active(flag)
	if not settings[flag] then
		return false
	end

	return not settings[HOLD_OF[flag]] or NicheComp.held[flag] == true
end

---@param signal RBXScriptSignal
---@param callback function
---@return RBXScriptConnection
local function connect(signal, callback)
	local connection = signal:Connect(callback)
	table.insert(NicheComp.connections, connection)
	return connection
end

-- Saved settings.
local CONFIG_FILE = FOLDER .. "/config.json"

-- What a value is checked against when it is loaded: the defaults give each setting its type, and these give numbers
-- their range and step.
local DEFAULTS = {}
for key, value in pairs(settings) do
	DEFAULTS[key] = value
end

local RANGES = { shoveDelay = { 0, 150 }, consecLead = { 0, 200 }, blockRange = { 5, 30 }, blockTail = { 0, 150 }, closeRange = { 3, 30 }, closeDelay = { 0, 300 }, farRange = { 10, 80 }, farDelay = { 0, 300 } }
local STEPS = { shoveDelay = 5, consecLead = 5, blockRange = 1, blockTail = 5, closeRange = 1, closeDelay = 5, farRange = 1, farDelay = 5 }
local KEY_SETTINGS = { "keyShove", "keyConsec", "keyBlock", "keySide", "keyMenu", "keyCombo2", "keyCombo3" }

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

---Whether a loaded value is acceptable for a setting: the right type, a real key where a key is expected, a number in
---range and on the slider's step.
---@param key string
---@param value any
---@return boolean
local function fits(key, value)
	local default = DEFAULTS[key]
	if type(value) ~= type(default) then
		return false
	end

	if type(value) == "number" then
		local range = RANGES[key]
		if value ~= value or value == math.huge or value == -math.huge then
			return false
		end

		if range then
			if value < range[1] or value > range[2] then
				return false
			end

			local steps = (value - range[1]) / (STEPS[key] or 1)
			return math.abs(steps - math.floor(steps + 0.5)) < 1e-6
		end
	end

	if type(value) == "string" and string.sub(key, 1, 3) == "key" then
		return value == "None" or keyCodeOf(value) ~= nil
	end

	return true
end

local Config = { lastText = nil, queued = false, dead = false }

---Write a file without ever leaving it half written: to a copy first, read back, then swapped in and read back again.
---The copy stays until the real file is proven good.
---@param path string
---@param text string
---@return boolean
local function writeSafe(path, text)
	local temp = path .. ".tmp"
	return (pcall(function()
		writefile(temp, text)
		if readfile(temp) ~= text then
			error("the copy did not read back")
		end

		writefile(path, text)
		if readfile(path) ~= text then
			error("the file did not read back, the copy is kept")
		end

		if delfile and isfile(temp) then
			delfile(temp)
		end
	end))
end

---Load the saved settings over the defaults. A value that does not fit is skipped, with a warning, and the default stays.
function Config.load()
	if not (isfile and readfile) then
		return
	end

	local data
	for _, path in ipairs({ CONFIG_FILE, CONFIG_FILE .. ".tmp" }) do
		if isfile(path) then
			local ok, decoded = pcall(function()
				return httpService:JSONDecode(readfile(path))
			end)
			if ok and type(decoded) == "table" then
				data = decoded
				break
			end
		end
	end

	if not data then
		return
	end

	for key in pairs(DEFAULTS) do
		if data[key] ~= nil then
			if fits(key, data[key]) then
				settings[key] = data[key]
			else
				warn("[niche comp] ignored a saved value that does not fit: " .. key)
			end
		end
	end

	-- A key does one thing: a later duplicate loses its key.
	local taken = {}
	for _, key in ipairs(KEY_SETTINGS) do
		local name = settings[key]
		if name ~= "None" and taken[name] then
			settings[key] = DEFAULTS[key] ~= name and DEFAULTS[key] or "None"
		end

		taken[settings[key]] = true
	end
end

---Write the settings, only when they changed.
function Config.save()
	if not writefile or Config.dead then
		return
	end

	pcall(function()
		if isfolder and makefolder and not isfolder(FOLDER) then
			makefolder(FOLDER)
		end

		local text = httpService:JSONEncode(settings)
		if text ~= Config.lastText and writeSafe(CONFIG_FILE, text) then
			Config.lastText = text
		end
	end)
end

---Save a moment from now, so a dragged slider writes once.
function Config.queueSave()
	if Config.queued or Config.dead then
		return
	end

	Config.queued = true
	task.delay(1, function()
		Config.queued = false
		Config.save()
	end)
end

---Say what the status chip says.
local function refreshStatus()
	if not NicheComp.statusSub then
		return
	end

	local names = {}
	for _, feature in ipairs(FEATURES) do
		local on = active(feature.flag)
		if on then
			table.insert(names, feature.short)
		end

		if feature.state then
			feature.state.Text = on and "Active" or "Off"
			feature.state.TextColor3 = on and COLORS.on or COLORS.dim
		end
	end

	NicheComp.statusSub.Text = #names > 0 and table.concat(names, ", ") or "no features on"
end

-- The menu's building blocks.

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

local function round(instance, radius)
	create("UICorner", { CornerRadius = UDim.new(0, radius) }, instance)
end

local function outline(instance, color)
	create("UIStroke", { Color = color or COLORS.stroke, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, instance)
end

local function frame(parent, x, y, width, height, color, radius)
	local result = create("Frame", { Position = UDim2.fromOffset(x, y), Size = UDim2.fromOffset(width, height), BackgroundColor3 = color, BorderSizePixel = 0 }, parent)
	round(result, radius or 0)
	return result
end

local function label(parent, text, x, y, width, height, size, color, weight)
	return create("TextLabel", {
		Position = UDim2.fromOffset(x, y),
		Size = UDim2.fromOffset(width, height),
		BackgroundTransparency = 1,
		Text = text,
		TextSize = size,
		TextColor3 = color or COLORS.text,
		FontFace = Font.new(POPPINS, weight or Enum.FontWeight.Regular),
		TextXAlignment = Enum.TextXAlignment.Left,
	}, parent)
end

local function button(parent, text, x, y, width, height, color, callback)
	local result = create("TextButton", {
		Position = UDim2.fromOffset(x, y),
		Size = UDim2.fromOffset(width, height),
		BackgroundColor3 = color,
		BorderSizePixel = 0,
		AutoButtonColor = false,
		Text = text,
		TextSize = 11,
		TextColor3 = COLORS.text,
		FontFace = Font.new(POPPINS, Enum.FontWeight.Medium),
	}, parent)
	round(result, 5)
	connect(result.Activated, callback)
	return result
end

---Drag target by handle.
---@param handle GuiObject
---@param target GuiObject
---@param allowed function?
local function draggable(handle, target, allowed)
	local start, origin
	connect(handle.InputBegan, function(input)
		local kind = input.UserInputType
		if (kind == Enum.UserInputType.MouseButton1 or kind == Enum.UserInputType.Touch) and (not allowed or allowed()) then
			start, origin = input.Position, target.Position
		end
	end)
	connect(userInputService.InputChanged, function(input)
		if start and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
			local offset = input.Position - start
			target.Position = UDim2.new(origin.X.Scale, origin.X.Offset + offset.X, origin.Y.Scale, origin.Y.Offset + offset.Y)
		end
	end)
	connect(userInputService.InputEnded, function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			start = nil
		end
	end)
end

local function card(page, title, x, y, width, height)
	local result = frame(page, x, y, width, height, COLORS.card, 6)
	outline(result)
	label(result, title, 13, 8, width - 26, 18, 12, COLORS.dim, Enum.FontWeight.Medium)
	return result
end

local function checkbox(parent, y, text, key)
	local box
	local function paint()
		box.Text = settings[key] and "\u{2713}" or ""
		box.BackgroundColor3 = settings[key] and COLORS.active or COLORS.card
	end

	box = button(parent, "", 13, y, 17, 17, COLORS.card, function()
		settings[key] = not settings[key]
		paint()
		refreshStatus()
		Config.queueSave()
	end)
	NicheComp.painters[key] = paint
	box.TextColor3 = COLORS.accent
	box.TextSize = 14
	outline(box)
	label(parent, text, 38, y - 1, 200, 19, 11)
	paint()
end

---A key button: click it, press a key to bind it, Backspace to clear, Escape to keep the old one.
---@param parent Frame
---@param y number
---@param text string
---@param key string
local function keybind(parent, y, text, key)
	label(parent, text, 13, y, 120, 19, 11)

	local box
	box = button(parent, settings[key], 180, y, 74, 19, COLORS.window, function()
		if capture then
			return
		end

		box.Text = "..."
		capture = function(code)
			capture = nil
			if code == Enum.KeyCode.Backspace then
				settings[key] = "None"
			elseif code ~= Enum.KeyCode.Escape and keyCodeOf(code.Name) then
				-- A key does one thing: it is refused while another setting has it.
				local taken = false
				for _, name in ipairs(KEY_SETTINGS) do
					if name ~= key and settings[name] == code.Name then
						taken = true
					end
				end

				if not taken then
					settings[key] = code.Name
				end
			end

			box.Text = settings[key]
			Config.queueSave()
		end
	end)
	outline(box)
end

---A slider bound to a number setting, with the value beside it. It follows the drag at once.
---@param parent Frame
---@param y number
---@param text string
---@param key string
---@param minimum number
---@param maximum number
---@param step number
---@param suffix string
local function slider(parent, y, text, key, minimum, maximum, step, suffix)
	label(parent, text, 13, y, 150, 17, 11)
	local value = label(parent, "", 155, y, 100, 17, 11, COLORS.dim)
	value.TextXAlignment = Enum.TextXAlignment.Right

	local track = frame(parent, 13, y + 24, 242, 4, COLORS.active, 2)
	local fill = frame(track, 0, 0, 0, 4, COLORS.accent, 2)
	local knob = frame(track, 0, -4, 12, 12, COLORS.text, 6)
	local hit = create("TextButton", {
		Position = UDim2.fromOffset(13, y + 14),
		Size = UDim2.fromOffset(242, 24),
		BackgroundTransparency = 1,
		Text = "",
		AutoButtonColor = false,
	}, parent)

	local function paint()
		local alpha = math.clamp((settings[key] - minimum) / (maximum - minimum), 0, 1)
		fill.Size = UDim2.fromOffset(242 * alpha, 4)
		knob.Position = UDim2.fromOffset(242 * alpha - 6, -4)
		value.Text = settings[key] .. suffix
	end

	local function follow(position)
		local alpha = math.clamp((position.X - track.AbsolutePosition.X) / math.max(track.AbsoluteSize.X, 1), 0, 1)
		settings[key] = minimum + math.floor((maximum - minimum) * alpha / step + 0.5) * step
		paint()
		Config.queueSave()
	end

	local dragging = false
	connect(hit.InputBegan, function(input)
		local kind = input.UserInputType
		if kind == Enum.UserInputType.MouseButton1 or kind == Enum.UserInputType.Touch then
			dragging = true
			follow(input.Position)
		end
	end)
	connect(userInputService.InputChanged, function(input)
		if dragging and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
			follow(input.Position)
		end
	end)
	connect(userInputService.InputEnded, function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			dragging = false
		end
	end)

	paint()
end

---The logo, as a file the game can show. Returns the asset path, or nil when the executor cannot make one.
---@return string?
local function loadLogo()
	if not (writefile and getcustomasset) then
		return nil
	end

	local decode = (crypt and crypt.base64decode) or base64decode
	if not decode then
		return nil
	end

	local ok, asset = pcall(function()
		if isfolder and makefolder and not isfolder(FOLDER) then
			makefolder(FOLDER)
		end

		local bytes = decode(NicheComp.logo)
		if not (isfile and isfile(LOGO_FILE)) or #readfile(LOGO_FILE) ~= #bytes then
			writefile(LOGO_FILE, bytes)
		end

		return getcustomasset(LOGO_FILE)
	end)

	return ok and asset or nil
end

-- Combat core: the remote, the fighters and what is answered.

---Run a feature step. A failure is warned about (at most every few seconds per feature) and does not stop the rest.
---@param name string
---@param callback function
function NicheComp.guard(name, callback, ...)
	local ok, message = pcall(callback, ...)
	if not ok then
		local now = os.clock()
		NicheComp.warnedAt = NicheComp.warnedAt or {}
		if now - (NicheComp.warnedAt[name] or 0) > 5 then
			NicheComp.warnedAt[name] = now
			warn("[niche comp] " .. name .. ": " .. tostring(message))
		end
	end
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

-- No M1 goes out at an enemy that has one of these.
local IGNORE_M1 = setOf({ "Counter", "AbsoluteImmortal", "AtomicCounter", "HunterCounter", "UpFrames", "Ragdoll", "ForceField", "CanBringUp" })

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
local AutoBlock = { list = {}, count = 0 }
local Shove = { list = {}, again = {}, count = 0, lag = "none yet" }
local Consec = { list = {}, count = 0 }
local SideDash = { list = {}, count = 0, lag = "none yet" }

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

-- M1.
local M1 = { nextAt = 0 }

---Send an M1. The game ignores one while block is up, so block is let go of first whenever the player may be holding
---it (the key is down, or this is a touch screen), and picked up again after the swing if the key is still down.
---@param hold number
---@return boolean sent False when the gap after the last M1 has not passed, or we cannot act.
local function sendM1(hold)
	local now = os.clock()
	if NicheComp.dead or now < M1.nextAt or not getCommunicate() or selfDown() then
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
			if not NicheComp.dead and userInputService:IsKeyDown(BLOCK_KEY) and not userInputService:GetFocusedTextBox() then
				send(PRESS)
			end
		end)
	end

	return true
end

-- Enemies: every fighter in the Live folder is listened to. A model that goes away, or whose character is replaced, has
-- all of its connections let go of, and the folder is matched against the records once a second, so no fighter is missed
-- and no record outlives its model.
local Enemies = { byModel = {}, syncAt = 0 }

---Listen to one fighter.
---@param model Instance
function Enemies.add(model)
	if NicheComp.dead or Enemies.byModel[model] or not model:IsA("Model") or model == localPlayer.Character then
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
		if NicheComp.dead or Enemies.byModel[model] ~= record or not humanoid or not root then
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
				NicheComp.guard("sidedash", SideDash.onTrack, record, track)
				NicheComp.guard("animation", Shove.onTrack, record, track)
				NicheComp.guard("consec", Consec.onTrack, record, track)
				NicheComp.guard("autoblock", AutoBlock.onTrack, record, track)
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
			if instance.Name == "Shove" then
				NicheComp.guard("shovemarker", Shove.onMarker, record, instance)
			elseif instance.Name == "SideDash" and instance.Parent == model then
				NicheComp.guard("sidemarker", SideDash.onMarker, record, instance)
			elseif instance.Name == "M1ing" and instance.Parent == model then
				NicheComp.guard("marker", AutoBlock.onMarker, record, instance)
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
		if NicheComp.dead or not live then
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
	if not record.tracks or (NicheComp.fresh and record.tracksPass ~= NicheComp.pass) then
		record.tracks = record.source:GetPlayingAnimationTracks()
		record.tracksPass = NicheComp.pass
	end

	return record.tracks
end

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

-- Shove M1. An enemy's shove is answered with an M1 that cuts it off. Detection does not rest on an event: each frame
-- (before the physics step and after it) the animations and the marker of every enemy in reach are read as they are, and
-- the events (the animation played, the marker added) answer on the very frame they fire when the delay is 0. The enemy
-- is judged where it will be a moment from now, has to face us unless it is right on top of us, and the click goes out
-- through our own block after we have turned to it. A shove that is over is never answered late.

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
		pcall(runService.UnbindFromRenderStep, runService, "NicheCompFace")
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
	if not settings[flag or "shoveFace"] then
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
		pcall(runService.BindToRenderStep, runService, "NicheCompFace", Enum.RenderPriority.Last.Value, faceApply)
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
	if NicheComp.shoveStat then
		NicheComp.shoveStat.Text = Shove.lag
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
	if not active("shoveM1") or not record.ready or not record.alive then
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

	table.insert(Shove.list, { record = record, track = track, seenAt = now - track.TimePosition, dueAt = now - track.TimePosition + settings.shoveDelay / 1000 })
	shoveNow()
end

---A shove marker is in the enemy: it appeared just now, or it is found there by the scan. It is followed for as long as
---it is there. If the animation already queued this shove, or this marker was answered, nothing happens.
---@param record table
---@param marker Instance
function Shove.onMarker(record, marker)
	if not active("shoveM1") or not record.ready or not record.alive or record.shoveDone[marker] then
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

	table.insert(Shove.list, { record = record, marker = marker, seenAt = now, dueAt = now + settings.shoveDelay / 1000 })
	shoveNow()
end

---Look for shoves nothing announced, and send the answers whose delay is up.
---@param now number
---@param myPos Vector3?
function Shove.step(now, myPos)
	faceApply()
	if not active("shoveM1") then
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
	if NicheComp.fresh then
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

-- Side Dash M1. A fighter that side dashes is answered with an M1 on the very frame it is seen. Three signals find a
-- dash and whichever shows first answers: the animation event, the dash marker the game puts in the fighter, and a
-- read of the playing animations and the marker of every enemy in reach, made each frame before the physics step, so a
-- dash is found even when no event fired. Nothing else counts: running, strafing and walking up are not side dashes,
-- and are never answered. The dash is judged where the enemy will be a moment from now. Close mode answers every dash
-- (it is going around us); far mode only one that faces us and is not already running off. Each mode has its own delay,
-- counted from the start of the dash, so 0 ms is the same frame. The click goes out through our own block after we
-- have turned toward the dasher, a little ahead of where it is going.

---A dash is answered once. The track of an animation the game plays again is the same object, so it is forgotten a
---moment after it stops, and the next dash is seen as a new one.
---@param record table
---@param track AnimationTrack
local function sideFinished(record, track)
	record.sideDone = record.sideDone or setmetatable({}, { __mode = "k" })
	record.sideDone[track] = true
	pcall(function()
		local connection
		connection = track.Stopped:Connect(function()
			connection:Disconnect()
			task.delay(0.3, function()
				record.sideDone[track] = nil
			end)
		end)
	end)
end

---The zone a dash is in and how long it waits there, judged where the enemy will be a moment from now. Nil when it is
---in neither zone, or it is a far dash that is not coming at us.
---@param record table
---@param myPos Vector3
---@return string?, number, number zone, delay in seconds, distance
local function sideZone(record, myPos)
	local toMe = (myPos - record.root.Position) * FLAT
	local velocity = record.root.AssemblyLinearVelocity * FLAT
	local ahead = (myPos - (record.root.Position + velocity * SIDE_LOOKAHEAD)) * FLAT
	local distance = math.min(toMe.Magnitude, ahead.Magnitude)

	if settings.sideClose and distance <= settings.closeRange then
		return "close", settings.closeDelay / 1000, distance
	end

	if settings.sideFar and distance <= settings.farRange then
		-- Far away a dash has to face us, and not already be carrying the enemy off.
		if toMe.Magnitude > 0.01 then
			local direction = toMe.Unit
			local look = record.root.CFrame.LookVector * FLAT
			if look.Magnitude > 0.01 and look.Unit:Dot(direction) < SIDE_AIM then
				return nil, 0, distance
			end

			if velocity:Dot(direction) < -SIDE_AWAY then
				return nil, 0, distance
			end
		end

		return "far", settings.farDelay / 1000, distance
	end

	return nil, 0, distance
end

---Answer the dashes being followed whose delay is up and that are in a zone: the nearest first, one click at a time. A
---dash the click gap turned down stays until its life is over and goes out the frame the gap clears.
---@param now number
---@param myPos Vector3
function SideDash.answer(now, myPos)
	for index = #SideDash.list, 1, -1 do
		local item = SideDash.list[index]
		local record, track = item.record, item.track
		local over = false
		local expired = false
		if not record.alive or not record.root.Parent then
			over = true
		elseif record.sideAt and record.sideAt >= item.seenAt then
			-- Another signal already answered this dash.
			over = true
		elseif now - item.seenAt > SIDE_LIFE then
			over, expired = true, true
		elseif track and not track.IsPlaying then
			over, expired = true, true
		elseif item.marker and not item.marker.Parent then
			over, expired = true, true
		end

		if over then
			-- A dash that was never answered is not looked at again: its track or marker is marked as seen.
			if expired then
				if track then
					sideFinished(record, track)
				elseif item.marker then
					record.sideDone = record.sideDone or setmetatable({}, { __mode = "k" })
					record.sideDone[item.marker] = true
				end
			end

			table.remove(SideDash.list, index)
		end
	end

	if #SideDash.list == 0 or now < M1.nextAt or (isrbxactive and not isrbxactive()) then
		return
	end

	local best, bestDistance, bestZone
	for _, item in ipairs(SideDash.list) do
		if answerable(item.record) and canM1(item.record) then
			local zone, delay, distance = sideZone(item.record, myPos)
			if zone and now >= item.seenAt + delay and (not best or distance < bestDistance) then
				best, bestDistance, bestZone = item, distance, zone
			end
		end
	end

	if not best then
		return
	end

	local record = best.record
	shoveTurn(record, SIDE_FACE_LEAD, "sideFace")
	if not sendM1(SIDE_HOLD) then
		return
	end

	record.sideAt = now
	record.sideDone = record.sideDone or setmetatable({}, { __mode = "k" })
	if best.track then
		sideFinished(record, best.track)
	end

	if best.marker then
		record.sideDone[best.marker] = true
	end

	table.remove(SideDash.list, table.find(SideDash.list, best))
	SideDash.count += 1
	SideDash.lag = string.format(
		"%d answered, %s, sent %d ms after seen (%d ms in)",
		SideDash.count,
		bestZone,
		math.floor((os.clock() - best.detectedAt) * 1000 + 0.5),
		math.floor(best.age * 1000 + 0.5)
	)

	if NicheComp.sideStat then
		NicheComp.sideStat.Text = SideDash.lag
	end
end

---Answer on this very frame, for a dash whose event has just fired.
local function sideNow()
	local myPos = getSelf()
	if myPos and #SideDash.list > 0 then
		SideDash.answer(os.clock(), myPos)
	end
end

---An enemy played an animation. A side dash is queued, once, whether or not it is in a zone yet.
---@param record table
---@param track AnimationTrack
function SideDash.onTrack(record, track)
	if not active("sideM1") or not record.ready or not record.alive then
		return
	end

	local id = tonumber(string.match(track.Animation and track.Animation.AnimationId or "", "%d+"))
	if not id or not SIDE_IDS[id] then
		return
	end

	record.sideDone = record.sideDone or setmetatable({}, { __mode = "k" })
	if record.sideDone[track] or not track.IsPlaying then
		return
	end

	for _, item in ipairs(SideDash.list) do
		if item.record == record then
			return
		end
	end

	local now = os.clock()

	-- A dash is answered while it is young. One first seen older than that was missed, and is not answered late.
	if track.TimePosition > SIDE_WINDOW or (record.sideAt and now - record.sideAt < SIDE_COOLDOWN) then
		sideFinished(record, track)
		return
	end

	table.insert(SideDash.list, { record = record, track = track, seenAt = now - track.TimePosition, detectedAt = now, age = track.TimePosition })
	sideNow()
end

---The dash marker is in the enemy: it appeared just now, or it is found there by the scan.
---@param record table
---@param marker Instance
function SideDash.onMarker(record, marker)
	if not active("sideM1") or not record.ready or not record.alive then
		return
	end

	record.sideDone = record.sideDone or setmetatable({}, { __mode = "k" })
	if record.sideDone[marker] then
		return
	end

	local now = os.clock()
	if record.sideAt and now - record.sideAt < SIDE_COOLDOWN then
		record.sideDone[marker] = true
		return
	end

	for _, item in ipairs(SideDash.list) do
		if item.record == record then
			return
		end
	end

	table.insert(SideDash.list, { record = record, marker = marker, seenAt = now, detectedAt = now, age = 0 })
	sideNow()
end

---Look for dashes nothing announced, and send the answers whose delay is up.
---@param now number
---@param myPos Vector3?
function SideDash.step(now, myPos)
	if not active("sideM1") then
		if #SideDash.list > 0 then
			table.clear(SideDash.list)
		end

		return
	end

	if not myPos then
		return
	end

	-- Persistent detection: nothing depends on an event arriving. Every frame before the physics step, each enemy near
	-- enough has its playing animations listed and its character searched for the dash marker.
	if NicheComp.fresh then
		Enemies.sync(now)
		local reach = math.max(settings.sideClose and settings.closeRange or 0, settings.sideFar and settings.farRange or 0)
		if reach > 0 then
			for _, record in pairs(Enemies.byModel) do
				if record.ready and record.alive and record.root.Parent and isNear(record, myPos, reach + SLACK) then
					for _, track in ipairs(playingTracks(record)) do
						SideDash.onTrack(record, track)
					end

					local marker = record.model:FindFirstChild("SideDash")
					if marker then
						SideDash.onMarker(record, marker)
					end
				end
			end
		end
	end

	SideDash.answer(now, myPos)
end

---Forget every dash that was about to be answered.
function SideDash.reset()
	table.clear(SideDash.list)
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
	if not active("consecBlock") or not record.ready or not record.alive or record.consecDone[track] or not track.IsPlaying then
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
	if not active("consecBlock") then
		if #Consec.list > 0 then
			Consec.reset()
		end

		return
	end

	if not myPos then
		return
	end

	if NicheComp.fresh then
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
		local over = not track.IsPlaying or now >= item.endsAt - settings.consecLead / 1000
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

				if NicheComp.consecStat then
					NicheComp.consecStat.Text = string.format("%d blocked", Consec.count)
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

	local tail = settings.blockTail / 1000
	local settle = tail + item.ping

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
		if distance > settings.blockRange + RELEASE_PAST then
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
	local aimed = distance <= settings.blockRange
		and (blockAimed(record, toNow, myLook, toNow.Magnitude, moving) or (moving and blockAimed(record, toLater, myLook, toLater.Magnitude, true)))
	if aimed and answerable(record) and not (isrbxactive and not isrbxactive()) then
		item.holding = true
		item.holdAt = now
		AutoBlock.count += 1
		if NicheComp.blockStat then
			NicheComp.blockStat.Text = string.format("%d blocked", AutoBlock.count)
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
	if not active("autoBlock") or not record.ready or not record.alive or record.blockDone[track] or not track.IsPlaying then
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
	if not active("autoBlock") or not record.ready or not record.alive then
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

---Find swings nothing announced, judge every swing being followed, and keep block in step with the holds.
---@param now number
---@param myPos Vector3?
function AutoBlock.step(now, myPos)
	if not active("autoBlock") then
		if #AutoBlock.list > 0 then
			AutoBlock.reset()
		end

		return
	end

	if not myPos then
		return
	end

	if NicheComp.fresh then
		Enemies.sync(now)
		local reach = settings.blockRange + SLACK
		for _, record in pairs(Enemies.byModel) do
			if record.ready and record.alive and record.root.Parent and isNear(record, myPos, reach) then
				for _, track in ipairs(playingTracks(record)) do
					AutoBlock.onTrack(record, track)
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

-- Macros: a combo presses its move key, then Q on the next frame (never in the same tick), which is a backdash cancel
-- while S is held. The keys are real key presses, so the game sees them as the player's own.
local Macro = { busy = false, down = {} }
local KEY_CODES = { Two = 0x32, Three = 0x33, Q = 0x51 }
Macro.combos = {
	{ key = "keyCombo2", first = "Two", name = "Combo 2" },
	{ key = "keyCombo3", first = "Three", name = "Combo 3" },
}

---Press or release one of the macro keys.
---@param name string
---@param down boolean
function Macro.key(name, down)
	local action = down and keypress or keyrelease
	if not action then
		return
	end

	if not pcall(action, KEY_CODES[name]) then
		pcall(action, Enum.KeyCode[name])
	end

	Macro.down[name] = down or nil
end

---Let go of whatever the macro still holds.
function Macro.release()
	for name in pairs(Macro.down) do
		Macro.key(name, false)
	end
end

---Run one combo: the move key, then Q on the next frame, then both are let go of.
---@param combo table
function Macro.run(combo)
	if Macro.busy or NicheComp.dead or selfDown() or (isrbxactive and not isrbxactive()) then
		return
	end

	Macro.busy = true
	if combo.stat then
		combo.stat.Text = "Running"
	end

	task.spawn(function()
		pcall(function()
			Macro.key(combo.first, true)
			runService.Heartbeat:Wait()
			Macro.key("Q", true)
			Macro.key(combo.first, false)
			runService.Heartbeat:Wait()
			Macro.key("Q", false)
		end)

		Macro.release()
		Macro.busy = false
		if combo.stat then
			combo.stat.Text = "Ready"
		end
	end)
end

-- The menu.

---Show one page.
---@param name string
function NicheComp.select(name)
	for key, page in pairs(NicheComp.pages) do
		local selected = key == name
		local tab = NicheComp.tabs[key]
		page.Visible = selected
		tab.button.BackgroundTransparency = selected and 0 or 1
		tab.bar.Visible = selected
		tab.text.TextColor3 = selected and COLORS.text or COLORS.dim
	end
end

---@param sidebar Frame
---@param window Frame
---@param name string
---@param y number
---@return Frame
local function addTab(sidebar, window, name, y, canvasHeight)
	local tab = {}
	tab.button = button(sidebar, "", 9, y, 112, 25, COLORS.active, function()
		NicheComp.select(name)
	end)
	tab.bar = frame(tab.button, 0, 4, 2, 17, COLORS.accent, 1)
	tab.text = label(tab.button, name, 16, 0, 90, 25, 11, COLORS.dim, Enum.FontWeight.Medium)

	local page = create(canvasHeight and "ScrollingFrame" or "Frame", { Position = UDim2.fromOffset(132, 0), Size = UDim2.fromOffset(WINDOW.X - 132, WINDOW.Y), BackgroundTransparency = 1 }, window)
	if canvasHeight then
		page.CanvasSize = UDim2.fromOffset(0, canvasHeight)
		page.ScrollBarThickness = 4
		page.BorderSizePixel = 0
		page.ScrollingDirection = Enum.ScrollingDirection.Y
	end

	NicheComp.pages[name] = page
	NicheComp.tabs[name] = tab
	return page
end

---Take everything down: save, let go of block, drop every connection and the menu.
function NicheComp.detach()
	Config.save()
	Config.dead = true
	NicheComp.dead = true
	for model in pairs(Enemies.byModel) do
		Enemies.remove(model)
	end

	SideDash.reset()
	Shove.reset()
	Consec.reset()
	AutoBlock.reset()
	Block.reset(true)
	Macro.release()
	for _, connection in ipairs(NicheComp.connections) do
		connection:Disconnect()
	end

	table.clear(NicheComp.connections)
	if NicheComp.gui then
		NicheComp.gui:Destroy()
	end

	if shared.NicheComp == NicheComp then
		shared.NicheComp = nil
	end
end

local function build()
	NicheComp.gui = create("ScreenGui", { Name = "NicheComp", ResetOnSpawn = false, IgnoreGuiInset = true, ZIndexBehavior = Enum.ZIndexBehavior.Sibling, DisplayOrder = 100 }, (gethui and gethui()) or coreGui)

	local window = frame(NicheComp.gui, 0, 0, WINDOW.X, WINDOW.Y, COLORS.window, 8)
	NicheComp.window = window
	window.AnchorPoint = Vector2.new(0.5, 0.5)
	window.Position = UDim2.fromScale(0.5, 0.5)
	window.Active = true
	outline(window)

	local viewport = workspace.CurrentCamera.ViewportSize
	create("UIScale", { Scale = math.min(1, (viewport.X - 20) / WINDOW.X, (viewport.Y - 20) / WINDOW.Y) }, window)

	local sidebar = frame(window, 0, 0, 131, WINDOW.Y, COLORS.sidebar, 8)
	sidebar.Active = true
	frame(window, 131, 0, 1, WINDOW.Y, COLORS.stroke)
	draggable(sidebar, window)

	-- The logo and the name, top of the sidebar.
	local asset = loadLogo()
	local mark = frame(sidebar, 12, 12, 42, 42, COLORS.card, 6)
	outline(mark, COLORS.accent)
	if asset then
		local picture = create("ImageLabel", { Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Image = asset, ScaleType = Enum.ScaleType.Crop }, mark)
		round(picture, 6)
	else
		local letter = label(mark, "N", 0, 0, 42, 42, 22, COLORS.accent, Enum.FontWeight.SemiBold)
		letter.TextXAlignment = Enum.TextXAlignment.Center
	end

	label(sidebar, "Niche", 62, 12, 64, 22, 15, COLORS.text, Enum.FontWeight.SemiBold)
	label(sidebar, "Comp", 62, 31, 64, 22, 15, COLORS.accent, Enum.FontWeight.SemiBold)

	local pages = {}
	pages.Combat = addTab(sidebar, window, "Combat", 72, 932)
	pages.Macro = addTab(sidebar, window, "Macro", 103)
	pages.Settings = addTab(sidebar, window, "Settings", 134)

	local status = frame(sidebar, 7, WINDOW.Y - 41, 118, 31, COLORS.card, 5)
	outline(status)
	frame(status, 9, 12, 7, 7, COLORS.accent, 4)
	label(status, "Niche Comp", 25, 3, 90, 13, 10, COLORS.text, Enum.FontWeight.Medium)
	NicheComp.statusSub = label(status, "no features on", 25, 16, 90, 11, 8, COLORS.dim)

	-- Combat: one card per feature, each with its switch and its key. Settings makes a key a toggle or a hold.
	local block = card(pages.Combat, "Auto Block", 10, 18, 268, 196)
	FEATURES[3].state = label(block, "Off", 150, 8, 105, 18, 11, COLORS.dim, Enum.FontWeight.Medium)
	FEATURES[3].state.TextXAlignment = Enum.TextXAlignment.Right
	checkbox(block, 37, "Auto Block", "autoBlock")
	keybind(block, 62, "Key", "keyBlock")
	slider(block, 92, "Block Range", "blockRange", 5, 30, 1, " studs")
	slider(block, 128, "Hold Tail", "blockTail", 0, 150, 5, " ms")
	NicheComp.blockStat = label(block, "0 blocked", 13, 166, 242, 17, 10, COLORS.dim)

	local shove = card(pages.Combat, "Shove M1", 10, 224, 268, 176)
	FEATURES[1].state = label(shove, "Off", 150, 8, 105, 18, 11, COLORS.dim, Enum.FontWeight.Medium)
	FEATURES[1].state.TextXAlignment = Enum.TextXAlignment.Right
	checkbox(shove, 37, "Shove M1", "shoveM1")
	keybind(shove, 62, "Key", "keyShove")
	checkbox(shove, 88, "Face enemy", "shoveFace")
	slider(shove, 114, "M1 Delay", "shoveDelay", 0, 150, 5, " ms")
	NicheComp.shoveStat = label(shove, Shove.lag, 13, 150, 242, 17, 10, COLORS.dim)

	local consec = card(pages.Combat, "Consecutive Block", 10, 410, 268, 154)
	FEATURES[2].state = label(consec, "Off", 150, 8, 105, 18, 11, COLORS.dim, Enum.FontWeight.Medium)
	FEATURES[2].state.TextXAlignment = Enum.TextXAlignment.Right
	checkbox(consec, 37, "Consecutive Block", "consecBlock")
	keybind(consec, 62, "Key", "keyConsec")
	slider(consec, 92, "Unblock Lead", "consecLead", 0, 200, 5, " ms")
	NicheComp.consecStat = label(consec, "0 blocked", 13, 128, 242, 17, 10, COLORS.dim)

	local side = card(pages.Combat, "Side Dash M1", 10, 574, 268, 340)
	FEATURES[4].state = label(side, "Off", 150, 8, 105, 18, 11, COLORS.dim, Enum.FontWeight.Medium)
	FEATURES[4].state.TextXAlignment = Enum.TextXAlignment.Right
	checkbox(side, 37, "Side Dash M1", "sideM1")
	keybind(side, 62, "Key", "keySide")
	checkbox(side, 88, "Face enemy", "sideFace")
	checkbox(side, 114, "Close mode", "sideClose")
	slider(side, 140, "Close Range", "closeRange", 3, 30, 1, " studs")
	slider(side, 176, "Close Delay", "closeDelay", 0, 300, 5, " ms")
	checkbox(side, 212, "Far mode", "sideFar")
	slider(side, 238, "Far Range", "farRange", 10, 80, 1, " studs")
	slider(side, 274, "Far Delay", "farDelay", 0, 300, 5, " ms")
	NicheComp.sideStat = label(side, SideDash.lag, 13, 312, 242, 17, 10, COLORS.dim)

	-- Macro: one card per combo.
	for index, combo in ipairs(Macro.combos) do
		local box = card(pages.Macro, combo.name, 10, 18 + (index - 1) * 92, 268, 82)
		combo.stat = label(box, "Ready", 150, 8, 105, 18, 11, COLORS.on, Enum.FontWeight.Medium)
		combo.stat.TextXAlignment = Enum.TextXAlignment.Right
		keybind(box, 37, "Key", combo.key)
		local text = label(box, "Plays " .. (index + 1) .. ", then Q on the next frame.", 13, 60, 242, 14, 9, COLORS.dim)
		text.TextWrapped = true
	end

	-- Settings: how the key acts, and the menu.
	local mode = card(pages.Settings, "Key Modes", 10, 18, 268, 173)
	for index, feature in ipairs(FEATURES) do
		local y = 37 + (index - 1) * 25
		label(mode, feature.name, 13, y, 160, 19, 11)
		local modeButton
		modeButton = button(mode, settings[feature.hold] and "Hold" or "Toggle", 180, y, 74, 19, COLORS.window, function()
			settings[feature.hold] = not settings[feature.hold]
			NicheComp.held[feature.flag] = false
			modeButton.Text = settings[feature.hold] and "Hold" or "Toggle"
			refreshStatus()
			Config.queueSave()
		end)
		outline(modeButton)
	end

	local note = label(mode, "Toggle: the key switches the feature on or off. Hold: it runs only while the key is down.", 13, 137, 242, 34, 9, COLORS.dim)
	note.TextWrapped = true
	note.TextYAlignment = Enum.TextYAlignment.Top

	local menu = card(pages.Settings, "Menu", 10, 199, 268, 96)
	keybind(menu, 37, "Menu Key", "keyMenu")
	button(menu, "Unload Niche Comp", 13, 64, 242, 22, COLORS.accent, function()
		NicheComp.detach()
	end)

	-- The small logo button that brings the menu back.
	local opener
	local pressedAt
	local function setOpen(open)
		window.Visible = open
		opener.Visible = not open
	end

	opener = button(NicheComp.gui, "", 10, 80, 34, 34, COLORS.sidebar, function()
		-- A drag of the button should not also open the menu.
		if not pressedAt or (opener.AbsolutePosition - pressedAt).Magnitude < 6 then
			setOpen(true)
		end
	end)
	round(opener, 17)
	outline(opener, COLORS.accent)
	opener.Visible = false
	if asset then
		local picture = create("ImageLabel", { Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Image = asset, ScaleType = Enum.ScaleType.Crop, Active = false }, opener)
		round(picture, 17)
	else
		opener.Text = "N"
		opener.TextColor3 = COLORS.accent
	end

	connect(opener.InputBegan, function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			pressedAt = opener.AbsolutePosition
		end
	end)
	draggable(opener, opener)

	-- Closing: a click on the window's own close mark.
	local close = button(window, "x", WINDOW.X - 30, 8, 22, 22, COLORS.card, function()
		setOpen(false)
	end)
	close.TextColor3 = COLORS.dim

	NicheComp.select("Combat")
	refreshStatus()

	-- Keys. A key being bound is taken by the binder before anything else sees it.
	connect(userInputService.InputBegan, function(input, processed)
		if input.UserInputType ~= Enum.UserInputType.Keyboard then
			return
		end

		if capture then
			capture(input.KeyCode)
			return
		end

		if processed or userInputService:GetFocusedTextBox() then
			return
		end

		local name = input.KeyCode.Name
		if name == settings.keyMenu then
			setOpen(not window.Visible)
		end

		for _, combo in ipairs(Macro.combos) do
			if name == settings[combo.key] then
				Macro.run(combo)
			end
		end

		-- A feature's key: in Hold mode it runs the feature while it is down, otherwise it switches it on or off.
		for _, feature in ipairs(FEATURES) do
			if name == settings[feature.key] then
				if settings[feature.hold] then
					NicheComp.held[feature.flag] = true
				else
					settings[feature.flag] = not settings[feature.flag]
					NicheComp.painters[feature.flag]()
					Config.queueSave()
				end

				refreshStatus()
			end
		end
	end)

	connect(userInputService.InputEnded, function(input)
		if input.UserInputType ~= Enum.UserInputType.Keyboard then
			return
		end

		local name = input.KeyCode.Name
		for _, feature in ipairs(FEATURES) do
			if name == settings[feature.key] and NicheComp.held[feature.flag] then
				NicheComp.held[feature.flag] = false
				refreshStatus()
			end
		end

		-- Block stays up through a physical release of the key while a swing is still being held against.
		if input.KeyCode == BLOCK_KEY and Block.holding then
			task.delay(0.03, function()
				if not NicheComp.dead and Block.holding then
					send(PRESS)
				end
			end)
		end
	end)

	-- A new character starts with nothing held.
	connect(localPlayer.CharacterRemoving, function()
		SideDash.reset()
		Shove.reset()
		Consec.reset()
		AutoBlock.reset()
		Block.reset(false)
	end)

	-- One pass of Auto Block. The pass before physics reads the animations and markers (and so sees a swing a frame
	-- sooner); the pass after it only judges what is already followed.
	local function frameStep(fresh)
		local now = os.clock()
		NicheComp.fresh = fresh
		if fresh then
			NicheComp.pass = (NicheComp.pass or 0) + 1
		end

		local myPos = getSelf()
		NicheComp.guard("sidedash", SideDash.step, now, myPos)
		NicheComp.guard("autoblock", AutoBlock.step, now, myPos)
		NicheComp.guard("consec", Consec.step, now, myPos)
		NicheComp.guard("shove", Shove.step, now, myPos)
		NicheComp.guard("block", Block.update, now)
	end

	connect(runService.PreSimulation, function()
		frameStep(true)
	end)
	connect(runService.Heartbeat, function()
		frameStep(false)
	end)
end

-- The logo, as a base64 JPEG (256 by 256).
NicheComp.logo = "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"

local function start()
	Config.load()
	build()
	Enemies.start()
end

local ok, message = xpcall(start, debug.traceback)
if not ok then
	warn("Niche Comp failed to start: " .. tostring(message))
	NicheComp.detach()
else
	shared.NicheComp = NicheComp
end
