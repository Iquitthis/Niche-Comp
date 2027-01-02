-- Ward. A small client for The Strongest Battlegrounds with a menu in the style of a hacked-client click gui: windows for
-- each kind of module, a switch on every module, and a right click (or the arrow) to open its settings and its keybind.
-- Every keybind can be a plain toggle, a key that works only while it is held, or a key that takes the module off only
-- while it is held. M1 Block is the first module. It answers M1s and nothing else, and the player stays in charge of it:
-- block goes up only around the frame a swing lands, it gives way to the player's own clicks and moves, and it does
-- nothing that the player did not put there. It does not guess. It writes a log of every swing, press and hit instead,
-- so it can be tuned from real fights.

-- A second run replaces the first.
if shared.Ward then
	pcall(shared.Ward.detach)
end

-- Services.
local playersService = game:GetService("Players")
local runService = game:GetService("RunService")
local userInputService = game:GetService("UserInputService")
local httpService = game:GetService("HttpService")
local statsService = game:GetService("Stats")
local tweenService = game:GetService("TweenService")
local textService = game:GetService("TextService")
local coreGui = game:GetService("CoreGui")

-- Constants.
local VERSION = "2.1"
local FOLDER = "Ward"
local CONFIG_PATH = FOLDER .. "/client.json"
local LOG_PATH = FOLDER .. "/log.jsonl"
local MENU_KEY = Enum.KeyCode.RightShift
local PANIC_KEY = Enum.KeyCode.Delete
local BLOCK_KEY = Enum.KeyCode.F
local PRESS = { Goal = "KeyPress", Key = BLOCK_KEY }
local RELEASE = { Goal = "KeyRelease", Key = BLOCK_KEY }
local FLAT = Vector3.new(1, 0, 1)
local MODES = { "Toggle", "Hold", "Hold off" }
local CATEGORIES = { "Combat", "Utility", "Client" }

