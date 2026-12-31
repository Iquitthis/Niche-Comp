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
local statsService = game:GetService("Stats")

-- Constants.
local CONFIG_FOLDER = "Kami"
local CONFIG_PATH = "Kami/config.json"
local BLOCK_KEY = Enum.KeyCode.F
local PRESS = { Goal = "KeyPress", Key = BLOCK_KEY }
local RELEASE = { Goal = "KeyRelease", Key = BLOCK_KEY }
local LEARN_ROWS = 9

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
-- are still watched, the aim cone (widened by how much of the view our body fills, never past the maximum) and how wide
-- it is up close, how far in front of us an enemy must be, how near counts as overlapping, how far past the range a held
-- block lasts, how long a track may stop before its end and still count as cut short, how long a marker's hold is
-- renewed for and the longest a marker swing is followed, how long a swing lasts when its track does not say, the most
-- the ping adds to a hold and how far ahead positions are read.
local FLAT = Vector3.new(1, 0, 1)
local SYNC = 1
local SLACK = 10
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
local M1_GAP = 0.12
local M1_RESUME = 0.26
local CONSEC_ID = 10466974800
local CONSEC_RANGE = 8.382
local CONSEC_FALLBACK = 1
local FACE_BIND = "KamiFace"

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
	range = 12,
	holdTail = 40,
	shoveM1 = false,
	shoveFace = true,
	shoveDelay = 0,
	consecBlock = false,
	consecLead = 50,
	learn = false,
	autoBlockKey = "V",
	menuKey = "RightShift",
	blockAnimations = {},
	ignoreAnimations = {},
}

