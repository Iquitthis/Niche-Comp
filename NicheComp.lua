-- Sophy. A small combat helper for The Strongest Battlegrounds: it answers an enemy's shove with an M1 and blocks an
-- enemy's consecutive punches. Nothing needs to be set up. The two switches and their keys are all there is.

-- A second run replaces the first.
if shared.Sophy then
	pcall(shared.Sophy.detach)
end

-- Services.
local playersService = game:GetService("Players")
local runService = game:GetService("RunService")
local userInputService = game:GetService("UserInputService")
local tweenService = game:GetService("TweenService")
local httpService = game:GetService("HttpService")
local statsService = game:GetService("Stats")
local coreGui = game:GetService("CoreGui")

-- Constants.
local VERSION = "1.0"
local FOLDER = "Sophy"
local CONFIG_PATH = FOLDER .. "/config.json"
local MENU_KEY = Enum.KeyCode.RightShift
local SHOVE_KEY = Enum.KeyCode.LeftBracket
local CONSEC_KEY = Enum.KeyCode.RightBracket
local DASH_KEY = Enum.KeyCode.Semicolon
local PANIC_KEY = Enum.KeyCode.Delete
local BLOCK_KEY = Enum.KeyCode.F
local PRESS = { Goal = "KeyPress", Key = BLOCK_KEY }
local RELEASE = { Goal = "KeyRelease", Key = BLOCK_KEY }
local FLAT = Vector3.new(1, 0, 1)

-- The animations: the game's shove and its string of consecutive punches.
local SHOVE_ID = 10471336737
local CONSEC_ID = 10466974800
local DASH_IDS = { [10480793962] = true, [10480796021] = true }

-- Side Dash Booster: the least flat speed that counts as the dash pushing us, how long to wait for it to start, and
-- the most extra time it may be carried on for.
local DASH_MIN_SPEED = 22
local DASH_WINDOW = 1.2
local DASH_GRACE = 0.6
local DASH_MAX_EXTRA = 0.6

-- The window.
local WINDOW_WIDTH = 600
local WINDOW_HEIGHT = 380
local SIDE_WIDTH = 160
local CARD_WIDTH = 190
local CARD_HEIGHT = 112
local TABS = { "Combat", "Movement" }

-- Shove M1: how far away a shove is answered, how near an enemy may be without having to face us, the least the
-- enemy must face us (the cosine of the angle) beyond that, how long before the same enemy is answered again, how long
-- a shove stays worth answering, how far ahead an enemy is judged, how long the click is held and how long after the
-- first M1 a second one may go out. M1: the gap between two M1s and how long block waits to come back after one.
local SHOVE_RANGE = 8
local SHOVE_CLOSE = 4
local SHOVE_AIM = -0.5
local SHOVE_COOLDOWN = 0.5
local SHOVE_LIFE = 0.5
local SHOVE_LOOKAHEAD = 0.1
local SHOVE_HOLD = 0.04
local SHOVE_REPEAT = 0.14
local M1_GAP = 0.12
local M1_RESUME = 0.26

-- Consecutive Block: how far away a string is blocked, how far past that a held block lasts, how long before the end
-- of the string block is let go (so an M1 can go out in its endlag), how long a string lasts when its track does not
-- say, how long one hold lasts before it is renewed, how near an enemy never has to face us, and how far off our way it
-- may face beyond that. The log showed an enemy turns toward its target while it swings, so facing is not asked up
-- close.
local CONSEC_RANGE = 8.382
local RELEASE_PAST = 8
local CONSEC_LEAD = 0.05
local CONSEC_FALLBACK = 1
local RENEW = 0.12
local AIM_FREE = 9
local AIM_FAR = math.rad(135)
local PING_MAX = 0.1

-- How often the enemies are read for animations nothing announced, and how near they must be.
local SWEEP_EVERY = 0.1
local SWEEP_RANGE = 16

local IGNORE_LOCAL = { Counter = true, HunterCounter = true, DoingEmote = true, CancelEmote = true, CancelEmote2 = true, BeingLaunched = true, Ragdoll = true, Freeze = true, BarrageBind = true }
local IGNORE_ENEMY = { DoingEmote = true, CancelEmote = true, CancelEmote2 = true, BeingLaunched = true, Freeze = true }
local IGNORE_M1 = { Counter = true, AbsoluteImmortal = true, AtomicCounter = true, HunterCounter = true, UpFrames = true, Ragdoll = true, ForceField = true, CanBringUp = true }
local DOWN_STATES = {
	[Enum.HumanoidStateType.Ragdoll] = true,
	[Enum.HumanoidStateType.FallingDown] = true,
	[Enum.HumanoidStateType.Physics] = true,
	[Enum.HumanoidStateType.Dead] = true,
}