-- The M1 animations, and when each lands after it starts (measured). A swing that has not been measured is assumed to land
-- at FALLBACK_HIT, and the log says how wrong that was.
local SWING_IDS = {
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
local HIT_TIMES = {
	[10469493270] = 0.185,
	[10469630950] = 0.166,
	[10469639222] = 0.241,
	[10469643643] = 0.183,
}
local FALLBACK_HIT = 0.24

-- What block answers: how far away a swing is answered, how far up or down, the width of the cone an enemy further than
-- AIM_FREE must face us in, and the ping that is allowed into the lead.
local DASH_IDS = { [10480793962] = true, [10480796021] = true }
local DASH_SPEED = 30
local DASH_MAX_SPEED = 300
local DASH_MEMORY = 0.7
local VERTICAL = 12
local AIM_FREE = 9
local AIM_FAR = math.rad(135)
local PING_MAX = 0.1

-- How block is held: the longest it is held without a break, the pause after it is let go, and the pause after it gave way
-- to a click.
local MAX_HOLD = 2
local RECOVER = 0.05
local YIELD = 0.12

-- What counts as the player going on the attack: a click, or one of these keys.
local OFFENSE_KEYS = {
	[Enum.KeyCode.One] = true,
	[Enum.KeyCode.Two] = true,
	[Enum.KeyCode.Three] = true,
	[Enum.KeyCode.Four] = true,
}

-- The enemy loop: how often enemies near us are read for swings nothing announced, and how near.
local SWEEP_EVERY = 0.1
local SWEEP_RANGE = 16

-- The log: how often it is written, and how many lines a session may write.
local LOG_EVERY = 2
local LOG_LIMIT = 6000
local HISTORY_KEEP = 12

-- States that make block pointless, on us and on the enemy.
local IGNORE_LOCAL = { Counter = true, HunterCounter = true, DoingEmote = true, CancelEmote = true, CancelEmote2 = true, BeingLaunched = true, Ragdoll = true, Freeze = true, BarrageBind = true }
local IGNORE_ENEMY = { DoingEmote = true, CancelEmote = true, CancelEmote2 = true, BeingLaunched = true, Freeze = true }
local DOWN_STATES = {
	[Enum.HumanoidStateType.Ragdoll] = true,
	[Enum.HumanoidStateType.FallingDown] = true,
	[Enum.HumanoidStateType.Physics] = true,
	[Enum.HumanoidStateType.Dead] = true,
}

-- State.
local localPlayer = playersService.LocalPlayer
local Ward = { dead = false }
local Client = { modules = {}, positions = {} }
local Maid = { tasks = {} }
local Recorder = { buffer = {}, count = 0, flushAt = 0 }
local Block = { holding = false, since = 0, releasedAt = 0, pausedUntil = 0, uptime = 0, presses = 0 }
local Offense = { lastAt = -1, clicks = 0 }
local Enemies = { byModel = {}, sweepAt = 0 }
local Swings = { list = {}, history = {}, skipped = 0, hits = 0 }
local Gui = { painters = {}, expanded = {}, toastCount = 0, signature = "" }
local Config = {}
local warned = {}
local pingAt, pingValue = -1, 0
local startedAt = os.clock()

-- Modules. A module is a name under a category, a switch, a keybind with a mode, and some settings of its own. The settings
-- are sliders (a whole number between a least and a most) and switches.

---Add a module to the client.
---@param spec table category, name, enabled, and options: each has key, label, kind ("slider" or "toggle"), default, and for a slider min, max, unit and format
---@return table
function Client.add(spec)
	local module = { category = spec.category, name = spec.name, enabled = spec.enabled == true, key = false, mode = "Toggle", held = false, options = spec.options or {}, values = {} }
	for _, option in ipairs(module.options) do
		module.values[option.key] = option.default
	end

	table.insert(Client.modules, module)
	return module
end

---Whether a module is working right now: switched on, or held, depending on its keybind's mode.
---@param module table
---@return boolean
function Client.active(module)
	if module.mode == "Hold" then
		return module.held
	elseif module.mode == "Hold off" then
		return module.enabled and not module.held
	end

	return module.enabled
end

---Whether a module could become active without the player doing anything: its switch is on, or it waits for a key.
---@param module table
---@return boolean
function Client.present(module)
	return module.enabled or module.mode ~= "Toggle"
end

local M1Block = Client.add({
	category = "Combat",
	name = "M1 Block",
	enabled = true,
	options = {
		{ key = "lead", label = "Lead: block up before the hit", kind = "slider", min = 20, max = 200, default = 100, unit = " ms" },
		{ key = "tail", label = "Tail: block stays after the hit", kind = "slider", min = 10, max = 150, default = 50, unit = " ms" },
		{ key = "through", label = "Hold through: block stays between hits", kind = "slider", min = 0, max = 400, default = 150, unit = " ms", format = function(value)
			return value == 0 and "off" or value .. " ms"
		end },
		{ key = "reach", label = "Reach: how far a swing is answered", kind = "slider", min = 8, max = 24, default = 14, unit = " st" },
		{ key = "dashReach", label = "Dash reach: extra after a dash", kind = "slider", min = 0, max = 16, default = 8, unit = " st" },
		{ key = "commit", label = "Commit: no block after you attack", kind = "slider", min = 0, max = 600, default = 250, unit = " ms", format = function(value)
			return value == 0 and "off" or value .. " ms"
		end },
	},
})

local RecorderModule = Client.add({ category = "Utility", name = "Recorder", enabled = true })

local Interface = Client.add({
	category = "Client",
	name = "Interface",
	enabled = true,
	options = {
		{ key = "accent", label = "Accent colour", kind = "slider", min = 0, max = 100, default = 42, unit = "" },
		{ key = "arraylist", label = "Module list", kind = "toggle", default = true },
		{ key = "watermark", label = "Watermark", kind = "toggle", default = true },
		{ key = "notify", label = "Notifications", kind = "toggle", default = true },
	},
})

---Keep something until the script is unloaded.
---@param item any a connection, an instance or a function
---@return any
function Maid.give(item)
	table.insert(Maid.tasks, item)
	return item
end

---Let go of everything kept.
function Maid.clean()
	for index = #Maid.tasks, 1, -1 do
		local item = Maid.tasks[index]
		Maid.tasks[index] = nil

		local kind = typeof(item)
		if kind == "RBXScriptConnection" then
			item:Disconnect()
		elseif kind == "Instance" then
			item:Destroy()
		elseif kind == "function" then
			pcall(item)
		end
	end
end

---Listen to a signal until the script is unloaded.
---@param signal RBXScriptSignal
---@param callback function
---@return RBXScriptConnection
local function connect(signal, callback)
	return Maid.give(signal:Connect(callback))
end

---Run a callback so that an error in it is said once and stops nothing else.
---@param name string
---@param callback function
---@param ... any
local function guard(name, callback, ...)
	local success, result = pcall(callback, ...)
	if not success and not warned[name] then
		warned[name] = true
		warn("[ward] " .. name .. ": " .. tostring(result))
	end
end

---A number rounded to some decimals.
---@param value number
---@param places number
---@return number
local function round(value, places)
	local scale = 10 ^ places
	return math.floor(value * scale + 0.5) / scale
end

---The character's root part.
---@return BasePart?
local function getRoot()
	local character = localPlayer.Character
	return character and character:FindFirstChild("HumanoidRootPart")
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

---Whether we are dead, ragdolled or on the floor.
---@return boolean
local function selfDown()
	local character = localPlayer.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not humanoid or humanoid.Health <= 0 then
		return true
	end

	local success, state = pcall(humanoid.GetState, humanoid)
	return success and DOWN_STATES[state] == true
end

---Whether the game window is the one being used.
---@return boolean
local function focused()
	return not (isrbxactive and not isrbxactive()) and not userInputService:GetFocusedTextBox()
end

---The number in a track's animation id.
---@param track AnimationTrack
---@return number?
local function animationNumber(track)
	local animation = track.Animation
	return animation and tonumber(string.match(animation.AnimationId, "%d+"))
end

---Half of the ping, in seconds, read twice a second.
---@param now number
---@return number
local function pingLead(now)
	if now - pingAt > 0.5 then
		pingAt = now
		local success, value = pcall(function()
			return statsService.Network.ServerStatsItem["Data Ping"]:GetValue()
		end)

		pingValue = success and math.min(value / 2000, PING_MAX) or 0
	end

	return pingValue
end

---How far an enemy is across the ground, and the way to us.
---@param record table
---@param myPos Vector3
---@return number, Vector3
local function flatOffset(record, myPos)
	local toMe = (myPos - record.root.Position) * FLAT
	return toMe.Magnitude, toMe
end

---How much an enemy faces us: 1 straight at us, -1 away.
---@param record table
---@param toMe Vector3
---@return number
local function aimDot(record, toMe)
	local look = record.root.CFrame.LookVector * FLAT
	if look.Magnitude < 0.01 or toMe.Magnitude < 0.01 then
		return 1
	end

	return look.Unit:Dot(toMe.Unit)
end

---Whether an enemy's swing was cut short.
---@param record table
---@return boolean
local function swingCancelled(record)
	local model = record.model
	return model:FindFirstChild("Ragdoll") ~= nil or model:FindFirstChild("Freeze") ~= nil or model:FindFirstChild("BeingLaunched") ~= nil
end

---Whether we could use block on this enemy: neither of us down or in a state that makes it pointless.
---@param record table
---@return boolean
local function answerable(record)
	local character = localPlayer.Character
	if not character or selfDown() or hasChild(character, IGNORE_LOCAL) then
		return false
	end

	return record.root.Parent ~= nil and record.humanoid.Health > 0 and not hasChild(record.model, IGNORE_ENEMY)
end

---Whether an animation's play is new. The game plays one track object again and again, so a play is told by when it
---started, not by the track.
---@param store table a weak table of the feature
---@param track AnimationTrack
---@return boolean fresh, number began
local function newPlay(store, track)
	local speed = track.Speed > 0 and track.Speed or 1
	local began = os.clock() - track.TimePosition / speed
	local last = store[track]
	if last and math.abs(began - last) < 0.15 then
		return false, began
	end

	store[track] = began
	return true, began
end

-- Recorder. Every swing, press, release, click and hit goes into Ward/log.jsonl as one line each, so that a fight can be
-- read afterwards: when each swing really landed (a HIT names the swing it came from and how far off the guess was), how
-- long block was up, and what was left alone and why.

---Write one line into the log.
---@param kind string
---@param data table
function Recorder.log(kind, data)
	if not Client.active(RecorderModule) or Recorder.count >= LOG_LIMIT then
		return
	end

	data.k = kind
	data.t = round(os.clock() - startedAt, 3)
	Recorder.count = Recorder.count + 1
	table.insert(Recorder.buffer, httpService:JSONEncode(data))
end

---Write what has been logged to the file.
---@param now number
---@param force boolean?
function Recorder.flush(now, force)
	if #Recorder.buffer == 0 or (not force and now - Recorder.flushAt < LOG_EVERY) then
		return
	end

	Recorder.flushAt = now
	local text = table.concat(Recorder.buffer, "\n") .. "\n"
	table.clear(Recorder.buffer)
	pcall(function()
		if not isfolder(FOLDER) then
			makefolder(FOLDER)
		end

		if appendfile then
			appendfile(LOG_PATH, text)
		else
			writefile(LOG_PATH, (isfile(LOG_PATH) and readfile(LOG_PATH) or "") .. text)
		end
	end)
end

-- Block. The only thing that sends block. Whatever wants block up says so each frame and this decides: the player's own
-- hold on the key is never touched, a hold is never longer than MAX_HOLD, and there is a short pause between holds.

---Send a press.
---@param now number
---@param item table? the swing it is for
function Block.press(now, item)
	local character = localPlayer.Character
	local communicate = character and character:FindFirstChild("Communicate")
	if not communicate then
		return
	end

	communicate:FireServer(PRESS)
	Block.holding, Block.since = true, now
	Block.presses = Block.presses + 1
	Recorder.log("PRESS", { id = item and item.id, early = item and round((item.hitAt - now) * 1000, 0) })
end

---Send a release.
---@param now number
---@param why string
function Block.release(now, why)
	local character = localPlayer.Character
	local communicate = character and character:FindFirstChild("Communicate")
	if communicate then
		communicate:FireServer(RELEASE)
	end

	Block.uptime = Block.uptime + (now - Block.since)
	Block.holding, Block.releasedAt = false, now
	Recorder.log("RELEASE", { why = why, up = round((now - Block.since) * 1000, 0) })
end

---Hold or let go, for the swing that wants block this frame (or nothing).
---@param now number
---@param wanted table?
function Block.apply(now, wanted)
	local playerHolds = userInputService:IsKeyDown(BLOCK_KEY)
	if Block.holding and playerHolds then
		-- The player has taken block over: it is theirs, and nothing is sent that would let go of it.
		Block.uptime = Block.uptime + (now - Block.since)
		Block.holding = false
		Recorder.log("HANDOVER", {})
		return
	end

	if Block.holding then
		if selfDown() then
			Block.release(now, "down")
		elseif not wanted then
			Block.release(now, "done")
		elseif now - Block.since > MAX_HOLD then
			Block.release(now, "cap")
			Block.pausedUntil = now + 0.15
		end

		return
	end

	if wanted and not wanted.linger and not playerHolds and now >= Block.pausedUntil and now - Block.releasedAt >= RECOVER and not selfDown() and focused() then
		Block.press(now, wanted)
	end
end

-- Offense. A click or a move key is the player going on the attack. The game ignores an M1 while block is up, so block
-- gives way on the spot, and for the commit window after it (a setting, none when it is 0) block is not raised at all:
-- the player trades rather than blocks.

---Whether the player is on the attack.
---@param now number
---@return boolean
function Offense.committed(now)
	local window = M1Block.values.commit / 1000
	return window > 0 and now - Offense.lastAt < window
end

---The player clicked or used a move.
---@param now number
---@param kind string
function Offense.note(now, kind)
	Offense.lastAt = now
	Offense.clicks = Offense.clicks + 1
	Recorder.log("OFFENSE", { i = kind, up = Block.holding })
	if Block.holding then
		Block.release(now, "yield")
		Block.pausedUntil = now + YIELD
	end
end

-- Swings. An M1 of an enemy is followed from the frame it starts. Block is wanted from LEAD before it lands (and the ping
-- before that) until TAIL after, and only while the swing could hit us right now: in reach, on our level, facing us, with
-- neither of us in a state that makes block pointless, and the player not on the attack. Nothing here guesses where
-- anyone is going; it only looks at where they are this frame.

---An enemy played an M1 animation.
---@param record table
---@param track AnimationTrack
function Swings.seen(record, track)
	if not Client.present(M1Block) or not record.ready or not record.alive then
		return
	end

	local fresh, began = newPlay(record.swingPlays, track)
	if not fresh then
		return
	end

	local id = animationNumber(track)
	local speed = track.Speed > 0 and track.Speed or 1
	local hit = (HIT_TIMES[id] or FALLBACK_HIT) / speed
	local now = os.clock()
	if now > began + hit + M1Block.values.tail / 1000 then
		return
	end

	local item = { record = record, track = track, id = id, began = began, hitAt = began + hit, ping = pingLead(now) }
	table.insert(Swings.list, item)
	table.insert(Swings.history, item)
	if #Swings.history > HISTORY_KEEP then
		table.remove(Swings.history, 1)
	end

	local root = getRoot()
	local distance, toMe = 0, Vector3.zero
	if root then
		distance, toMe = flatOffset(record, root.Position)
	end

	Recorder.log("SWING", { e = record.model.Name, id = id, d = round(distance, 1), dot = round(aimDot(record, toMe), 2), hit = round(hit, 3), known = HIT_TIMES[id] ~= nil, dash = record.dashAt ~= nil and now - record.dashAt < DASH_MEMORY })
end

---How far away a swing of this enemy is answered: wider right after he dashed, since a dash carries him in during the swing
---(a side dash into an M1, or a hook). It is his state right now, not where he is going to be.
---@param record table
---@param now number
---@return number
function Swings.reach(record, now)
	local reach = M1Block.values.reach
	if record.dashAt and now - record.dashAt < DASH_MEMORY then
		reach = reach + M1Block.values.dashReach
	end

	return reach
end

---Why block should not be raised for a swing this frame, or nothing when it should.
---@param item table
---@param root BasePart
---@param now number
---@return string?
function Swings.judge(item, root, now)
	local record = item.record
	local distance, toMe = flatOffset(record, root.Position)
	if distance > Swings.reach(record, now) then
		return "range"
	end

	if math.abs(record.root.Position.Y - root.Position.Y) > VERTICAL then
		return "level"
	end

	local dashed = record.dashAt and now - record.dashAt < DASH_MEMORY
	if distance > AIM_FREE and not dashed and math.acos(math.clamp(aimDot(record, toMe), -1, 1)) > AIM_FAR then
		return "aim"
	end

	if not answerable(record) then
		return "state"
	end

	if Offense.committed(now) then
		return "commit"
	end

	return nil
end

---Follow the swings, and say which one wants block now.
---@param now number
---@return table? wanted
function Swings.step(now)
	if not Client.present(M1Block) then
		table.clear(Swings.list)
		return nil
	end

	local active = Client.active(M1Block)

	local root = getRoot()
	if not root then
		return nil
	end

	local lead, tail = M1Block.values.lead / 1000, M1Block.values.tail / 1000
	local wanted
	for index = #Swings.list, 1, -1 do
		local item = Swings.list[index]
		local record = item.record
		local gone = not record.alive or not record.root.Parent or swingCancelled(record) or selfDown()
		local feint = not item.track.IsPlaying and now < item.hitAt - tail
		if gone or feint or now >= item.hitAt + tail then
			if gone or feint then
				Recorder.log("END", { id = item.id, why = gone and "cancelled" or "feint" })
			else
				Swings.lastEnd = { record = record, id = item.id, at = now }
			end

			table.remove(Swings.list, index)
		elseif active and now >= item.hitAt - lead - item.ping then
			local reason = Swings.judge(item, root, now)
			if reason then
				if item.reason ~= reason then
					item.reason = reason
					Swings.skipped = Swings.skipped + 1
					Recorder.log("SKIP", { id = item.id, why = reason })
				end
			else
				item.reason = nil
				if not wanted or item.hitAt < wanted.hitAt then
					wanted = item
				end
			end
		end
	end

	-- Between the hits of a string block is kept up for a moment, as long as the enemy who swung is still in reach.
	if not wanted and active and Block.holding then
		local last = Swings.lastEnd
		local through = M1Block.values.through / 1000
		if last and through > 0 and now - last.at < through and last.record.alive and last.record.root.Parent and not swingCancelled(last.record) and Swings.judge(last, root, now) == nil then
			wanted = { id = last.id, hitAt = now, linger = true }
		end
	end

	return wanted
end

---We lost health: log it with the swing it most likely came from, and how far off our guess of when it lands was.
---@param drop number
---@param now number
function Swings.hurt(drop, now)
	Swings.hits = Swings.hits + 1
	local root = getRoot()
	local best
	if root then
		for _, item in ipairs(Swings.history) do
			if item.record.root.Parent and now - item.began <= 1 and flatOffset(item.record, root.Position) <= 14 then
				if not best or math.abs(now - item.hitAt) < math.abs(now - best.hitAt) then
					best = item
				end
			end
		end
	end

	Recorder.log("HIT", {
		dmg = round(drop, 2),
		up = Block.holding,
		since = Block.holding and round((now - Block.since) * 1000, 0) or nil,
		id = best and best.id,
		off = best and round((now - best.hitAt) * 1000, 0),
		age = best and round(now - best.began, 3),
	})
end

---An enemy played an animation.
---@param record table
---@param track AnimationTrack
function Enemies.onTrack(record, track)
	if not track.IsPlaying then
		return
	end

	local id = animationNumber(track)
	if DASH_IDS[id] then
		record.dashAt = os.clock()
	elseif SWING_IDS[id] then
		Swings.seen(record, track)
	end
end

---Follow how fast each enemy moves across the ground: one that moves fast has dashed, and for a moment what he can reach is
---wider.
---@param now number
function Enemies.track(now)
	if not Client.present(M1Block) then
		return
	end

	for _, record in pairs(Enemies.byModel) do
		if record.ready and record.alive and record.root.Parent then
			local position = record.root.Position
			local last, lastAt = record.lastPos, record.lastAt
			record.lastPos, record.lastAt = position, now
			if last and now - lastAt > 0.001 and now - lastAt < 0.25 then
				local speed = ((position - last) * FLAT).Magnitude / (now - lastAt)
				if speed >= DASH_SPEED and speed < DASH_MAX_SPEED then
					record.dashAt = now
				end
			end
		end
	end
end

---Follow a model in the live folder once it is ready.
---@param model Instance
function Enemies.add(model)
	if Enemies.byModel[model] or not model:IsA("Model") or playersService:GetPlayerFromCharacter(model) == localPlayer then
		return
	end

	local record = { model = model, alive = true, ready = false, connections = {}, swingPlays = setmetatable({}, { __mode = "k" }) }
	Enemies.byModel[model] = record

	task.spawn(function()
		local humanoid = model:WaitForChild("Humanoid", 10)
		local root = model:WaitForChild("HumanoidRootPart", 10)
		if not humanoid or not root or not model.Parent or Ward.dead or Enemies.byModel[model] ~= record then
			return
		end

		local animator = humanoid:FindFirstChildOfClass("Animator") or humanoid:WaitForChild("Animator", 5)
		if not animator then
			return
		end

		record.humanoid, record.root, record.animator = humanoid, root, animator
		record.ready = true

		table.insert(record.connections, animator.AnimationPlayed:Connect(function(track)
			guard("animation", Enemies.onTrack, record, track)
		end))

		table.insert(record.connections, humanoid.Died:Connect(function()
			record.alive = false
		end))

		for _, track in ipairs(animator:GetPlayingAnimationTracks()) do
			guard("animation", Enemies.onTrack, record, track)
		end
	end)
end

---Stop following a model.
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

	Enemies.byModel[model] = nil
end

---Read the enemies that are near for animations nothing announced.
---@param now number
function Enemies.sweep(now)
	if now - Enemies.sweepAt < SWEEP_EVERY or not Client.present(M1Block) then
		return
	end

	Enemies.sweepAt = now
	local root = getRoot()
	if not root then
		return
	end

	for _, record in pairs(Enemies.byModel) do
		if record.ready and record.alive and record.root.Parent and flatOffset(record, root.Position) <= SWEEP_RANGE then
			for _, track in ipairs(record.animator:GetPlayingAnimationTracks()) do
				Enemies.onTrack(record, track)
			end
		end
	end
end

---Follow everything in the live folder.
function Enemies.start()
	local live = workspace:WaitForChild("Live", 15)
	if not live or Ward.dead then
		warn("[ward] the live folder was not found")
		return
	end

	for _, model in ipairs(live:GetChildren()) do
		Enemies.add(model)
	end

	connect(live.ChildAdded, Enemies.add)
	connect(live.ChildRemoved, Enemies.remove)
end

---Follow the health of the local character.
---@param character Model
local function attachHealth(character)
	local humanoid = character:WaitForChild("Humanoid", 10)
	if not humanoid or Ward.dead or localPlayer.Character ~= character then
		return
	end

	local last = humanoid.Health
	Maid.give(humanoid.HealthChanged:Connect(function(health)
		local drop = last - health
		last = health
		if drop > 0 then
			guard("hit", Swings.hurt, drop, os.clock())
		end
	end))
end

-- Config.

---Read the saved client.
function Config.load()
	local success, data = pcall(function()
		return httpService:JSONDecode(readfile(CONFIG_PATH))
	end)

	if not success or type(data) ~= "table" then
		return
	end

	for _, module in ipairs(Client.modules) do
		local saved = type(data.modules) == "table" and data.modules[module.name]
		if type(saved) == "table" then
			if type(saved.enabled) == "boolean" then
				module.enabled = saved.enabled
			end

			if table.find(MODES, saved.mode) then
				module.mode = saved.mode
			end

			if type(saved.key) == "string" then
				if saved.key == "None" then
					module.key = false
				else
					local found, code = pcall(function()
						return Enum.KeyCode[saved.key]
					end)

					if found and code then
						module.key = code
					end
				end
			end

			for _, option in ipairs(module.options) do
				local value = type(saved.values) == "table" and saved.values[option.key]
				if option.kind == "slider" and type(value) == "number" then
					module.values[option.key] = math.clamp(math.floor(value + 0.5), option.min, option.max)
				elseif option.kind == "toggle" and type(value) == "boolean" then
					module.values[option.key] = value
				end
			end
		end
	end

	for category, position in pairs(type(data.positions) == "table" and data.positions or {}) do
		if type(position) == "table" and type(position.x) == "number" and type(position.y) == "number" then
			Client.positions[category] = position
		end
	end
end

---Save the client.
function Config.save()
	pcall(function()
		if not isfolder(FOLDER) then
			makefolder(FOLDER)
		end

		local data = { modules = {}, positions = Client.positions }
		for _, module in ipairs(Client.modules) do
			data.modules[module.name] = { enabled = module.enabled, mode = module.mode, key = module.key and module.key.Name or "None", values = module.values }
		end

		writefile(CONFIG_PATH, httpService:JSONEncode(data))
	end)
end

-- Window.
local GUI_WIDTH = 216
local ROW_HEIGHT = 34
local HEADER_HEIGHT = 44
local THEME = {
	window = Color3.fromRGB(26, 26, 26),
	row = Color3.fromRGB(30, 30, 30),
	hover = Color3.fromRGB(38, 38, 38),
	setting = Color3.fromRGB(22, 22, 22),
	control = Color3.fromRGB(44, 44, 44),
	line = Color3.fromRGB(44, 44, 44),
	text = Color3.fromRGB(226, 226, 226),
	dim = Color3.fromRGB(140, 140, 140),
}

---Make an instance.
---@param class string
---@param props table
---@param parent Instance?
---@return Instance
local function create(class, props, parent)
	local instance = Instance.new(class)
	for key, value in pairs(props) do
		instance[key] = value
	end

	instance.Parent = parent
	return instance
end

---Round the corners of a frame.
---@param parent Instance
---@param radius number
local function corner(parent, radius)
	create("UICorner", { CornerRadius = UDim.new(0, radius) }, parent)
end

---A text label.
---@param parent Instance
---@param props table
---@return TextLabel
local function label(parent, props)
	props.BackgroundTransparency = 1
	props.Font = props.Font or Enum.Font.Gotham
	props.TextSize = props.TextSize or 12
	props.TextColor3 = props.TextColor3 or THEME.text
	props.TextXAlignment = props.TextXAlignment or Enum.TextXAlignment.Left
	props.TextYAlignment = props.TextYAlignment or Enum.TextYAlignment.Center
	return create("TextLabel", props, parent)
end

---How a key is written.
---@param code EnumItem|boolean
---@return string
local function keyDisplay(code)
	if not code then
		return "none"
	end

	local short = { LeftBracket = "[", RightBracket = "]", Quote = "'", BackSlash = "\\", Slash = "/", Period = ".", Comma = ",", Semicolon = ";", Equals = "=", Minus = "-", Backquote = "`" }
	return short[code.Name] or code.Name
end

---The accent colour, bright or dark.
---@param dark boolean?
---@return Color3
local function accent(dark)
	return Color3.fromHSV(Interface.values.accent / 100, 0.78, dark and 0.5 or 0.86)
end

---A colour as text, for rich text.
---@param color Color3
---@return string
local function hex(color)
	return string.format("#%02x%02x%02x", math.floor(color.R * 255 + 0.5), math.floor(color.G * 255 + 0.5), math.floor(color.B * 255 + 0.5))
end

---Something that keeps itself up to date: it is called whenever the client is painted again.
---@param painter function
local function paints(painter)
	table.insert(Gui.painters, painter)
	painter()
end

---Paint every part of the window again, from the state of the modules.
function Gui.paint()
	for _, painter in ipairs(Gui.painters) do
		painter()
	end
end

---Say something in the corner.
---@param module table
---@param text string
function Gui.notify(module, text)
	if not Gui.toasts or not Client.active(Interface) or not Interface.values.notify then
		return
	end

	Gui.toastCount = Gui.toastCount + 1
	local toast = create("Frame", { Size = UDim2.fromOffset(200, 42), BackgroundColor3 = THEME.window, BorderSizePixel = 0, LayoutOrder = Gui.toastCount }, Gui.toasts)
	corner(toast, 6)
	create("Frame", { Size = UDim2.new(0, 3, 1, 0), BackgroundColor3 = accent(), BorderSizePixel = 0 }, toast)
	label(toast, { Text = module.name, Font = Enum.Font.GothamMedium, Size = UDim2.new(1, -20, 0, 18), Position = UDim2.fromOffset(14, 6) })
	label(toast, { Text = text, TextColor3 = THEME.dim, TextSize = 11, Size = UDim2.new(1, -20, 0, 14), Position = UDim2.fromOffset(14, 23) })
	task.delay(1.8, function()
		toast:Destroy()
	end)
end

---Switch a module on or off.
---@param module table
---@param state boolean
function Client.set(module, state)
	module.enabled = state
	Config.save()
	Gui.paint()
	Gui.notify(module, state and "Enabled" or "Disabled")
end

---A module's key went down.
---@param module table
function Client.press(module)
	if module.mode == "Toggle" then
		Client.set(module, not module.enabled)
	else
		module.held = true
		Gui.paint()
	end
end

---A module's key came up.
---@param module table
function Client.release(module)
	if module.held then
		module.held = false
		Gui.paint()
	end
end

---A slider for one of a module's settings.
---@param parent Instance
---@param module table
---@param option table
---@param order number
local function buildSlider(parent, module, option, order)
	local frame = create("Frame", { Size = UDim2.new(1, 0, 0, 42), BackgroundTransparency = 1, LayoutOrder = order }, parent)
	label(frame, { Text = option.label, TextColor3 = THEME.dim, TextSize = 11, Size = UDim2.new(1, -90, 0, 14), Position = UDim2.fromOffset(14, 6) })
	local value = label(frame, { Text = "", TextSize = 11, TextXAlignment = Enum.TextXAlignment.Right, Size = UDim2.fromOffset(64, 14), Position = UDim2.new(1, -78, 0, 6) })
	local track = create("Frame", { Size = UDim2.new(1, -28, 0, 4), Position = UDim2.fromOffset(14, 28), BackgroundColor3 = THEME.control, BorderSizePixel = 0 }, frame)
	corner(track, 2)
	local fill = create("Frame", { Size = UDim2.fromScale(0, 1), BackgroundColor3 = accent(), BorderSizePixel = 0 }, track)
	corner(fill, 2)
	local thumb = create("Frame", { Size = UDim2.fromOffset(10, 10), AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0, 0.5), BackgroundColor3 = Color3.fromRGB(240, 240, 240), BorderSizePixel = 0 }, track)
	corner(thumb, 5)

	paints(function()
		local current = module.values[option.key]
		local alpha = (current - option.min) / (option.max - option.min)
		fill.Size = UDim2.fromScale(alpha, 1)
		fill.BackgroundColor3 = accent()
		thumb.Position = UDim2.fromScale(alpha, 0.5)
		value.Text = option.format and option.format(current) or (current .. (option.unit or ""))
	end)

	local hit = create("TextButton", { Text = "", AutoButtonColor = false, BackgroundTransparency = 1, Size = UDim2.new(1, -16, 0, 24), Position = UDim2.fromOffset(8, 18) }, frame)
	local sliding = false

	local function setFrom(x)
		local alpha = math.clamp((x - track.AbsolutePosition.X) / math.max(track.AbsoluteSize.X, 1), 0, 1)
		module.values[option.key] = math.floor(option.min + alpha * (option.max - option.min) + 0.5)
		Gui.paint()
	end

	Maid.give(hit.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			sliding = true
			setFrom(input.Position.X)
		end
	end))

	Maid.give(userInputService.InputChanged:Connect(function(input)
		if sliding and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
			setFrom(input.Position.X)
		end
	end))

	Maid.give(userInputService.InputEnded:Connect(function(input)
		if sliding and (input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch) then
			sliding = false
			Config.save()
		end
	end))