-- State.
local localPlayer = playersService.LocalPlayer
local state = {
	warnedAt = {},
	dead = false,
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

	-- Carry over animations tagged in older versions.
	for _, legacyKey in ipairs({ "m1Animations", "uppercutAnimations" }) do
		if type(decoded[legacyKey]) == "table" then
			for id in pairs(decoded[legacyKey]) do
				settings.blockAnimations[id] = true
			end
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

local pushLearn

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
local Consec = { list = {}, count = 0 }
local AutoBlock = { list = {}, count = 0 }
local Enemies = { byModel = {}, syncAt = 0 }
local pingAt, pingValue = -1, 0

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
	if now - (state.warnedAt[name] or 0) > 5 then
		state.warnedAt[name] = now
		warn("[kami] " .. name .. ": " .. tostring(message))
	end
end

---Press or release a key through the remote the game listens to, on our own character.
---@param payload table
---@return boolean
local function send(payload)
	local character = localPlayer.Character
	local communicate = character and character:FindFirstChild("Communicate")
	if not communicate then
		return false
	end

	communicate:FireServer(payload)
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

---Whether an animation is an M1 swing or an M1 uppercut: the ones the game is known for, plus any the player tagged.
---Animations the player chose to ignore never count.
---@param id string
---@return boolean
local function isM1Animation(id)
	if settings.ignoreAnimations[id] then
		return false
	end

	if settings.blockAnimations[id] then
		return true
	end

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

---Whether a track is a one-shot action rather than movement, idle or an emote loop. Only used to keep the Learn list
---readable.
---@param track AnimationTrack
---@return boolean
local function isActionTrack(track)
	if track.Looped then
		return false
	end

	local priority = track.Priority
	return priority == Enum.AnimationPriority.Action
		or priority == Enum.AnimationPriority.Action2
		or priority == Enum.AnimationPriority.Action3
		or priority == Enum.AnimationPriority.Action4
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

---Whether a blow from this enemy can be stopped by blocking and is meant for us: in front of us, aimed at us (the cone
---widens with how much of the view our body fills), at this distance. While we move the facing the server has is older
---than ours and the enemy's aim is stale by the time the blow lands, so both tests give a little.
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
---replication adds: the nearer of the two distances, and the ground vector from the enemy to us, now and then.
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

	local settle = settings.holdTail / 1000 + item.ping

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
		and (blockAimed(record, toNow, myLook, toNow.Magnitude, moving) or (moving and blockAimed(record, toLater, myLook, toLater.Magnitude, true)))
	if aimed and answerable(record) and not (isrbxactive and not isrbxactive()) then
		item.holding = true
		item.holdAt = now
		AutoBlock.count += 1

		if state.lastBlock then
			state.lastBlock.Text = string.format("%s  |  %d blocked", record.model.Name, AutoBlock.count)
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
	item.range = settings.range
	if track then
		local speed = track.Speed > 0 and track.Speed or 1
		local length = track.Length > 0 and track.Length or FALLBACK
		item.endsAt = now - track.TimePosition / speed + length / speed
	else
		item.endsAt = now + MARKER_MAX
	end

	table.insert(AutoBlock.list, item)

	-- Judged on the spot, so the block goes up on the frame the swing is seen.
	local root = getRoot()
	if not root then
		return
	end

	local myLook = root.CFrame.LookVector * FLAT
	local myVelocity = root.AssemblyLinearVelocity * FLAT
	if blockJudge(item, now, root.Position, myLook, myVelocity) then
		table.remove(AutoBlock.list, table.find(AutoBlock.list, item))
	end
end

---An enemy played an animation: an M1 swing or an M1 uppercut is followed.
---@param record table
---@param track AnimationTrack
---@param id string
function AutoBlock.onTrack(record, track, id)
	if not settings.autoBlock or not record.ready or not record.alive or record.blockDone[track] or not track.IsPlaying then
		return
	end

	if not isM1Animation(id) then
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
	if not settings.autoBlock or not record.ready or not record.alive then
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
	local myLook = root.CFrame.LookVector * FLAT
	local myVelocity = root.AssemblyLinearVelocity * FLAT
	for index = #AutoBlock.list, 1, -1 do
		if blockJudge(AutoBlock.list[index], now, myPos, myLook, myVelocity) then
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
	if state.dead or now < M1.nextAt or not (character and character:FindFirstChild("Communicate")) or selfDown() then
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
			if not state.dead and userInputService:IsKeyDown(BLOCK_KEY) and not userInputService:GetFocusedTextBox() then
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
local function shoveTurn(record)
	if not settings.shoveFace then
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

	if state.shoveStat then
		state.shoveStat.Text = string.format("%d answered  |  %d ms", Shove.count, math.floor((os.clock() - best.seenAt) * 1000 + 0.5))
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
	if not settings.shoveM1 or not record.ready or not record.alive or tonumber(id) ~= SHOVE_ID or record.shoveDone[track] then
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
	table.insert(Shove.list, { record = record, track = track, seenAt = seenAt, dueAt = seenAt + settings.shoveDelay / 1000 })
	shoveNow()
end

---A shove marker is in the enemy: it appeared just now, or it is found there by the scan. It is followed for as long as
---it is there. If the animation already queued this shove, or this marker was answered, nothing happens.
---@param record table
---@param marker Instance
function Shove.onMarker(record, marker)
	if not settings.shoveM1 or not record.ready or not record.alive or record.shoveDone[marker] then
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
	if not settings.consecBlock or not record.ready or not record.alive or tonumber(id) ~= CONSEC_ID or record.consecDone[track] then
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
	if not settings.consecBlock then
		if #Consec.list > 0 then
			Consec.reset()
		end

		return
	end

	local myPos = root.Position
	local myLook = root.CFrame.LookVector * FLAT
	local myVelocity = root.AssemblyLinearVelocity * FLAT

	for index = #Consec.list, 1, -1 do
		local item = Consec.list[index]
		local record, track = item.record, item.track
		local over = not track.IsPlaying or now >= item.endsAt - settings.consecLead / 1000
		local dead = not record.alive or not record.root.Parent or selfDown() or swingCancelled(record)
		if dead or over then
			if item.holding then
				consecRelease(item)
			end

			table.remove(Consec.list, index)
		else
			local distance, toNow, toLater = threatGeometry(record, myPos, myVelocity, item.endsAt - now, item.ping)
			if item.holding then
				if distance > CONSEC_RANGE + RELEASE_PAST then
					item.holding = false
					consecRelease(item)
				else
					Block.hold(item, MARKER_RENEW + item.ping, now)
				end
			else
				local moving = myVelocity.Magnitude > MOVING or record.root.AssemblyLinearVelocity.Magnitude > MOVING * 2
				local aimed = distance <= CONSEC_RANGE
					and (blockAimed(record, toNow, myLook, toNow.Magnitude, moving) or (moving and blockAimed(record, toLater, myLook, toLater.Magnitude, true)))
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

---Hand an animation an enemy is playing to every feature that wants it.
---@param record table
---@param track AnimationTrack
local function dispatchTrack(record, track)
	if not track.IsPlaying then
		return
	end

	local id = getAnimationId(track)
	if not id then
		return
	end

	AutoBlock.onTrack(record, track, id)
	Shove.onTrack(record, track, id)
	Consec.onTrack(record, track, id)
end

---Read every enemy near enough once, and find the swings, shoves and strings nothing announced.
---@param now number
---@param myPos Vector3
local function scan(now, myPos)
	local wantBlock, wantShove = settings.autoBlock, settings.shoveM1
	if not (wantBlock or wantShove or settings.consecBlock) then
		return
	end

	Enemies.sync(now)

	local reach = math.max(settings.range, SHOVE_RANGE, CONSEC_RANGE) + SLACK
	for _, record in pairs(Enemies.byModel) do
		if record.ready and record.alive and record.root.Parent and isNear(record, myPos, reach) then
			for _, track in ipairs(record.source:GetPlayingAnimationTracks()) do
				dispatchTrack(record, track)
			end

			if wantBlock then
				local marker = record.model:FindFirstChild("M1ing")
				record.m1ing = marker
				if marker then
					AutoBlock.onMarker(record, marker)
				end
			end

			if wantShove then
				local marker = record.model:FindFirstChild("Shove", true)
				if marker then
					Shove.onMarker(record, marker)
				end
			end
		end
	end
end

---One pass of every feature: find, judge, answer, and keep block in step with the holds.
---@param now number
local function combatStep(now)
	faceApply()

	if not settings.autoBlock and #AutoBlock.list > 0 then
		AutoBlock.reset()
	end

	if not settings.shoveM1 and (#Shove.list > 0 or #Shove.again > 0) then
		Shove.reset()
	end

	local root = getRoot()
	if not root then
		return
	end

	local myPos = root.Position
	scan(now, myPos)
	AutoBlock.judge(now, root)

	if settings.shoveM1 then
		Shove.answer(now, myPos)
		Shove.repeatPass(now, myPos)
	end

	Consec.judge(now, root)
	Block.update(now)
end

---Show an enemy animation in the Learn tab.
---@param record table
---@param track AnimationTrack
local function learnTrack(record, track)
	if not isActionTrack(track) then
		return
	end

	local id = getAnimationId(track)
	if id then
		pushLearn(record.model.Name, id, track.Name)
	end
end

---Listen to one fighter.
---@param model Instance
function Enemies.add(model)
	if state.dead or Enemies.byModel[model] or not model:IsA("Model") or model == localPlayer.Character then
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
		if state.dead or Enemies.byModel[model] ~= record or not humanoid or not root then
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

				if settings.learn then
					guard("learn", learnTrack, record, track)
				end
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
		if state.dead or not live then
			return
		end

		Enemies.live = live
		for _, model in ipairs(live:GetChildren()) do
			Enemies.add(model)
		end

		table.insert(state.connections, live.ChildAdded:Connect(Enemies.add))
		table.insert(state.connections, live.ChildRemoved:Connect(Enemies.remove))
	end)
end

---Run the auto block once per frame.
local function onStep()
	guard("combat", combatStep, os.clock())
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

---Add a read-only value row.
local function addInfo(page, text, initial)
	local row = createRow(page, text)
	return create("TextLabel", {
		Size = UDim2.new(0, 220, 0, 38),
		Position = UDim2.new(1, -232, 0, 0),
		BackgroundTransparency = 1,
		Text = initial,
		TextColor3 = COLORS.muted,
		TextXAlignment = Enum.TextXAlignment.Right,
		TextTruncate = Enum.TextTruncate.AtEnd,
		Font = Enum.Font.Gotham,
		TextSize = 12,
	}, row)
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
	local number = tonumber(id)
	local tag = ""
	local color = COLORS.panel

	if settings.ignoreAnimations[id] then
		tag = "[IGNORED]  "
		color = COLORS.uppercut
	elseif settings.blockAnimations[id] then
		tag = "[BLOCK]  "
		color = COLORS.m1
	elseif number and UPPERCUT_IDS[number] then
		tag = "[M1 UPPERCUT]  "
		color = COLORS.m1
	elseif number and M1_IDS[number] then
		tag = "[M1]  "
		color = COLORS.m1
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
		settings.ignoreAnimations[id] = nil
		settings.blockAnimations[id] = not settings.blockAnimations[id] or nil
		renderLearnRow(entry)
		saveSettings()
	end)

	button.MouseButton2Click:Connect(function()
		settings.blockAnimations[id] = nil
		settings.ignoreAnimations[id] = not settings.ignoreAnimations[id] or nil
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
		Text = "Kami  v0.5",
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
	addKeybind(combat, "Auto Block Keybind", "autoBlockKey")
	state.lastBlock = addInfo(combat, "Last Block", "none yet")
	addHeader(combat, "SHOVE M1")
	addToggle(combat, "Enabled", "shoveM1")
	addToggle(combat, "Face Enemy", "shoveFace")
	addSlider(combat, "Delay", "shoveDelay", 0, 150, 5, "ms")
	state.shoveStat = addInfo(combat, "Last Shove", "none yet")
	addHeader(combat, "CONSECUTIVE BLOCK")
	addToggle(combat, "Enabled", "consecBlock")
	addSlider(combat, "Unblock Lead", "consecLead", 0, 200, 5, "ms")

	local tuning = addTab("Tuning")
	addHeader(tuning, "AUTO BLOCK")
	addSlider(tuning, "Range", "range", 5, 30, 1, " studs")
	addSlider(tuning, "Hold", "holdTail", 0, 150, 5, "ms")

	local learn = addTab("Learn")
	addHeader(learn, "Left click = always block  |  Right click = ignore  |  Click again to clear")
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
	state.dead = true
	AutoBlock.reset()
	Shove.reset()
	Consec.reset()
	Block.reset(true)

	for model in pairs(Enemies.byModel) do
		Enemies.remove(model)
	end

	for _, connection in ipairs(state.connections) do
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
	Enemies.start()

	-- A new character starts with nothing held.
	table.insert(state.connections, localPlayer.CharacterRemoving:Connect(function()
		AutoBlock.reset()
		Shove.reset()
		Consec.reset()
		Block.reset(false)
	end))

	table.insert(state.connections, runService.Stepped:Connect(onStep))
	table.insert(state.connections, runService.Heartbeat:Connect(onStep))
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