local COLORS = {
	panel = Color3.fromRGB(18, 18, 22),
	side = Color3.fromRGB(14, 14, 18),
	card = Color3.fromRGB(24, 24, 30),
	line = Color3.fromRGB(40, 40, 48),
	text = Color3.fromRGB(232, 232, 238),
	dim = Color3.fromRGB(128, 128, 140),
	off = Color3.fromRGB(46, 46, 54),
	on = Color3.fromRGB(232, 232, 238),
	knobOn = Color3.fromRGB(18, 18, 22),
	knobOff = Color3.fromRGB(118, 118, 130),
}

-- State.
local localPlayer = playersService.LocalPlayer
local Sophy = { settings = { shove = false, consec = false, dash = false, dashScale = 1.4 }, shoveCount = 0, consecCount = 0, dashCount = 0, dead = false }
local Maid = { tasks = {} }
local Enemies = { byModel = {}, sweepAt = 0 }
local Block = { holding = false, holds = {}, pausedUntil = 0 }
local M1 = { nextAt = 0 }
local Shove = { list = {}, again = {} }
local Consec = { list = {} }
local Dash = {}
local Gui = { rows = {}, tabs = {}, statsAt = 0 }
local Config = {}
local warned = {}
local pingAt, pingValue = -1, 0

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
		warn("[sophy] " .. name .. ": " .. tostring(result))
	end
end

---The character's root part.
---@return BasePart?
local function getRoot()
	local character = localPlayer.Character
	return character and character:FindFirstChild("HumanoidRootPart")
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

---Whether we could act on this enemy: neither of us down or in a state that makes it pointless.
---@param record table
---@return boolean
local function answerable(record)
	local character = localPlayer.Character
	if not character or selfDown() or hasChild(character, IGNORE_LOCAL) then
		return false
	end

	return record.root.Parent ~= nil and record.humanoid.Health > 0 and not hasChild(record.model, IGNORE_ENEMY)
end

---Whether an enemy's swing was cut short.
---@param record table
---@return boolean
local function swingCancelled(record)
	local model = record.model
	return model:FindFirstChild("Ragdoll") ~= nil or model:FindFirstChild("Freeze") ~= nil or model:FindFirstChild("BeingLaunched") ~= nil
end

---How far an enemy is across the ground, and the way to us.
---@param record table
---@param myPos Vector3
---@return number, Vector3
local function flatOffset(record, myPos)
	local toMe = (myPos - record.root.Position) * FLAT
	return toMe.Magnitude, toMe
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

---Send something to the game's input remote.
---@param payload table
---@return boolean sent
local function send(payload)
	local character = localPlayer.Character
	local communicate = character and character:FindFirstChild("Communicate")
	if not communicate then
		return false
	end

	communicate:FireServer(payload)
	return true
end

---Every hold is owned by one swing or string, and block is down while any hold is. Block the player holds with the key
---is never pressed again or let go of from here.
---@param owner table
---@param seconds number
---@param now number
function Block.hold(owner, seconds, now)
	Block.holds[owner] = now + seconds
end

---Give up one hold.
---@param owner table
function Block.cut(owner)
	Block.holds[owner] = nil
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
		if not Block.holding and now >= Block.pausedUntil and not userInputService:IsKeyDown(BLOCK_KEY) and not selfDown() and focused() then
			Block.holding = send(PRESS)
		end
	elseif Block.holding then
		Block.holding = false
		send(RELEASE)
	end
end

---Let go of block and keep it down for a moment, so an M1 of ours can go out (the game ignores an M1 while block is up).
---Holds stay in place, and block comes back on its own when the pause is over.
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

---Drop every hold and let go of block.
function Block.reset()
	table.clear(Block.holds)
	if Block.holding then
		Block.holding = false
		send(RELEASE)
	end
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

---Send an M1. Block is let go of first whenever the player may be holding it, and picked up again after the swing if
---the key is still down.
---@param hold number how long the click is held
---@return boolean sent false when the gap after the last M1 has not passed, or we cannot act
local function sendM1(hold)
	local now = os.clock()
	local character = localPlayer.Character
	if Sophy.dead or now < M1.nextAt or not (character and character:FindFirstChild("Communicate")) or selfDown() then
		return false
	end

	M1.nextAt = now + math.max(M1_GAP, hold + 0.02)

	local blocking = userInputService:IsKeyDown(BLOCK_KEY)
	Block.pause(hold + 0.06, now, blocking or userInputService.TouchEnabled)

	send({ Goal = "LeftClick", Mobile = true })
	task.delay(hold, function()
		-- A click that was started is always finished, even if the script is gone by then.
		send({ Goal = "LeftClickRelease", Mobile = true })
	end)

	if blocking then
		task.delay(M1_RESUME, function()
			if not Sophy.dead and userInputService:IsKeyDown(BLOCK_KEY) and not userInputService:GetFocusedTextBox() then
				send(PRESS)
			end
		end)
	end

	return true