end

---A switch for one of a module's settings.
---@param parent Instance
---@param module table
---@param option table
---@param order number
local function buildToggle(parent, module, option, order)
	local frame = create("Frame", { Size = UDim2.new(1, 0, 0, 32), BackgroundTransparency = 1, LayoutOrder = order }, parent)
	label(frame, { Text = option.label, TextColor3 = THEME.dim, TextSize = 11, Size = UDim2.new(1, -70, 1, 0), Position = UDim2.fromOffset(14, 0) })
	local pill = create("Frame", { Size = UDim2.fromOffset(30, 16), Position = UDim2.new(1, -44, 0.5, -8), BackgroundColor3 = THEME.control, BorderSizePixel = 0 }, frame)
	corner(pill, 8)
	local knob = create("Frame", { Size = UDim2.fromOffset(12, 12), Position = UDim2.fromOffset(2, 2), BackgroundColor3 = Color3.fromRGB(240, 240, 240), BorderSizePixel = 0 }, pill)
	corner(knob, 6)

	paints(function()
		local on = module.values[option.key]
		pill.BackgroundColor3 = on and accent() or THEME.control
		knob.Position = UDim2.fromOffset(on and 16 or 2, 2)
	end)

	local area = create("TextButton", { Text = "", AutoButtonColor = false, BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1) }, frame)
	Maid.give(area.MouseButton1Click:Connect(function()
		module.values[option.key] = not module.values[option.key]
		Config.save()
		Gui.paint()
	end))
end

---The keybind row of a module: the key, and how the key works.
---@param parent Instance
---@param module table
---@param order number
local function buildBind(parent, module, order)
	local frame = create("Frame", { Size = UDim2.new(1, 0, 0, 38), BackgroundTransparency = 1, LayoutOrder = order }, parent)
	label(frame, { Text = "Keybind", TextColor3 = THEME.dim, TextSize = 11, Size = UDim2.fromOffset(60, 38), Position = UDim2.fromOffset(14, 0) })

	local chip = create("TextButton", { Text = "", Font = Enum.Font.Gotham, TextSize = 11, TextColor3 = THEME.text, AutoButtonColor = false, BackgroundColor3 = THEME.control, BorderSizePixel = 0, Size = UDim2.fromOffset(52, 22), Position = UDim2.new(1, -144, 0.5, -11) }, frame)
	corner(chip, 5)
	local mode = create("TextButton", { Text = "", Font = Enum.Font.Gotham, TextSize = 11, TextColor3 = THEME.text, AutoButtonColor = false, BackgroundColor3 = THEME.control, BorderSizePixel = 0, Size = UDim2.fromOffset(74, 22), Position = UDim2.new(1, -86, 0.5, -11) }, frame)
	corner(mode, 5)

	paints(function()
		chip.Text = Gui.listening == module and "..." or keyDisplay(module.key)
		chip.BackgroundColor3 = Gui.listening == module and accent(true) or THEME.control
		mode.Text = module.mode
	end)

	Maid.give(chip.MouseButton1Click:Connect(function()
		Gui.listening = Gui.listening ~= module and module or nil
		Gui.paint()
	end))

	Maid.give(mode.MouseButton1Click:Connect(function()
		module.mode = MODES[(table.find(MODES, module.mode) % #MODES) + 1]
		module.held = false
		Config.save()
		Gui.paint()
	end))
end

---A module in a window: the row, and its settings below it.
---@param window Frame
---@param module table
---@param order number
local function buildModule(window, module, order)
	local holder = create("Frame", { Name = module.name, Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundTransparency = 1, LayoutOrder = order }, window)
	create("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder }, holder)

	local row = create("TextButton", { Text = "", AutoButtonColor = false, BackgroundColor3 = THEME.row, BorderSizePixel = 0, Size = UDim2.new(1, 0, 0, ROW_HEIGHT), LayoutOrder = 0 }, holder)
	local name = label(row, { Text = module.name, Font = Enum.Font.GothamMedium, TextSize = 13, Size = UDim2.new(1, -90, 1, 0), Position = UDim2.fromOffset(14, 0) })
	local bound = label(row, { Text = "", TextColor3 = THEME.dim, TextSize = 11, TextXAlignment = Enum.TextXAlignment.Right, Size = UDim2.fromOffset(60, ROW_HEIGHT), Position = UDim2.new(1, -94, 0, 0) })
	local arrow = create("TextButton", { Text = ">", Font = Enum.Font.GothamBold, TextSize = 12, TextColor3 = THEME.dim, AutoButtonColor = false, BackgroundTransparency = 1, Size = UDim2.fromOffset(30, ROW_HEIGHT), Position = UDim2.new(1, -32, 0, 0) }, row)

	local settings = create("Frame", { Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundColor3 = THEME.setting, BorderSizePixel = 0, Visible = false, LayoutOrder = 1 }, holder)
	create("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder }, settings)

	local index = 0
	for _, option in ipairs(module.options) do
		index = index + 1
		if option.kind == "slider" then
			buildSlider(settings, module, option, index)
		else
			buildToggle(settings, module, option, index)
		end
	end

	buildBind(settings, module, index + 1)

	local hovered, last = false, nil
	paints(function()
		local active = Client.active(module)
		local target = active and accent(true) or (hovered and THEME.hover or THEME.row)
		if target ~= last then
			last = target
			tweenService:Create(row, TweenInfo.new(0.1), { BackgroundColor3 = target }):Play()
		end

		name.TextColor3 = active and Color3.fromRGB(255, 255, 255) or THEME.dim
		bound.Text = module.key and ("[" .. keyDisplay(module.key) .. "]") or ""
		bound.TextColor3 = active and Color3.fromRGB(210, 210, 210) or Color3.fromRGB(100, 100, 100)
		arrow.Rotation = Gui.expanded[module] and 90 or 0
		settings.Visible = Gui.expanded[module] == true
	end)

	Maid.give(row.MouseEnter:Connect(function()
		hovered = true
		Gui.paint()
	end))

	Maid.give(row.MouseLeave:Connect(function()
		hovered = false
		Gui.paint()
	end))

	Maid.give(row.MouseButton1Click:Connect(function()
		Client.set(module, not module.enabled)
	end))

	local function expand()
		Gui.expanded[module] = not Gui.expanded[module]
		Gui.paint()
	end

	Maid.give(row.MouseButton2Click:Connect(expand))
	Maid.give(arrow.MouseButton1Click:Connect(expand))
end

---The things that are always on the screen: the watermark, the list of what is on, and the corner for notices.
function Gui.buildHud(screen)
	local hud = create("Frame", { Name = "Hud", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Active = false }, screen)
	Gui.hud = hud

	local watermark = label(hud, { Text = "", Font = Enum.Font.GothamBold, TextSize = 18, RichText = true, Size = UDim2.fromOffset(200, 24), Position = UDim2.fromOffset(14, 10) })
	paints(function()
		watermark.Visible = Client.active(Interface) and Interface.values.watermark
		watermark.Text = string.format('<font color="%s">Ward</font> <font color="#8a8a8a" size="11">v%s</font>', hex(accent()), VERSION)
	end)

	Gui.list = create("Frame", { Name = "List", AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -10, 0, 10), Size = UDim2.fromOffset(0, 0), AutomaticSize = Enum.AutomaticSize.XY, BackgroundTransparency = 1 }, hud)
	create("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder, HorizontalAlignment = Enum.HorizontalAlignment.Right, Padding = UDim.new(0, 2) }, Gui.list)

	Gui.toasts = create("Frame", { Name = "Toasts", AnchorPoint = Vector2.new(1, 1), Position = UDim2.new(1, -14, 1, -14), Size = UDim2.fromOffset(200, 240), BackgroundTransparency = 1 }, hud)
	create("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder, VerticalAlignment = Enum.VerticalAlignment.Bottom, Padding = UDim.new(0, 6) }, Gui.toasts)
end

---Rebuild the list of what is on when it has changed.
function Gui.arraylist()
	local entries = {}
	if Client.active(Interface) and Interface.values.arraylist then
		for _, module in ipairs(Client.modules) do
			if module ~= Interface and Client.active(module) then
				table.insert(entries, { name = module.name, info = module.mode ~= "Toggle" and module.mode or "", width = 0 })
			end
		end
	end

	local signature = tostring(Interface.values.accent)
	for _, entry in ipairs(entries) do
		signature = signature .. "|" .. entry.name .. entry.info
	end

	if signature == Gui.signature then
		return
	end

	Gui.signature = signature
	for _, child in ipairs(Gui.list:GetChildren()) do
		if child:IsA("Frame") then
			child:Destroy()
		end
	end

	for _, entry in ipairs(entries) do
		local text = entry.info ~= "" and (entry.name .. " " .. entry.info) or entry.name
		entry.width = textService:GetTextSize(text, 13, Enum.Font.GothamMedium, Vector2.new(400, 30)).X
	end

	table.sort(entries, function(a, b)
		return a.width > b.width
	end)

	for index, entry in ipairs(entries) do
		local frame = create("Frame", { Size = UDim2.fromOffset(entry.width + 22, 22), BackgroundColor3 = Color3.fromRGB(10, 10, 10), BackgroundTransparency = 0.4, BorderSizePixel = 0, LayoutOrder = index }, Gui.list)
		create("Frame", { AnchorPoint = Vector2.new(1, 0), Position = UDim2.fromScale(1, 0), Size = UDim2.new(0, 3, 1, 0), BackgroundColor3 = accent(), BorderSizePixel = 0 }, frame)
		label(frame, { Text = entry.info ~= "" and string.format('%s <font color="#8a8a8a">%s</font>', entry.name, entry.info) or entry.name, Font = Enum.Font.GothamMedium, TextSize = 13, RichText = true, TextXAlignment = Enum.TextXAlignment.Right, Size = UDim2.new(1, -12, 1, 0) }, frame)
	end
end

---Build the window.
function Gui.build()
	local screen = create("ScreenGui", { Name = "Ward", ResetOnSpawn = false, ZIndexBehavior = Enum.ZIndexBehavior.Sibling, DisplayOrder = 999, IgnoreGuiInset = true })
	local success = pcall(function()
		screen.Parent = (gethui and gethui()) or coreGui
	end)

	if not success then
		screen.Parent = localPlayer:WaitForChild("PlayerGui")
	end

	Maid.give(screen)
	Gui.buildHud(screen)

	local menu = create("Frame", { Name = "Menu", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Active = false }, screen)
	Gui.menu = menu

	for index, category in ipairs(CATEGORIES) do
		local saved = Client.positions[category]
		local window = create("Frame", { Name = category, Size = UDim2.fromOffset(GUI_WIDTH, 0), AutomaticSize = Enum.AutomaticSize.Y, Position = saved and UDim2.fromOffset(saved.x, saved.y) or UDim2.fromOffset(40 + (index - 1) * (GUI_WIDTH + 16), 80), BackgroundColor3 = THEME.window, BorderSizePixel = 0 }, menu)
		corner(window, 8)
		create("UIStroke", { Color = THEME.line, Thickness = 1, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, window)
		create("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder }, window)

		local header = create("Frame", { Name = "Header", Size = UDim2.new(1, 0, 0, HEADER_HEIGHT), BackgroundTransparency = 1, Active = true, LayoutOrder = 0 }, window)
		label(header, { Text = category, Font = Enum.Font.GothamBold, TextSize = 15, Size = UDim2.new(1, -28, 1, -2), Position = UDim2.fromOffset(14, 0) })
		local line = create("Frame", { AnchorPoint = Vector2.new(0, 1), Position = UDim2.fromScale(0, 1), Size = UDim2.new(1, 0, 0, 2), BackgroundColor3 = accent(), BorderSizePixel = 0 }, header)
		paints(function()
			line.BackgroundColor3 = accent()
		end)

		local order = 0
		for _, module in ipairs(Client.modules) do
			if module.category == category then
				order = order + 1
				buildModule(window, module, order)
			end
		end

		-- Drag by the header.
		local dragging, dragStart, startPosition
		Maid.give(header.InputBegan:Connect(function(input)
			if input.UserInputType == Enum.UserInputType.MouseButton1 then
				dragging, dragStart, startPosition = true, input.Position, window.Position
			end
		end))

		Maid.give(userInputService.InputChanged:Connect(function(input)
			if dragging and input.UserInputType == Enum.UserInputType.MouseMovement then
				local delta = input.Position - dragStart
				window.Position = UDim2.fromOffset(startPosition.X.Offset + delta.X, startPosition.Y.Offset + delta.Y)
			end
		end))

		Maid.give(userInputService.InputEnded:Connect(function(input)
			if dragging and input.UserInputType == Enum.UserInputType.MouseButton1 then
				dragging = false
				Client.positions[category] = { x = window.Position.X.Offset, y = window.Position.Y.Offset }
				Config.save()
			end
		end))
	end

	Gui.paint()
end

---Keep the list and the live colours current.
---@param now number
function Gui.tick(now)
	if now - (Gui.tickAt or 0) < 0.1 or not Gui.list then
		return
	end

	Gui.tickAt = now
	Gui.paint()
	Gui.arraylist()
end

---Unload: let go of block and remove the window.
function Ward.detach()
	if Ward.dead then
		return
	end

	Ward.dead = true
	if Block.holding and not userInputService:IsKeyDown(BLOCK_KEY) then
		Block.release(os.clock(), "unload")
	end

	Recorder.flush(os.clock(), true)
	Config.save()
	Maid.clean()
	for model in pairs(Enemies.byModel) do
		Enemies.remove(model)
	end

	if shared.Ward == Ward then
		shared.Ward = nil
	end
end

---Bind the keys, and watch for the player going on the attack.
local function bindInput()
	connect(userInputService.InputBegan, function(input, processed)
		if userInputService:GetFocusedTextBox() then
			return
		end

		local code = input.KeyCode
		if Gui.listening and code ~= Enum.KeyCode.Unknown then
			local module = Gui.listening
			Gui.listening = nil
			if code == Enum.KeyCode.Backspace then
				module.key = false
			elseif code ~= Enum.KeyCode.Escape and code ~= MENU_KEY and code ~= PANIC_KEY then
				for _, other in ipairs(Client.modules) do
					if other ~= module and other.key == code then
						other.key = false
					end
				end

				module.key = code
			end

			Config.save()
			Gui.paint()
			return
		end

		if code == MENU_KEY then
			Gui.menu.Visible = not Gui.menu.Visible
			return
		elseif code == PANIC_KEY then
			Ward.detach()
			return
		end

		if code ~= Enum.KeyCode.Unknown then
			for _, module in ipairs(Client.modules) do
				if module.key == code then
					Client.press(module)
				end
			end
		end

		if not processed and Client.present(M1Block) then
			if input.UserInputType == Enum.UserInputType.MouseButton1 then
				Offense.note(os.clock(), "m1")
			elseif OFFENSE_KEYS[code] then
				Offense.note(os.clock(), "move")
			end
		end
	end)

	connect(userInputService.InputEnded, function(input)
		local code = input.KeyCode
		if code == Enum.KeyCode.Unknown then
			return
		end

		for _, module in ipairs(Client.modules) do
			if module.key == code then
				Client.release(module)
			end
		end
	end)

	-- A key held down while the window is left never comes up: nothing stays held.
	connect(userInputService.WindowFocusReleased, function()
		for _, module in ipairs(Client.modules) do
			module.held = false
		end
	end)
end

---One frame of work. Block is decided last, from what the swings say.
local function onStep()
	local now = os.clock()
	guard("track", Enemies.track, now)
	guard("sweep", Enemies.sweep, now)
	local success, wanted = pcall(Swings.step, now)
	if not success then
		if not warned.swings then
			warned.swings = true
			warn("[ward] swings: " .. tostring(wanted))
		end

		wanted = nil
	end

	guard("block", Block.apply, now, wanted)
	guard("log", Recorder.flush, now)
	guard("window", Gui.tick, now)
end

---@param error string
local function onInitializeError(error)
	warn("[ward] failed to start")
	warn(error)
	warn(debug.traceback())
	Ward.detach()
end

local function initializeScript()
	if not game:IsLoaded() then
		game.Loaded:Wait()
	end

	Config.load()
	Gui.build()
	bindInput()
	shared.Ward = Ward
	Recorder.log("SESSION", { v = VERSION, lead = M1Block.values.lead, tail = M1Block.values.tail, commit = M1Block.values.commit, at = os.time() })

	task.spawn(Enemies.start)

	connect(localPlayer.CharacterAdded, function(character)
		task.spawn(attachHealth, character)
	end)

	if localPlayer.Character then
		task.spawn(attachHealth, localPlayer.Character)
	end

	connect(runService.Heartbeat, onStep)
end

xpcall(initializeScript, onInitializeError)