end

---How far an enemy is, or a moment from now when that is nearer (a shove lunges), and the way to us.
---@param record table
---@param myPos Vector3
---@return number, Vector3
local function shoveDistance(record, myPos)
	local toMe = (myPos - record.root.Position) * FLAT
	local velocity = record.root.AssemblyLinearVelocity * FLAT
	local ahead = (myPos - (record.root.Position + velocity * SHOVE_LOOKAHEAD)) * FLAT
	return math.min(toMe.Magnitude, ahead.Magnitude), toMe
end

---Whether a shove can be answered now: close enough, facing our way unless it is on top of us, and neither of us in a
---state that makes the M1 pointless.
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

	return answerable(record) and canM1(record)
end

---A shove was seen: it is followed until it is answered or over.
---@param record table
---@param track AnimationTrack
function Shove.seen(record, track)
	if not Sophy.settings.shove or not record.ready or not record.alive then
		return
	end

	local fresh, began = newPlay(record.shovePlays, track)
	if not fresh then
		return
	end

	local now = os.clock()
	if record.shoveAt and now - record.shoveAt < SHOVE_COOLDOWN then
		return
	end

	table.insert(Shove.list, { record = record, track = track, seenAt = began })
	Shove.step(now)
end

---A shove marker appeared in an enemy.
---@param record table
---@param marker Instance
function Shove.marked(record, marker)
	if not Sophy.settings.shove or not record.ready or not record.alive then
		return
	end

	local now = os.clock()
	if record.shoveAt and now - record.shoveAt < SHOVE_COOLDOWN then
		return
	end

	for _, item in ipairs(Shove.list) do
		if item.record == record then
			return
		end
	end

	table.insert(Shove.list, { record = record, marker = marker, seenAt = now })
	Shove.step(now)
end

---Answer the shoves being followed: the nearest first, one click at a time, and once more for a shove that was not
---stopped.
---@param now number
function Shove.step(now)
	if not Sophy.settings.shove then
		if #Shove.list > 0 or #Shove.again > 0 then
			Shove.reset()
		end

		return
	end

	for index = #Shove.list, 1, -1 do
		local item = Shove.list[index]
		local record, track = item.record, item.track
		local gone = not record.alive or not record.root.Parent or now - item.seenAt > SHOVE_LIFE
		if track and not track.IsPlaying then
			gone = true
		elseif not track and not (item.marker and item.marker.Parent) then
			gone = true
		elseif record.shoveAt and record.shoveAt >= item.seenAt then
			gone = true
		end

		if gone then
			table.remove(Shove.list, index)
		end
	end

	local root = getRoot()
	if not root or not focused() then
		return
	end

	local myPos = root.Position
	if #Shove.list > 0 and now >= M1.nextAt then
		local best, bestDistance
		for _, item in ipairs(Shove.list) do
			if shoveReady(item.record, myPos) then
				local distance = shoveDistance(item.record, myPos)
				if not best or distance < bestDistance then
					best, bestDistance = item, distance
				end
			end
		end

		if best and sendM1(SHOVE_HOLD) then
			best.record.shoveAt = now
			table.insert(Shove.again, { record = best.record, track = best.track, marker = best.marker, at = now + SHOVE_REPEAT, last = best.seenAt + SHOVE_LIFE + 0.3 })
			table.remove(Shove.list, table.find(Shove.list, best))
			Sophy.shoveCount += 1
		end
	end

	-- A shove that is still going a moment after the M1 was not stopped: swing once more.
	for index = #Shove.again, 1, -1 do
		local item = Shove.again[index]
		local record = item.record
		local going = (item.track and item.track.IsPlaying) or (item.marker and item.marker.Parent)
		if not going or not record.alive or not record.root.Parent or now > item.last then
			table.remove(Shove.again, index)
		elseif now >= item.at and now >= M1.nextAt and shoveReady(record, myPos) and sendM1(SHOVE_HOLD) then
			table.remove(Shove.again, index)
		end
	end
end

---Forget everything a shove was about to do.
function Shove.reset()
	table.clear(Shove.list)
	table.clear(Shove.again)
end

---Whether an enemy's swing may be meant for us: up close it always is, because an M1 turns toward its target while it
---swings. Further out only an enemy facing clearly away is left alone.
---@param record table
---@param toMe Vector3
---@param distance number
---@return boolean
local function meantForUs(record, toMe, distance)
	if distance <= AIM_FREE then
		return true
	end

	local look = record.root.CFrame.LookVector * FLAT
	if look.Magnitude < 0.01 or toMe.Magnitude < 0.01 then
		return true
	end

	return math.acos(math.clamp(look.Unit:Dot(toMe.Unit), -1, 1)) <= AIM_FAR
end

---A string of punches was seen: it is followed from its first frame.
---@param record table
---@param track AnimationTrack
function Consec.seen(record, track)
	if not Sophy.settings.consec or not record.ready or not record.alive then
		return
	end

	local fresh, began = newPlay(record.consecPlays, track)
	if not fresh then
		return
	end

	local now = os.clock()
	local speed = track.Speed > 0 and track.Speed or 1
	local length = track.Length > 0 and track.Length or CONSEC_FALLBACK
	table.insert(Consec.list, { record = record, track = track, holding = false, endsAt = began + length / speed, ping = pingLead(now) })

	-- Judged on the spot, so block goes up on the frame the string is seen.
	Consec.step(now)
	Block.update(now)
end

---Block the strings that are meant for us in reach, and finish the ones that are over. The hold is renewed every
---frame instead of held open, so nothing can leave block stuck down.
---@param now number
function Consec.step(now)
	if not Sophy.settings.consec then
		if #Consec.list > 0 then
			Consec.reset()
		end

		return
	end

	local root = getRoot()
	if not root then
		return
	end

	for index = #Consec.list, 1, -1 do
		local item = Consec.list[index]
		local record, track = item.record, item.track
		local over = not track.IsPlaying or now >= item.endsAt - CONSEC_LEAD
		local dead = not record.alive or not record.root.Parent or selfDown() or swingCancelled(record)
		if dead or over then
			Block.cut(item)
			table.remove(Consec.list, index)
		else
			local distance, toMe = flatOffset(record, root.Position)
			if item.holding then
				if distance > CONSEC_RANGE + RELEASE_PAST then
					item.holding = false
					Block.cut(item)
				else
					Block.hold(item, RENEW + item.ping, now)
				end
			elseif distance <= CONSEC_RANGE and meantForUs(record, toMe, distance) and answerable(record) and focused() then
				item.holding = true
				Sophy.consecCount += 1
				Block.hold(item, RENEW + item.ping, now)
			end
		end
	end
end

---Let go of every string.
function Consec.reset()
	for _, item in ipairs(Consec.list) do
		Block.cut(item)
	end

	table.clear(Consec.list)
end

---An enemy played an animation.
---@param record table
---@param track AnimationTrack
function Enemies.onTrack(record, track)
	if not track.IsPlaying then
		return
	end

	local id = animationNumber(track)
	if id == SHOVE_ID then
		Shove.seen(record, track)
	elseif id == CONSEC_ID then
		Consec.seen(record, track)
	end
end

---Follow a model in the live folder once it is ready.
---@param model Instance
function Enemies.add(model)
	if Enemies.byModel[model] or not model:IsA("Model") or playersService:GetPlayerFromCharacter(model) == localPlayer then
		return
	end

	local record = {
		model = model,
		alive = true,
		ready = false,
		connections = {},
		shovePlays = setmetatable({}, { __mode = "k" }),
		consecPlays = setmetatable({}, { __mode = "k" }),
	}

	Enemies.byModel[model] = record

	task.spawn(function()
		local humanoid = model:WaitForChild("Humanoid", 10)
		local root = model:WaitForChild("HumanoidRootPart", 10)
		if not humanoid or not root or not model.Parent or Sophy.dead or Enemies.byModel[model] ~= record then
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

		table.insert(record.connections, model.DescendantAdded:Connect(function(instance)
			if instance.Name == "Shove" then
				guard("marker", Shove.marked, record, instance)
			end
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
	if now - Enemies.sweepAt < SWEEP_EVERY or not (Sophy.settings.shove or Sophy.settings.consec) then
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
	if not live or Sophy.dead then
		warn("[sophy] the live folder was not found")
		return
	end

	for _, model in ipairs(live:GetChildren()) do
		Enemies.add(model)
	end

	connect(live.ChildAdded, Enemies.add)
	connect(live.ChildRemoved, Enemies.remove)
end

---Follow the local character's animator for side dashes.
---@param character Model
function Dash.attach(character)
	if Dash.conn then
		Dash.conn:Disconnect()
		Dash.conn = nil
	end

	Dash.reset()

	local humanoid = character:WaitForChild("Humanoid", 10)
	local animator = humanoid and humanoid:WaitForChild("Animator", 10)
	if not animator or Sophy.dead or localPlayer.Character ~= character then
		return
	end

	Dash.conn = Maid.give(animator.AnimationPlayed:Connect(function(track)
		guard("dash", Dash.seen, track)
	end))
end

---Whether a track is a side dash: a known id, or a name that says so.
---@param track AnimationTrack
---@return boolean
local function isSideDash(track)
	if DASH_IDS[animationNumber(track)] then
		return true
	end

	local name = string.lower(track.Name .. " " .. (track.Animation and track.Animation.Name or ""))
	if not string.find(name, "dash", 1, true) then
		return false
	end

	return string.find(name, "side", 1, true) ~= nil or string.find(name, "left", 1, true) ~= nil or string.find(name, "right", 1, true) ~= nil
end

---A side dash has started: watch how far it carries us.
---@param track AnimationTrack
function Dash.seen(track)
	if not Sophy.settings.dash or not isSideDash(track) then
		return
	end

	local root = getRoot()
	if not root then
		return
	end

	local now = os.clock()
	Dash.phase = "watch"
	Dash.startedAt = now
	Dash.lastAt = now
	Dash.lastPosition = root.Position
	Dash.peak = 0
	Dash.traveled = 0
	Dash.moving = false
	Dash.velocity = nil
	Dash.info = "anim " .. tostring(animationNumber(track))
end

---Forget the dash being followed.
function Dash.reset()
	Dash.phase = nil
	Dash.velocity = nil
end

---Measure the game's own dash from how the root part moves, then carry on at the same speed for the extra distance
---the slider asks for.
---@param now number
function Dash.step(now)
	local phase = Dash.phase
	if not phase then
		return
	end

	local character = localPlayer.Character
	local root = getRoot()
	if not Sophy.settings.dash or not root or selfDown() or hasChild(character, IGNORE_LOCAL) then
		return Dash.reset()
	end

	local delta = now - Dash.lastAt
	if delta < 0.001 then
		return
	end

	local position = root.Position
	local moved = Vector3.new(position.X - Dash.lastPosition.X, 0, position.Z - Dash.lastPosition.Z)
	local speed = moved.Magnitude / delta
	Dash.lastAt = now
	Dash.lastPosition = position

	if phase == "extend" then
		if now >= Dash.endsAt then
			return Dash.reset()
		end

		local current = root.AssemblyLinearVelocity
		root.AssemblyLinearVelocity = Vector3.new(Dash.velocity.X, current.Y, Dash.velocity.Z)
		return
	end

	-- The game's own push: follow it until it fades.
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	local floor = math.max(DASH_MIN_SPEED, (humanoid and humanoid.WalkSpeed or 16) * 1.5)
	if speed >= floor and delta < 0.2 then
		Dash.moving = true
		Dash.traveled = Dash.traveled + moved.Magnitude
		if speed >= Dash.peak * 0.6 then
			Dash.velocity = moved / delta
		end

		Dash.peak = math.max(Dash.peak, speed)
	end

	if not Dash.moving then
		if now - Dash.startedAt > DASH_GRACE then
			Dash.reset()
		end

		return
	end

	if speed >= math.max(Dash.peak * 0.5, floor) and now - Dash.startedAt < DASH_WINDOW then
		return
	end

	-- The push is over: the extra time is the extra distance at the speed we measured.
	local scale = Sophy.settings.dashScale
	local extra = Dash.traveled * (scale - 1) / Dash.velocity.Magnitude
	Dash.info = string.format("%s  %.0f studs", Dash.info, Dash.traveled)
	if scale <= 1.001 or extra < 0.02 then
		return Dash.reset()
	end

	Dash.phase = "extend"
	Dash.endsAt = now + math.min(extra, DASH_MAX_EXTRA)
	Sophy.dashCount = Sophy.dashCount + 1
end

---Read the saved switches.
function Config.load()
	local success, data = pcall(function()
		return httpService:JSONDecode(readfile(CONFIG_PATH))
	end)

	if success and type(data) == "table" then
		for _, key in ipairs({ "shove", "consec", "dash" }) do
			if type(data[key]) == "boolean" then
				Sophy.settings[key] = data[key]
			end
		end

		if type(data.dashScale) == "number" then
			Sophy.settings.dashScale = math.clamp(math.floor(data.dashScale * 20 + 0.5) / 20, 1, 2)
		end
	end
end

---Save the switches.
function Config.save()
	pcall(function()
		if not isfolder(FOLDER) then
			makefolder(FOLDER)
		end

		writefile(CONFIG_PATH, httpService:JSONEncode(Sophy.settings))
	end)
end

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

---A text label in the window's style.
---@param parent Instance
---@param props table
---@return TextLabel
local function label(parent, props)
	props.BackgroundTransparency = 1
	props.Font = props.Font or Enum.Font.Gotham
	props.TextXAlignment = props.TextXAlignment or Enum.TextXAlignment.Left
	props.TextYAlignment = props.TextYAlignment or Enum.TextYAlignment.Center
	return create("TextLabel", props, parent)
end

---Turn a switch on or off.
---@param name string
function Sophy.toggle(name)
	Sophy.settings[name] = not Sophy.settings[name]
	if name == "dash" then
		Dash.reset()
	end

	Config.save()
	Gui.refresh(true)
end

---A card in the grid: a name, what it does, its key and a switch. The card may carry a slider.
---@param page Frame
---@param name string
---@param title string
---@param text string
---@param keyText string
---@param column number
---@param line number
---@param slider boolean?
local function buildCard(page, name, title, text, keyText, column, line, slider)
	local card = create("Frame", { Name = name, Size = UDim2.fromOffset(CARD_WIDTH, CARD_HEIGHT), Position = UDim2.fromOffset(column * (CARD_WIDTH + 14), line * (CARD_HEIGHT + 14)), BackgroundColor3 = COLORS.card, BorderSizePixel = 0 }, page)
	corner(card, 10)
	create("UIStroke", { Color = COLORS.line, Thickness = 1, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, card)

	label(card, { Text = title, Font = Enum.Font.GothamMedium, TextColor3 = COLORS.text, TextSize = 14, Size = UDim2.new(1, -80, 0, 20), Position = UDim2.fromOffset(14, 12) })
	label(card, { Text = "key  " .. keyText, TextColor3 = COLORS.dim, TextSize = 11, Size = UDim2.new(1, -80, 0, 14), Position = UDim2.fromOffset(14, 32) })

	local pill = create("Frame", { Size = UDim2.fromOffset(40, 22), Position = UDim2.new(1, -54, 0, 14), BackgroundColor3 = COLORS.off, BorderSizePixel = 0 }, card)
	corner(pill, 11)
	local knob = create("Frame", { Size = UDim2.fromOffset(16, 16), Position = UDim2.fromOffset(3, 3), BackgroundColor3 = COLORS.knobOff, BorderSizePixel = 0 }, pill)
	corner(knob, 8)

	local area = create("TextButton", { Text = "", AutoButtonColor = false, BackgroundTransparency = 1, Size = slider and UDim2.new(1, 0, 0, 56) or UDim2.fromScale(1, 1) }, card)
	connect(area.MouseButton1Click, function()
		Sophy.toggle(name)
	end)

	Gui.rows[name] = { pill = pill, knob = knob }

	if not slider then
		label(card, { Text = text, TextColor3 = COLORS.dim, TextSize = 11, TextWrapped = true, TextYAlignment = Enum.TextYAlignment.Top, Size = UDim2.new(1, -28, 0, 32), Position = UDim2.fromOffset(14, 60) })
		return
	end

	label(card, { Text = "Length", TextColor3 = COLORS.dim, TextSize = 11, Size = UDim2.fromOffset(80, 14), Position = UDim2.fromOffset(14, 62) })
	Gui.value = label(card, { Text = "", Font = Enum.Font.GothamMedium, TextColor3 = COLORS.text, TextSize = 12, TextXAlignment = Enum.TextXAlignment.Right, Size = UDim2.fromOffset(70, 14), Position = UDim2.new(1, -84, 0, 62) })

	local track = create("Frame", { Size = UDim2.new(1, -28, 0, 6), Position = UDim2.fromOffset(14, 90), BackgroundColor3 = COLORS.off, BorderSizePixel = 0 }, card)
	corner(track, 3)
	local fill = create("Frame", { Size = UDim2.fromScale(0, 1), BackgroundColor3 = COLORS.on, BorderSizePixel = 0 }, track)
	corner(fill, 3)
	local thumb = create("Frame", { Size = UDim2.fromOffset(14, 14), AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0, 0.5), BackgroundColor3 = COLORS.on, BorderSizePixel = 0 }, track)
	corner(thumb, 7)
	Gui.slider = { fill = fill, thumb = thumb }

	local hit = create("TextButton", { Text = "", AutoButtonColor = false, BackgroundTransparency = 1, Size = UDim2.new(1, -16, 0, 28), Position = UDim2.fromOffset(8, 79) }, card)
	local sliding = false

	local function setFrom(x)
		local alpha = math.clamp((x - track.AbsolutePosition.X) / math.max(track.AbsoluteSize.X, 1), 0, 1)
		Sophy.settings.dashScale = math.floor((1 + alpha) * 20 + 0.5) / 20
		Gui.refresh(false)
	end

	connect(hit.InputBegan, function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			sliding = true
			setFrom(input.Position.X)
		end
	end)

	connect(userInputService.InputChanged, function(input)
		if sliding and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
			setFrom(input.Position.X)
		end
	end)

	connect(userInputService.InputEnded, function(input)
		if sliding and (input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch) then
			sliding = false
			Config.save()
		end
	end)
end

---Draw the switches and the slider as they are set.
---@param animate boolean
function Gui.refresh(animate)
	local info = TweenInfo.new(animate and 0.16 or 0, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	for name, row in pairs(Gui.rows) do
		local on = Sophy.settings[name]
		tweenService:Create(row.pill, info, { BackgroundColor3 = on and COLORS.on or COLORS.off }):Play()
		tweenService:Create(row.knob, info, { BackgroundColor3 = on and COLORS.knobOn or COLORS.knobOff, Position = UDim2.fromOffset(on and 21 or 3, 3) }):Play()
	end

	if Gui.slider then
		local alpha = Sophy.settings.dashScale - 1
		Gui.slider.fill.Size = UDim2.fromScale(alpha, 1)
		Gui.slider.thumb.Position = UDim2.fromScale(alpha, 0.5)
		Gui.value.Text = string.format("%.2fx", Sophy.settings.dashScale)
	end
end

---Show one tab.
---@param name string
function Gui.select(name)
	for tab, entry in pairs(Gui.tabs) do
		local on = tab == name
		entry.page.Visible = on
		entry.button.BackgroundTransparency = on and 0 or 1
		entry.button.TextColor3 = on and COLORS.text or COLORS.dim
	end
end

---Build the window.
function Gui.build()
	local screen = create("ScreenGui", { Name = "Sophy", ResetOnSpawn = false, ZIndexBehavior = Enum.ZIndexBehavior.Sibling, DisplayOrder = 999, IgnoreGuiInset = true })
	local success = pcall(function()
		screen.Parent = (gethui and gethui()) or coreGui
	end)

	if not success then
		screen.Parent = localPlayer:WaitForChild("PlayerGui")
	end

	Maid.give(screen)

	local window = create("Frame", { Name = "Window", Size = UDim2.fromOffset(WINDOW_WIDTH, WINDOW_HEIGHT), Position = UDim2.fromOffset(60, 90), BackgroundColor3 = COLORS.panel, BorderSizePixel = 0, Active = true }, screen)
	corner(window, 14)
	create("UIStroke", { Color = COLORS.line, Thickness = 1, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, window)
	Gui.window = window

	local side = create("Frame", { Name = "Side", Size = UDim2.fromOffset(SIDE_WIDTH, WINDOW_HEIGHT), BackgroundColor3 = COLORS.side, BorderSizePixel = 0 }, window)
	corner(side, 14)
	create("Frame", { Size = UDim2.new(0, 14, 1, 0), Position = UDim2.new(1, -14, 0, 0), BackgroundColor3 = COLORS.side, BorderSizePixel = 0 }, side)
	create("Frame", { Size = UDim2.new(0, 1, 1, 0), Position = UDim2.new(1, -1, 0, 0), BackgroundColor3 = COLORS.line, BorderSizePixel = 0 }, window).Position = UDim2.fromOffset(SIDE_WIDTH - 1, 0)

	local header = create("Frame", { Name = "Header", Size = UDim2.new(1, 0, 0, 64), BackgroundTransparency = 1, Active = true }, window)
	label(header, { Text = "Sophy", Font = Enum.Font.GothamMedium, TextColor3 = COLORS.text, TextSize = 18, Size = UDim2.fromOffset(100, 64), Position = UDim2.fromOffset(22, 0) })
	label(header, { Text = "v" .. VERSION, TextColor3 = COLORS.dim, TextSize = 11, Size = UDim2.fromOffset(40, 64), Position = UDim2.fromOffset(SIDE_WIDTH - 50, 0) })

	-- Tabs down the left side, and one page for each.
	Gui.tabs = {}
	for index, name in ipairs(TABS) do
		local button = create("TextButton", { Name = name, Text = name, Font = Enum.Font.GothamMedium, TextSize = 13, TextColor3 = COLORS.dim, AutoButtonColor = false, BackgroundColor3 = COLORS.off, BackgroundTransparency = 1, BorderSizePixel = 0, Size = UDim2.fromOffset(SIDE_WIDTH - 28, 34), Position = UDim2.fromOffset(14, 68 + (index - 1) * 40) }, window)
		corner(button, 8)

		local page = create("Frame", { Name = name .. "Page", BackgroundTransparency = 1, Visible = false, Size = UDim2.new(1, -(SIDE_WIDTH + 40), 1, -96), Position = UDim2.fromOffset(SIDE_WIDTH + 20, 76) }, window)
		label(page, { Text = name, Font = Enum.Font.GothamMedium, TextColor3 = COLORS.text, TextSize = 16, Size = UDim2.fromOffset(200, 24), Position = UDim2.fromOffset(0, -48) })
		Gui.tabs[name] = { button = button, page = page }

		connect(button.MouseButton1Click, function()
			Gui.select(name)
		end)
	end

	buildCard(Gui.tabs.Combat.page, "shove", "Shove M1", "Cuts an enemy's shove with an M1.", "[", 0, 0)
	buildCard(Gui.tabs.Combat.page, "consec", "Consecutive Block", "Holds block through their punch string.", "]", 1, 0)
	buildCard(Gui.tabs.Movement.page, "dash", "Side Dash Booster", "", ";", 0, 0, true)

	Gui.stats = label(window, { Text = "", TextColor3 = COLORS.dim, TextSize = 11, TextWrapped = true, TextYAlignment = Enum.TextYAlignment.Top, Size = UDim2.fromOffset(SIDE_WIDTH - 28, 64), Position = UDim2.fromOffset(18, WINDOW_HEIGHT - 134) })
	label(window, { Text = "Right Shift  menu\nDelete  unload", TextColor3 = COLORS.dim, TextSize = 11, TextYAlignment = Enum.TextYAlignment.Top, Size = UDim2.fromOffset(SIDE_WIDTH - 28, 30), Position = UDim2.fromOffset(18, WINDOW_HEIGHT - 58) })

	-- Drag by the header.
	local dragging, dragStart, startPosition
	connect(header.InputBegan, function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 then
			dragging, dragStart, startPosition = true, input.Position, window.Position
		end
	end)

	connect(userInputService.InputChanged, function(input)
		if dragging and input.UserInputType == Enum.UserInputType.MouseMovement then
			local delta = input.Position - dragStart
			window.Position = UDim2.fromOffset(startPosition.X.Offset + delta.X, startPosition.Y.Offset + delta.Y)
		end
	end)

	connect(userInputService.InputEnded, function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 then
			dragging = false
		end
	end)

	Gui.select("Combat")
	Gui.refresh(false)
end

---Keep the counts in the window current.
---@param now number
function Gui.tick(now)
	if now - Gui.statsAt < 0.25 or not Gui.stats then
		return
	end

	Gui.statsAt = now
	Gui.stats.Text = string.format("shove  %d\nconsecutive  %d\nside dash  %d\n%s", Sophy.shoveCount, Sophy.consecCount, Sophy.dashCount, Dash.info or "")
end

---Unload: let go of everything and remove the window.
function Sophy.detach()
	if Sophy.dead then
		return
	end

	Sophy.dead = true
	Shove.reset()
	Consec.reset()
	Dash.reset()
	Block.reset()
	Maid.clean()
	for model in pairs(Enemies.byModel) do
		Enemies.remove(model)
	end

	if shared.Sophy == Sophy then
		shared.Sophy = nil
	end
end

---Bind the keys.
local function bindKeys()
	connect(userInputService.InputBegan, function(input)
		if userInputService:GetFocusedTextBox() then
			return
		end

		local key = input.KeyCode
		if key == MENU_KEY then
			Gui.window.Visible = not Gui.window.Visible
		elseif key == SHOVE_KEY then
			Sophy.toggle("shove")
		elseif key == CONSEC_KEY then
			Sophy.toggle("consec")
		elseif key == DASH_KEY then
			Sophy.toggle("dash")
		elseif key == PANIC_KEY then
			Sophy.detach()
		end
	end)
end

---One frame of work. Each part runs in its own guard, and block is updated last so that nothing can leave it stuck.
local function onStep()
	local now = os.clock()
	guard("sweep", Enemies.sweep, now)
	guard("shove", Shove.step, now)
	guard("consecutive", Consec.step, now)
	guard("dash", Dash.step, now)
	guard("hold", Block.update, now)
	guard("window", Gui.tick, now)
end

---@param error string
local function onInitializeError(error)
	warn("[sophy] failed to start")
	warn(error)
	warn(debug.traceback())
	Sophy.detach()
end

local function initializeScript()
	if not game:IsLoaded() then
		game.Loaded:Wait()
	end

	Config.load()
	Gui.build()
	bindKeys()
	shared.Sophy = Sophy

	task.spawn(Enemies.start)

	connect(localPlayer.CharacterAdded, function(character)
		Dash.attach(character)
	end)

	if localPlayer.Character then
		task.spawn(Dash.attach, localPlayer.Character)
	end

	connect(runService.Heartbeat, onStep)
end

xpcall(initializeScript, onInitializeError)
