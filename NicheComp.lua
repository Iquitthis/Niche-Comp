-- Sophy. A small combat helper for The Strongest Battlegrounds: it answers an enemy's shove with an M1, blocks an
-- enemy's consecutive punches and M1s, and learns from the hits it takes when each M1 lands. Nothing needs to be set up.
-- The switches and their keys are all there is.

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
local VERSION = "1.9"
local FOLDER = "Sophy"
local CONFIG_PATH = FOLDER .. "/config.json"
local BRAIN_PATH = FOLDER .. "/brain.json"
local MENU_KEY = Enum.KeyCode.RightShift
local SHOVE_KEY = Enum.KeyCode.LeftBracket
local CONSEC_KEY = Enum.KeyCode.RightBracket
local DASH_KEY = Enum.KeyCode.Semicolon
local DASH_INPUT = Enum.KeyCode.Q
local BLOCK_TOGGLE_KEY = Enum.KeyCode.Quote
local LEARN_KEY = Enum.KeyCode.BackSlash
local VISION_KEY = Enum.KeyCode.Period
local FRONT_KEY = Enum.KeyCode.Slash
local PANIC_KEY = Enum.KeyCode.Delete
local BLOCK_KEY = Enum.KeyCode.F
local PRESS = { Goal = "KeyPress", Key = BLOCK_KEY }
local RELEASE = { Goal = "KeyRelease", Key = BLOCK_KEY }
local FLAT = Vector3.new(1, 0, 1)

-- The animations: the game's shove and its string of consecutive punches.
local SHOVE_ID = 10471336737
local CONSEC_ID = 10466974800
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

-- M1 Block: when each swing lands after it starts (measured), how long before that block goes up, how long after it
-- stays, the reach it is answered in, and the landing time assumed for a swing that has not been measured.
local HIT_TIMES = {
	[10469493270] = 0.185,
	[10469630950] = 0.166,
	[10469639222] = 0.241,
	[10469643643] = 0.183,
}
local SWING_LEAD = 0.12
local SWING_TAIL = 0.06
local SWING_RANGE = 12
local SWING_FALLBACK = 0.24
local DASH_IDS = { [10480793962] = true, [10480796021] = true }

-- Side Dash Booster: the least flat speed that counts as the dash pushing us, how long to wait for it to start, and
-- the most extra time it may be carried on for.
local DASH_MIN_SPEED = 22
local DASH_WINDOW = 1.2
local DASH_GRACE = 0.6
local DASH_MAX_EXTRA = 0.6

-- Brain: the hits that get through teach when each M1 lands. The least damage that counts as an M1 hit, the most an
-- unknown animation may do and still be taken for one, the swing ages (in animation seconds) a hit may belong to, how far
-- away its enemy may be, how much nearer than the next enemy it must be, how many samples are kept per animation, how
-- many samples an animation needs before its estimate is trusted, how much an estimate leans on a measured time (as if
-- it were this many samples), the room left around an estimate (least, most, and while it is new), and how an unknown
-- animation is taken in (samples, how far they may differ in time and in damage) or thrown out (samples, spread).
local BRAIN_MIN_DAMAGE = 1.5
local BRAIN_MAX_DAMAGE = 5.5
local BRAIN_MIN_AGE = 0.08
local BRAIN_MAX_AGE = 0.7
local BRAIN_RANGE = 14
local BRAIN_RIVAL = 3
local BRAIN_SAMPLES = 15
local BRAIN_TRUST = 3
local BRAIN_PRIOR = 4
local BRAIN_MARGIN_MIN = 0.015
local BRAIN_MARGIN_MAX = 0.1
local BRAIN_MARGIN_NEW = 0.05
local BRAIN_PROMOTE = 4
local BRAIN_SPREAD = 0.06
local BRAIN_DAMAGE_SPREAD = 1.5
local BRAIN_REJECT = 6
local BRAIN_REJECT_SPREAD = 0.15
local BRAIN_KEEP_FOR = 1.2
local BRAIN_SAVE_EVERY = 5
local BRAIN_LENGTH_MIN = 0.25
local BRAIN_LENGTH_MAX = 1
-- Adapting while it plays: a block that came up (or went down) too near the hit moves the lead (or the tail) one step,
-- and an animation that misses gets more room of its own. Each swing that is blocked with nothing landing gives some of
-- it back. The least time block must have been up at the damage to count as in time (a block up for 63 ms still took the
-- hit in the log), the largest the lead and tail may be moved, and the step and the give-back of each.
local BRAIN_PRESS_MIN = 0.09
local BRAIN_BIAS_MAX = 0.08
local BRAIN_BIAS_STEP = 0.012
local BRAIN_BIAS_BACK = 0.002
local BRAIN_EXTRA_STEP = 0.02
local BRAIN_EXTRA_BACK = 0.004
local BRAIN_RANGE_MAX = 8
local BRAIN_RANGE_STEP = 1.5
local BRAIN_RANGE_BACK = 0.05
-- The overlay: how far from us an enemy still gets a tag, the width of its bar, how many lines of events the corner shows
-- and for how long, and the colours of the bar.
local VISION_RANGE = 45
local VISION_BAR = 130
local VISION_EVENTS = 7
local VISION_EVENT_KEEP = 9
local VISION_GREEN = Color3.fromRGB(90, 225, 125)
local VISION_YELLOW = Color3.fromRGB(245, 205, 75)
local VISION_RED = Color3.fromRGB(240, 95, 95)
local VISION_BLUE = Color3.fromRGB(115, 175, 255)
local VISION_ORANGE = Color3.fromRGB(245, 155, 65)
local VISION_CYAN = Color3.fromRGB(90, 200, 235)
local TONES = { good = "5ae17d", warn = "f5cd4b", bad = "f05f5f", info = "b8b8c4" }
-- Learning dashes: an animation an enemy plays that is followed by a fast, sustained run across the ground is a dash, and
-- the way it runs against the way the dasher faces says which kind. The speed that counts, how long it must last, how
-- much of the motion must lie along the facing (front or back) or across it (side), the votes kept for each animation,
-- the votes before it is taken in and the share of them that must agree, the share under which it is given up again, and
-- how long one play is watched.
local MOVE_SPEED = 26
local MOVE_TELEPORT = 300
local MOVE_SUSTAIN = 0.06
local MOVE_ALIGN = 0.6
local MOVE_VOTES = 8
local MOVE_MIN_VOTES = 3
local MOVE_AGREE = 0.75
local MOVE_DOUBT = 0.6
local MOVE_WATCH = 0.7
local MOVE_RANGE = 35
local MOVE_LENGTH_MAX = 1.6
local MOVE_LENGTH_MIN = 0.12
local MOVE_MAX_WATCHED = 24
-- Front Dash Block: how far away a dasher still counts, the speed of one that is coming at us, how much of it must be
-- toward us and the way it faces, the shortest and longest block is held, the renewal of a hold while the dasher keeps
-- moving, the speed under which the dash is over, and the pause before the same enemy can start another.
local FRONT_RANGE = 25
local FRONT_SPEED = 30
local SIDE_RANGE = 20
local SIDE_CLOSING = 0.2
local SIDE_AWAY = -0.3
local SIDE_MIN = 0.15
local SIDE_MAX = 0.8
local FRONT_END_SPEED = 20
local FRONT_CLOSING = 0.75
local FRONT_FACING = 0.6
local FRONT_AIMED = 0.6
local FRONT_MIN = 0.12
local FRONT_MAX = 1.2
local FRONT_RENEW = 0.12
local FRONT_COOLDOWN = 0.6
local FRONT_SLACK = 0.05
-- Sharper learning: a sample this far (in animation seconds) from the animation's own median, once it has enough samples of
-- its own, is a hit credited to the wrong swing and is left out; every animation also keeps a lead and a tail of its own,
-- of which the shared ones take only a part; and the speed that counts as a dash follows the dashes that were seen.
local BRAIN_OUTLIER = 0.08
local BRAIN_OUTLIER_MIN = 4
local BRAIN_ID_BIAS_MAX = 0.06
local BRAIN_GLOBAL_SHARE = 0.5
local BRAIN_CONFIDENT = 8
local MOVE_FLOOR_MIN = 16
local MOVE_FLOOR_MAX = 40
local MOVE_FLOOR_SHARE = 0.6
local MOVE_SPEEDS = 16
local BRAIN_LIST_LINES = 15
-- Reading the fight. Aim: block is not held for a swing that is aimed somewhere else, once enough hits have shown how an enemy
-- faces when its swings do land (from as near as AIM_FREE it is always held for). Pierce: an animation that keeps landing
-- through block that was up in time while we faced it is not blockable, and is not held for (every PIERCE_PROBE-th swing
-- is blocked anyway, to find out if it still is). Bait: an enemy who cancels many of his swings gets block later.
local AIM_KEEP = 20
local AIM_MIN = 8
local AIM_SLACK = 0.1
local AIM_FREE = 9
local PIERCE_KEEP = 6
local PIERCE_MIN = 3
local PIERCE_SHARE = 0.75
local PIERCE_DOUBT = 0.5
local PIERCE_FACED = 0.3
local PIERCE_PROBE = 5
local BAIT_MIN = 6
local BAIT_RATE = 0.3
local BAIT_LEAD_CUT = 0.5
local BAIT_KEEP = 30
-- Consecutive Block reads only what is in front of it this frame, nothing ahead of us or the enemy: a string is blocked
-- from the first frame it is seen and for as long as the enemy is within reach right now, so walking into a string that
-- is already going blocks it the frame we are in reach. The reach starts at CONSEC_RANGE; a string that hits us from
-- outside it widens it (by how far out it hit, plus a pad, up to a limit) and every string that is blocked clean gives a
-- little back. Block is let go of once the enemy is CONSEC_RELEASE past the reach. An enemy on another level (further up or down than CONSEC_VERTICAL) is not in reach. A string that
-- outruns its length by CONSEC_CAP is let go of whatever the track says.
local CONSEC_BONUS_MAX = 4
local CONSEC_BONUS_PAD = 0.4
local CONSEC_BONUS_BACK = 0.05
local CONSEC_VERTICAL = 12
local CONSEC_CAP = 1.5
local CONSEC_RELEASE = 2.5
-- Front dash training: while M1 Block is on (and the brain is learning) front dashes are blocked too, so the brain can see
-- how each one goes. How long after a blocked dash an enemy's hit still counts as caused by it, how near he must be, how
-- much the hold grows when one lands (up to a limit) and how much it gives back when none does, and how many blocked dashes
-- it takes before training is done and Front Dash Block has what it needs.
local FRONT_AFTER = 0.4
local FRONT_HURT_RANGE = 14
local FRONT_SLACK_STEP = 0.02
local FRONT_SLACK_BACK = 0.004
local FRONT_SLACK_MAX = 0.15
local FRONT_GRAD = 8
local BRAIN_PRIORITIES = {
	[Enum.AnimationPriority.Action] = true,
	[Enum.AnimationPriority.Action2] = true,
	[Enum.AnimationPriority.Action3] = true,
	[Enum.AnimationPriority.Action4] = true,
}

-- The window.
local WINDOW_WIDTH = 600
local WINDOW_HEIGHT = 480
local SIDE_WIDTH = 160
local CARD_WIDTH = 190
local CARD_HEIGHT = 112
local TABS = { "Combat", "Movement", "Vision", "Brain" }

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
local Sophy = { settings = { shove = false, consec = false, dash = false, dashScale = 1.4, block = false, learn = true, vision = false, front = false, train = true, rings = true }, blockCount = 0, shoveCount = 0, consecCount = 0, dashCount = 0, frontCount = 0, dead = false }
local Maid = { tasks = {} }
local Enemies = { byModel = {}, sweepAt = 0 }
local Block = { holding = false, holds = {}, pausedUntil = 0 }
local M1 = { nextAt = 0 }
local Shove = { list = {}, again = {} }
local Consec = { list = {} }
local Dash = {}
local Swings = { list = {} }
local Brain = { samples = {}, damages = {}, found = {}, rejected = {}, extra = {}, idLead = {}, idTail = {}, aimDots = {}, consecBonus = 0, frontSlack = 0, frontBlocks = 0, outcomes = {}, unblockable = {}, probes = {}, baits = {}, dashSpeeds = {}, outliers = 0, dashes = {}, dashVotes = {}, dashTimes = {}, recent = {}, hits = 0, promoted = 0, adapted = 0, leadBias = 0, tailBias = 0, rangeBonus = 0, dirty = false, saveAt = 0 }
local dashBroken
local Moves = { list = {} }
local Front = { list = {}, recent = {} }
local Vision = { tags = {}, events = {}, textAt = 0 }
local Keys = { shove = SHOVE_KEY, consec = CONSEC_KEY, block = BLOCK_TOGGLE_KEY, learn = LEARN_KEY, front = FRONT_KEY, train = Enum.KeyCode.Comma, vision = VISION_KEY, rings = false, dash = DASH_KEY }
local KEY_FEATURES = { "shove", "consec", "block", "learn", "front", "train", "vision", "rings", "dash" }
local Gui = { rows = {}, tabs = {}, chips = {}, statsAt = 0 }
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
	table.insert(Consec.list, { record = record, track = track, holding = false, began = began, endsAt = began + length / speed * CONSEC_CAP + 0.2, ping = pingLead(now) })

	-- Judged on the spot, so block goes up on the frame the string is seen.
	Consec.step(now)
	Block.update(now)
end

---How far from an enemy a string of his can hit us right now.
---@return number
local function consecReach()
	return CONSEC_RANGE + (Sophy.settings.learn and Brain.consecBonus or 0)
end

---Block the strings that are in reach, and finish the ones that are over. The hold is renewed every frame instead of
---held open, so nothing can leave block stuck down.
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

	local reach = consecReach()
	for index = #Consec.list, 1, -1 do
		local item = Consec.list[index]
		local record, track = item.record, item.track
		local finished = not track.IsPlaying or (track.Length > 0 and track.TimePosition >= track.Length - CONSEC_LEAD)
		local dead = not record.alive or not record.root.Parent or selfDown() or swingCancelled(record) or now >= item.endsAt
		if dead or finished then
			if finished and not dead and item.engaged and not item.hurt and Sophy.settings.learn then
				Brain.consecBonus = math.max(0, Brain.consecBonus - CONSEC_BONUS_BACK)
				Brain.dirty = true
			end

			Block.cut(item)
			table.remove(Consec.list, index)
		else
			local distance, toMe = flatOffset(record, root.Position)
			item.distance = distance
			if item.holding then
				if distance > reach + CONSEC_RELEASE then
					item.holding = false
					Block.cut(item)
				else
					Block.hold(item, RENEW + item.ping, now)
				end
			elseif distance <= reach and math.abs(record.root.Position.Y - root.Position.Y) <= CONSEC_VERTICAL and meantForUs(record, toMe, distance) and answerable(record) and focused() then
				item.holding = true
				item.engaged = true
				Sophy.consecCount += 1
				Block.hold(item, RENEW + item.ping, now)
			end
		end
	end
end

---We lost health while a string was going: if block was not up and the enemy was further out than the reach, it hit from
---outside it, and the reach grows to where it hit.
---@param drop number
---@param now number
function Consec.hurt(drop, now)
	if not Sophy.settings.consec or not Sophy.settings.learn or drop < BRAIN_MIN_DAMAGE or #Consec.list == 0 then
		return
	end

	local root = getRoot()
	if not root then
		return
	end

	local nearest
	for _, item in ipairs(Consec.list) do
		local record = item.record
		if record.alive and record.root.Parent then
			local distance = flatOffset(record, root.Position)
			if not nearest or distance < nearest.distance then
				nearest = { item = item, distance = distance }
			end
		end
	end

	if not nearest or Block.holding then
		return
	end

	nearest.item.hurt = true
	local reach = consecReach()
	if nearest.distance > reach and nearest.distance <= CONSEC_RANGE + CONSEC_BONUS_MAX + 2 then
		Brain.consecBonus = math.min(CONSEC_BONUS_MAX, nearest.distance - CONSEC_RANGE + CONSEC_BONUS_PAD)
		Brain.adapted = Brain.adapted + 1
		Brain.dirty = true
		Vision.log(string.format("string hit from %.1f studs, reach now %.1f", nearest.distance, consecReach()))
	else
		Vision.log(string.format("string hit at %.1f studs with block down (reach %.1f)", nearest.distance, reach))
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
	elseif Brain.dashes[id] then
		guard("moves", Moves.known, record, track, id)
		if Brain.dashes[id] == "front" or Brain.dashes[id] == "side" then
			guard("front", Front.seen, record, track, id, Brain.dashes[id])
		end
	elseif SWING_IDS[id] or Brain.found[id] then
		Swings.seen(record, track)
	elseif Sophy.settings.learn then
		guard("brain", Brain.watch, record, track)
		guard("moves", Moves.watch, record, track, id)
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
		swingPlays = setmetatable({}, { __mode = "k" }),
		brainPlays = setmetatable({}, { __mode = "k" }),
		movePlays = setmetatable({}, { __mode = "k" }),
		knownPlays = setmetatable({}, { __mode = "k" }),
		frontPlays = setmetatable({}, { __mode = "k" }),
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
	if now - Enemies.sweepAt < SWEEP_EVERY or not (Sophy.settings.shove or Sophy.settings.consec or Sophy.settings.block or Sophy.settings.learn) then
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

---An enemy's M1 swing was seen: block is timed to the frame it hits, as the brain expects it to land.
---@param record table
---@param track AnimationTrack
function Swings.seen(record, track)
	if not record.ready or not record.alive or not (Sophy.settings.block or Sophy.settings.learn) then
		return
	end

	local fresh, began = newPlay(record.swingPlays, track)
	if not fresh then
		return
	end

	local id = animationNumber(track)
	local speed = track.Speed > 0 and track.Speed or 1
	local entry = Sophy.settings.learn and Brain.note(record, track, id, began, speed)
	if not Sophy.settings.block then
		return
	end

	local hit, margin = Brain.estimate(id)
	local leadBias = Sophy.settings.learn and Brain.leadBias + (Brain.idLead[id] or 0) or 0
	local tailBias = Sophy.settings.learn and Brain.tailBias + (Brain.idTail[id] or 0) or 0
	local baitScale = Sophy.settings.learn and Brain.baitScale(record.model.Name) or 1
	local lead, tail = SWING_LEAD * baitScale + margin + leadBias, SWING_TAIL + margin + tailBias
	local hitAt = began + hit / speed
	local now = os.clock()
	if now > hitAt + tail then
		return
	end

	local item = { record = record, track = track, id = id, began = began, hitAt = hitAt, lead = lead, tail = tail, ping = pingLead(now), holding = false, name = record.model.Name, skip = Sophy.settings.learn and Brain.skipping(id) or false }
	if entry then
		entry.item = item
	end

	table.insert(Swings.list, item)
	Swings.step(now)
	Block.update(now)
end

---A swing is over: note when block let go, and give the brain what a clean block teaches.
---@param item table
---@param now number
---@param cancelled boolean
---@param feinted boolean? the enemy stopped the swing himself
function Swings.finish(item, now, cancelled, feinted)
	if item.holding and not item.releasedAt then
		item.releasedAt = now
	end

	if not cancelled and item.pressedAt and not item.hit and Sophy.settings.learn then
		Brain.clean(item)
	end

	if Sophy.settings.learn and item.name and (feinted or (not cancelled and now >= item.hitAt + item.tail)) then
		Brain.bait(item.name, feinted == true)
	end
end

---Hold block from a little before each swing lands until just after, and only while the enemy is in reach. Nothing is
---held outside that window, so block is never up longer than it has to be.
---@param now number
function Swings.step(now)
	if not Sophy.settings.block then
		if #Swings.list > 0 then
			Swings.reset()
		end

		return
	end

	local root = getRoot()
	if not root then
		return
	end

	local range = SWING_RANGE + (Sophy.settings.learn and Brain.rangeBonus or 0)
	for index = #Swings.list, 1, -1 do
		local item = Swings.list[index]
		local record = item.record
		local endsAt = item.hitAt + item.tail
		local cancelled = not record.alive or not record.root.Parent or selfDown() or swingCancelled(record)
		local feinted = not cancelled and not item.track.IsPlaying and now < item.hitAt - item.tail
		if cancelled or now >= endsAt or feinted then
			Swings.finish(item, now, cancelled, feinted)
			Block.cut(item)
			table.remove(Swings.list, index)
		elseif now >= item.hitAt - item.lead - item.ping then
			local distance, toMe = flatOffset(record, root.Position)
			local look = record.root.CFrame.LookVector * FLAT
			item.dot = (look.Magnitude > 0.01 and toMe.Magnitude > 0.01) and look.Unit:Dot(toMe.Unit) or 1
			local aimed = Brain.aimOk(item.dot, distance)
			if distance <= range and aimed and not item.skip and answerable(record) and focused() then
				if not item.holding then
					item.holding = true
					item.pressedAt = item.pressedAt or now
					Sophy.blockCount = Sophy.blockCount + 1
				end

				Block.hold(item, math.max(endsAt - now, 0.02), now)
			else
				item.failed = (distance > range and "range") or (item.skip and "skip") or (not aimed and "aim") or "state"
				if item.holding then
					item.holding = false
					item.releasedAt = now
					Block.cut(item)
				end
			end
		end
	end
end

---Let go of every swing.
function Swings.reset()
	for _, item in ipairs(Swings.list) do
		Block.cut(item)
	end

	table.clear(Swings.list)
end

-- Brain. Every swing an enemy starts is remembered for a moment. When damage of ours arrives, the swing that was newest
-- on the nearest enemy is the one that landed, and its age is one more sample of when that animation lands. An estimate
-- leans on the measured time when there is one and on the samples as they come; an animation nobody measured is taken
-- in as an M1 once its samples agree, and thrown out when they never do. It is all kept in Sophy/brain.json.

---The median of a list of numbers.
---@param list table
---@return number
local function median(list)
	local sorted = table.clone(list)
	table.sort(sorted)
	return sorted[math.ceil(#sorted / 2)]
end

---How far apart the smallest and the greatest of a list are.
---@param list table
---@return number
local function spreadOf(list)
	local low, high = math.huge, -math.huge
	for _, value in ipairs(list) do
		low = math.min(low, value)
		high = math.max(high, value)
	end

	return high - low
end

---When an animation's hit lands, in animation seconds, and how much room to leave around it.
---@param id number?
---@return number hit, number margin
function Brain.estimate(id)
	local prior = id and HIT_TIMES[id]
	local list = id and Brain.samples[id]
	if not Sophy.settings.learn or not list or #list == 0 then
		if prior then
			return prior, Sophy.settings.learn and BRAIN_MARGIN_MIN or 0
		end

		return SWING_FALLBACK, Sophy.settings.learn and BRAIN_MARGIN_MAX or 0
	end

	local margin = math.clamp(spreadOf(list), BRAIN_MARGIN_MIN, BRAIN_MARGIN_MAX)
	margin = math.min(BRAIN_MARGIN_MAX + 0.02, margin + (Brain.extra[id] or 0))
	if prior then
		local sum = 0
		for _, value in ipairs(list) do
			sum = sum + value
		end

		return (prior * BRAIN_PRIOR + sum) / (BRAIN_PRIOR + #list), margin
	end

	if #list < BRAIN_TRUST then
		margin = math.max(margin, BRAIN_MARGIN_NEW)
	end

	return median(list), margin
end

---Whether block should be held for a swing at this angle: not when the enemy faces well away from us, as far as the hits
---that landed have shown how they face.
---@param dot number? how much the enemy faces us, 1 straight at us, -1 away
---@param distance number
---@return boolean
function Brain.aimOk(dot, distance)
	if not Sophy.settings.learn or not dot or distance <= AIM_FREE or #Brain.aimDots < AIM_MIN then
		return true
	end

	local low = math.huge
	for _, value in ipairs(Brain.aimDots) do
		low = math.min(low, value)
	end

	return dot >= low - AIM_SLACK
end

---How an enemy faced us when his swing landed.
---@param dot number
function Brain.addAim(dot)
	table.insert(Brain.aimDots, math.floor(dot * 100 + 0.5) / 100)
	if #Brain.aimDots > AIM_KEEP then
		table.remove(Brain.aimDots, 1)
	end

	Brain.dirty = true
end

---Whether we are turned toward an enemy, which is when block covers a swing of his.
---@param record table
---@return boolean
function Brain.faced(record)
	local root = getRoot()
	if not root or not record.root.Parent then
		return false
	end

	local look = root.CFrame.LookVector * FLAT
	local toEnemy = (record.root.Position - root.Position) * FLAT
	return look.Magnitude > 0.01 and toEnemy.Magnitude > 0.01 and look.Unit:Dot(toEnemy.Unit) >= PIERCE_FACED
end

---A swing of an animation met block that was up in time: it went through, or it was stopped.
---@param id number
---@param result string "pierce" or "block"
function Brain.outcome(id, result)
	local list = Brain.outcomes[id] or {}
	Brain.outcomes[id] = list
	table.insert(list, result)
	if #list > PIERCE_KEEP then
		table.remove(list, 1)
	end

	local pierced = 0
	for _, value in ipairs(list) do
		if value == "pierce" then
			pierced = pierced + 1
		end
	end

	local share = pierced / #list
	if not Brain.unblockable[id] and #list >= PIERCE_MIN and share >= PIERCE_SHARE then
		Brain.unblockable[id] = true
		Vision.log(string.format("%d goes through block, not holding for it", id))
	elseif Brain.unblockable[id] and share < PIERCE_DOUBT then
		Brain.unblockable[id] = nil
		Vision.log(string.format("%d can be blocked again", id))
	end

	Brain.dirty = true
end

---Whether a swing of this animation is let go by: it goes through block, and every few swings it is blocked anyway to see.
---@param id number?
---@return boolean
function Brain.skipping(id)
	if not id or not Brain.unblockable[id] then
		return false
	end

	local count = (Brain.probes[id] or 0) + 1
	Brain.probes[id] = count
	return count % PIERCE_PROBE ~= 0
end

---An enemy's swing ended: he stopped it himself or it ran its course.
---@param name string
---@param feinted boolean
function Brain.bait(name, feinted)
	local entry = Brain.baits[name] or { n = 0, c = 0 }
	Brain.baits[name] = entry
	entry.n = entry.n + 1
	entry.c = entry.c + (feinted and 1 or 0)
	if entry.n > BAIT_KEEP then
		entry.n, entry.c = entry.n / 2, entry.c / 2
	end

	Brain.dirty = true
end

---How much of the usual lead block gets against this enemy: less when he is known to cancel his swings.
---@param name string
---@return number
function Brain.baitScale(name)
	local entry = Brain.baits[name]
	if not entry or entry.n < BAIT_MIN then
		return 1
	end

	local rate = entry.c / entry.n
	return rate >= BAIT_RATE and 1 - BAIT_LEAD_CUT * rate or 1
end

---How sure the brain is of an animation's timing, 0 to 1: more samples that agree mean more, a measured time counts as some.
---@param id number?
---@return number
function Brain.confidence(id)
	local list = id and Brain.samples[id]
	local count = (list and #list or 0) + (id and HIT_TIMES[id] and BRAIN_PRIOR or 0)
	local spread = list and #list > 1 and spreadOf(list) or 0
	return math.min(1, count / BRAIN_CONFIDENT) * (1 - math.min(1, spread / 0.15) * 0.5)
end

---What the brain holds, as lines of text for the Brain page.
---@return string
function Brain.report()
	local rows = {}
	local ids = {}
	for id in pairs(Brain.samples) do
		ids[id] = true
	end

	for id in pairs(HIT_TIMES) do
		ids[id] = true
	end

	for id in pairs(Brain.dashes) do
		ids[id] = true
	end

	for id in pairs(ids) do
		local list = Brain.samples[id]
		local kind = Brain.dashes[id]
		local line
		if kind then
			local duration = Moves.duration(id)
			line = string.format("%d  %s dash  %d votes%s", id, kind, Brain.dashVotes[id] and #Brain.dashVotes[id] or 0, duration and string.format("  %d ms", duration * 1000) or "")
		else
			local hit, margin = Brain.estimate(id)
			line = string.format("%d  M1  n%d  hit %d ms  +-%d  c%d%%%s", id, list and #list or 0, hit * 1000, margin * 1000, Brain.confidence(id) * 100, Brain.found[id] and "  new" or "") .. (Brain.unblockable[id] and "  UNBLOCKABLE" or "")
		end

		table.insert(rows, { line = line, weight = (list and #list or 0) + (kind and 100 or 0) })
	end

	table.sort(rows, function(a, b)
		return a.weight > b.weight
	end)

	local lines = { string.format("%d animations   %d odd samples left out", #rows, Brain.outliers), string.format("front dash training %d/%d   hold +%d ms   string reach +%.1f", math.min(Brain.frontBlocks, FRONT_GRAD), FRONT_GRAD, Brain.frontSlack * 1000, Brain.consecBonus) }
	for name, entry in pairs(Brain.baits) do
		if entry.n >= BAIT_MIN and entry.c / entry.n >= BAIT_RATE then
			table.insert(lines, string.format("%s cancels %d%% of his swings", name, entry.c / entry.n * 100))
		end
	end

	table.insert(lines, "")
	for index = 1, math.min(#rows, BRAIN_LIST_LINES) do
		table.insert(lines, rows[index].line)
	end

	return table.concat(lines, "\n")
end

---Forget everything that was learned, and start again from the measured times.
function Brain.forget()
	for _, name in ipairs({ "samples", "damages", "found", "rejected", "extra", "idLead", "idTail", "dashes", "dashVotes", "dashTimes", "aimDots", "outcomes", "unblockable", "probes", "baits" }) do
		table.clear(Brain[name])
	end

	table.clear(Brain.dashSpeeds)
	table.clear(Brain.recent)
	Brain.leadBias, Brain.tailBias, Brain.rangeBonus, Brain.consecBonus = 0, 0, 0, 0
	Brain.frontSlack, Brain.frontBlocks = 0, 0
	Brain.hits, Brain.promoted, Brain.adapted, Brain.outliers = 0, 0, 0, 0
	for id in pairs(DASH_IDS) do
		Brain.dashes[id] = "side"
	end

	Brain.save()
	Vision.log("brain forgotten")
end

---Remember a swing that has just started.
---@param record table
---@param track AnimationTrack
---@param id number?
---@param began number when the play started
---@param speed number
---@return table? entry
function Brain.note(record, track, id, began, speed)
	if not id then
		return nil
	end

	local now = os.clock()
	local recent = Brain.recent
	while #recent > 0 and (now - recent[1].at > BRAIN_KEEP_FOR or #recent > 64) do
		table.remove(recent, 1)
	end

	local entry = { record = record, id = id, began = began, speed = speed, at = now }
	table.insert(recent, entry)
	return entry
end

---An enemy played an animation nobody knows: it is remembered too when it looks like a swing, so that a hit can name it.
---@param record table
---@param track AnimationTrack
function Brain.watch(record, track)
	if not record.ready or not record.alive then
		return
	end

	local id = animationNumber(track)
	if not id or Brain.rejected[id] or Brain.dashes[id] or id == SHOVE_ID or id == CONSEC_ID or DASH_IDS[id] then
		return
	end

	if not BRAIN_PRIORITIES[track.Priority] or track.Looped or track.Length < BRAIN_LENGTH_MIN or track.Length > BRAIN_LENGTH_MAX then
		return
	end

	local root = getRoot()
	if not root or flatOffset(record, root.Position) > BRAIN_RANGE + 6 then
		return
	end

	local fresh, began = newPlay(record.brainPlays, track)
	if fresh then
		Brain.note(record, track, id, began, track.Speed > 0 and track.Speed or 1)
	end
end

---Add one sample for an animation, and take an unknown animation in or throw it out when its samples say so.
---@param id number
---@param age number how old the swing was, in animation seconds, when the damage came
---@param damage number
function Brain.add(id, age, damage)
	local own = Brain.samples[id]
	if own and #own >= BRAIN_OUTLIER_MIN and (SWING_IDS[id] or Brain.found[id]) and math.abs(age - median(own)) > BRAIN_OUTLIER then
		Brain.outliers = Brain.outliers + 1
		Vision.log(string.format("left out an odd sample for %d", id))
		return
	end

	local list = Brain.samples[id] or {}
	local damages = Brain.damages[id] or {}
	Brain.samples[id], Brain.damages[id] = list, damages

	table.insert(list, math.floor(age * 1000 + 0.5) / 1000)
	table.insert(damages, damage)
	if #list > BRAIN_SAMPLES then
		table.remove(list, 1)
		table.remove(damages, 1)
	end

	Brain.hits = Brain.hits + 1
	Brain.dirty = true

	if SWING_IDS[id] or Brain.found[id] or Brain.dashes[id] then
		return
	end

	if #list >= BRAIN_PROMOTE and spreadOf(list) <= BRAIN_SPREAD and spreadOf(damages) <= BRAIN_DAMAGE_SPREAD then
		Brain.found[id] = true
		Brain.promoted = Brain.promoted + 1
		Vision.log(string.format("learned a new M1: %d", id))
	elseif #list >= BRAIN_REJECT and spreadOf(list) > BRAIN_REJECT_SPREAD then
		Brain.rejected[id] = true
		Vision.log(string.format("dropped %d, not an M1", id))
		Brain.samples[id], Brain.damages[id] = nil, nil
	end
end

---Damage of ours arrived: find the swing that caused it and learn from it.
---@param damage number
---@param now number
function Brain.hit(damage, now)
	local root = getRoot()
	if not Sophy.settings.learn or damage < BRAIN_MIN_DAMAGE or not root then
		return
	end

	-- The newest swing of each enemy in reach that is old enough to have landed.
	local byEnemy = {}
	for _, entry in ipairs(Brain.recent) do
		local record = entry.record
		local age = (now - entry.began) * entry.speed
		if record.alive and record.root and record.root.Parent and age >= BRAIN_MIN_AGE and age <= BRAIN_MAX_AGE then
			local distance = flatOffset(record, root.Position)
			local current = byEnemy[record]
			if distance <= BRAIN_RANGE and (not current or age < current.age) then
				byEnemy[record] = { id = entry.id, age = age, distance = distance, entry = entry }
			end
		end
	end

	local nearest, second
	for _, candidate in pairs(byEnemy) do
		if not nearest or candidate.distance < nearest.distance then
			nearest, second = candidate, nearest
		elseif not second or candidate.distance < second.distance then
			second = candidate
		end
	end

	-- Two enemies that close could each have landed it, and a wrong sample is worse than none.
	if not nearest or (second and second.distance - nearest.distance < BRAIN_RIVAL) then
		return
	end

	local known = SWING_IDS[nearest.id] or Brain.found[nearest.id]
	if not known and (damage > BRAIN_MAX_DAMAGE or Brain.rejected[nearest.id]) then
		return
	end

	Brain.add(nearest.id, nearest.age, damage)
	Brain.timing(nearest.entry, now)
end

---A swing we were blocking landed: was block up in time? Too late moves the lead, let go too soon moves the tail, and
---either gives that animation more room. A hit nothing was held for, because the enemy was out of reach, widens the reach.
---@param entry table
---@param now number
function Brain.timing(entry, now)
	local item = entry.item
	if not item then
		Vision.log(string.format("hit %d: no block was armed", entry.id))
		return
	end

	item.hit = true
	if item.dot and Sophy.settings.learn then
		Brain.addAim(item.dot)
	end

	if not item.pressedAt then
		Vision.log(string.format("hit %d: no press (%s)", entry.id, item.failed or "not armed"))
		if item.failed == "range" then
			Brain.rangeBonus = math.min(BRAIN_RANGE_MAX, Brain.rangeBonus + BRAIN_RANGE_STEP)
			Brain.adapted = Brain.adapted + 1
			Brain.dirty = true
		end

		return
	end

	local released = item.releasedAt and item.releasedAt < now
	if released then
		Vision.log(string.format("hit %d: block dropped early, tail +", entry.id))
		Brain.tailBias = math.min(BRAIN_BIAS_MAX, Brain.tailBias + BRAIN_BIAS_STEP * BRAIN_GLOBAL_SHARE)
		Brain.idTail[entry.id] = math.min(BRAIN_ID_BIAS_MAX, (Brain.idTail[entry.id] or 0) + BRAIN_BIAS_STEP)
	elseif now - item.pressedAt < BRAIN_PRESS_MIN then
		Vision.log(string.format("hit %d: block late (%d ms up), lead +", entry.id, (now - item.pressedAt) * 1000))
		Brain.leadBias = math.min(BRAIN_BIAS_MAX, Brain.leadBias + BRAIN_BIAS_STEP * BRAIN_GLOBAL_SHARE)
		Brain.idLead[entry.id] = math.min(BRAIN_ID_BIAS_MAX, (Brain.idLead[entry.id] or 0) + BRAIN_BIAS_STEP)
	else
		-- Block was up long enough and still took it: not timing. Facing us, it went through block.
		if Brain.faced(entry.record) then
			Brain.outcome(entry.id, "pierce")
			Vision.log(string.format("hit %d: went through block (%d ms up, faced)", entry.id, (now - item.pressedAt) * 1000))
		else
			Vision.log(string.format("hit %d: block was up %d ms, not facing it", entry.id, (now - item.pressedAt) * 1000))
		end

		return
	end

	Brain.extra[entry.id] = math.min(BRAIN_MARGIN_MAX, (Brain.extra[entry.id] or 0) + BRAIN_EXTRA_STEP)
	Brain.adapted = Brain.adapted + 1
	Brain.dirty = true
end

---A swing ended with block up and nothing landed: give some room back, so the window does not stay wide for good.
---@param item table
function Brain.clean(item)
	if item.id then
		Brain.outcome(item.id, "block")
	end

	Vision.log(string.format("blocked %s clean, eased back", tostring(item.id)))
	Brain.leadBias = math.max(0, Brain.leadBias - BRAIN_BIAS_BACK)
	Brain.tailBias = math.max(0, Brain.tailBias - BRAIN_BIAS_BACK)
	Brain.rangeBonus = math.max(0, Brain.rangeBonus - BRAIN_RANGE_BACK)
	if item.id and Brain.extra[item.id] then
		Brain.extra[item.id] = math.max(0, Brain.extra[item.id] - BRAIN_EXTRA_BACK)
	end

	if item.id and Brain.idLead[item.id] then
		Brain.idLead[item.id] = math.max(0, Brain.idLead[item.id] - BRAIN_BIAS_BACK)
	end

	if item.id and Brain.idTail[item.id] then
		Brain.idTail[item.id] = math.max(0, Brain.idTail[item.id] - BRAIN_BIAS_BACK)
	end

	Brain.dirty = true
end

---Follow the health of the local character.
---@param character Model
function Brain.attach(character)
	if Brain.conn then
		Brain.conn:Disconnect()
		Brain.conn = nil
	end

	local humanoid = character:WaitForChild("Humanoid", 10)
	if not humanoid or Sophy.dead or localPlayer.Character ~= character then
		return
	end

	local last = humanoid.Health
	Brain.conn = Maid.give(humanoid.HealthChanged:Connect(function(health)
		local drop = last - health
		last = health
		if drop > 0 then
			guard("brain", Brain.hit, drop, os.clock())
			guard("consec", Consec.hurt, drop, os.clock())
			guard("front", Front.hurt, drop, os.clock())
		end
	end))
end

---Read what was learned in earlier sessions.
function Brain.load()
	local success, data = pcall(function()
		return httpService:JSONDecode(readfile(BRAIN_PATH))
	end)

	if not success or type(data) ~= "table" then
		return
	end

	for key, list in pairs(type(data.samples) == "table" and data.samples or {}) do
		local id = tonumber(key)
		local damages = type(data.damages) == "table" and data.damages[key]
		if id and type(list) == "table" and type(damages) == "table" and #list == #damages then
			Brain.samples[id], Brain.damages[id] = list, damages
		end
	end

	for _, name in ipairs({ "leadBias", "tailBias", "rangeBonus", "consecBonus", "frontSlack", "frontBlocks" }) do
		if type(data[name]) == "number" then
			Brain[name] = data[name]
		end
	end

	for key, value in pairs(type(data.extra) == "table" and data.extra or {}) do
		local id = tonumber(key)
		if id and type(value) == "number" then
			Brain.extra[id] = value
		end
	end

	for key, kind in pairs(type(data.dashes) == "table" and data.dashes or {}) do
		local id = tonumber(key)
		if id and (kind == "front" or kind == "side" or kind == "back") then
			Brain.dashes[id] = kind
		end
	end

	for _, value in ipairs(type(data.aimDots) == "table" and data.aimDots or {}) do
		if type(value) == "number" then
			table.insert(Brain.aimDots, value)
		end
	end

	for _, key in ipairs(type(data.unblockable) == "table" and data.unblockable or {}) do
		local id = tonumber(key)
		if id then
			Brain.unblockable[id] = true
		end
	end

	for key, list in pairs(type(data.outcomes) == "table" and data.outcomes or {}) do
		local id = tonumber(key)
		if id and type(list) == "table" then
			Brain.outcomes[id] = list
		end
	end

	for name, entry in pairs(type(data.baits) == "table" and data.baits or {}) do
		if type(entry) == "table" and type(entry.n) == "number" and type(entry.c) == "number" then
			Brain.baits[name] = { n = entry.n, c = entry.c }
		end
	end

	for _, name in ipairs({ "idLead", "idTail" }) do
		for key, value in pairs(type(data[name]) == "table" and data[name] or {}) do
			local id = tonumber(key)
			if id and type(value) == "number" then
				Brain[name][id] = value
			end
		end
	end

	if type(data.dashSpeeds) == "table" then
		for _, value in ipairs(data.dashSpeeds) do
			if type(value) == "number" then
				table.insert(Brain.dashSpeeds, value)
			end
		end
	end

	for _, name in ipairs({ "dashVotes", "dashTimes" }) do
		for key, list in pairs(type(data[name]) == "table" and data[name] or {}) do
			local id = tonumber(key)
			if id and type(list) == "table" then
				Brain[name][id] = list
			end
		end
	end

	for _, key in ipairs(type(data.found) == "table" and data.found or {}) do
		local id = tonumber(key)
		if id and Brain.samples[id] then
			Brain.found[id] = true
		end
	end
end

---Write what was learned.
function Brain.save()
	local samples, damages, found, extra = {}, {}, {}, {}
	local unblockable, outcomes = {}, {}
	for id in pairs(Brain.unblockable) do
		table.insert(unblockable, tostring(id))
	end

	for id, list in pairs(Brain.outcomes) do
		outcomes[tostring(id)] = list
	end

	local dashes, dashVotes, dashTimes, idLead, idTail = {}, {}, {}, {}, {}
	for id, value in pairs(Brain.idLead) do
		idLead[tostring(id)] = value
	end

	for id, value in pairs(Brain.idTail) do
		idTail[tostring(id)] = value
	end

	for id, kind in pairs(Brain.dashes) do
		dashes[tostring(id)] = kind
	end

	for id, list in pairs(Brain.dashVotes) do
		dashVotes[tostring(id)] = list
	end

	for id, list in pairs(Brain.dashTimes) do
		dashTimes[tostring(id)] = list
	end

	for id, value in pairs(Brain.extra) do
		extra[tostring(id)] = value
	end

	for id, list in pairs(Brain.samples) do
		samples[tostring(id)] = list
		damages[tostring(id)] = Brain.damages[id]
	end

	for id in pairs(Brain.found) do
		table.insert(found, tostring(id))
	end

	pcall(function()
		if not isfolder(FOLDER) then
			makefolder(FOLDER)
		end

		writefile(BRAIN_PATH, httpService:JSONEncode({ samples = samples, damages = damages, found = found, extra = extra, leadBias = Brain.leadBias, tailBias = Brain.tailBias, rangeBonus = Brain.rangeBonus, consecBonus = Brain.consecBonus, frontSlack = Brain.frontSlack, frontBlocks = Brain.frontBlocks, dashes = dashes, dashVotes = dashVotes, dashTimes = dashTimes, idLead = idLead, idTail = idTail, dashSpeeds = Brain.dashSpeeds, aimDots = Brain.aimDots, unblockable = unblockable, outcomes = outcomes, baits = Brain.baits }))
	end)
end

---Save what was learned, a little at a time.
---@param now number
function Brain.step(now)
	if Brain.dirty and now - Brain.saveAt >= BRAIN_SAVE_EVERY then
		Brain.saveAt = now
		Brain.dirty = false
		Brain.save()
	end
end

---The way an enemy moves across the ground, taken from where it was a frame ago as well as from what the game reports
---(an enemy that another player owns does not always report its speed), whichever is the faster.
---@param record table
---@return Vector3
local function flatVelocity(record)
	local reported = record.root.AssemblyLinearVelocity * FLAT
	local measured = record.vel
	if measured and measured.Magnitude > reported.Magnitude then
		return measured
	end

	return reported
end

---Measure how each enemy has moved since the last frame.
---@param now number
function Enemies.track(now)
	for _, record in pairs(Enemies.byModel) do
		if record.ready and record.alive and record.root.Parent then
			local position = record.root.Position
			local last, lastAt = record.lastPos, record.lastAt
			record.lastPos, record.lastAt = position, now
			if last and now - lastAt > 0.001 and now - lastAt < 0.25 then
				local velocity = (position - last) * FLAT / (now - lastAt)
				if velocity.Magnitude < MOVE_TELEPORT then
					record.vel = record.vel and record.vel:Lerp(velocity, 0.7) or velocity
				else
					record.vel = nil
				end
			else
				record.vel = nil
			end
		end
	end
end

-- Moves. An enemy's animation that nothing knows is watched for a moment: when the enemy runs fast across the ground
-- because of it, it was a dash, and the way it ran against the way it faced says front, side or back. Each watched play
-- is a vote for its animation; once the votes agree the animation is a known dash, and it stops agreeing, it is let go.
-- A known dash is never taken for an M1 (it is not blocked by M1 block), and front dashes are Front Dash Block's.

---The kind of dash that most of an animation's votes say, and how large their share is.
---@param votes table
---@return string? kind, number share
local function topKind(votes)
	local counts, best, bestCount = {}, nil, 0
	for _, kind in ipairs(votes) do
		counts[kind] = (counts[kind] or 0) + 1
		if counts[kind] > bestCount then
			best, bestCount = kind, counts[kind]
		end
	end

	return best, #votes > 0 and bestCount / #votes or 0
end

---One more vote for an animation, and with it the time its dash lasted.
---@param id number
---@param kind string
---@param duration number
---@param peak number the fastest the dasher ran
function Moves.vote(id, kind, duration, peak)
	table.insert(Brain.dashSpeeds, math.floor(peak + 0.5))
	if #Brain.dashSpeeds > MOVE_SPEEDS then
		table.remove(Brain.dashSpeeds, 1)
	end

	local votes = Brain.dashVotes[id] or {}
	local times = Brain.dashTimes[id] or {}
	Brain.dashVotes[id], Brain.dashTimes[id] = votes, times

	table.insert(votes, kind)
	table.insert(times, math.floor(duration * 1000 + 0.5) / 1000)
	if #votes > MOVE_VOTES then
		table.remove(votes, 1)
		table.remove(times, 1)
	end

	Brain.dirty = true
	local top, share = topKind(votes)
	local known = Brain.dashes[id]
	if not known and #votes >= MOVE_MIN_VOTES and share >= MOVE_AGREE then
		Brain.dashes[id] = top
		Brain.found[id], Brain.samples[id], Brain.damages[id] = nil, nil, nil
		Brain.dashCount = (Brain.dashCount or 0) + 1
		Vision.log(string.format("learned %s dash: %d", top, id))
	elseif known and (top ~= known and share >= MOVE_AGREE or share < MOVE_DOUBT) then
		-- The votes turned: a dash that was called front is now mostly something else, or nothing agrees any more.
		if top ~= known and share >= MOVE_AGREE then
			Brain.dashes[id] = top
			Vision.log(string.format("dash %d is %s, not %s", id, top, known))
		else
			Brain.dashes[id] = nil
			Vision.log(string.format("dash %d: unsure again", id))
		end
	end
end

---The speed from which a run counts as a dash: what the dashes seen so far say, or the given start until there are enough.
---@param default number
---@return number
function Moves.floor(default)
	local list = Brain.dashSpeeds
	if #list < MOVE_MIN_VOTES then
		return default
	end

	return math.clamp(median(list) * MOVE_FLOOR_SHARE, MOVE_FLOOR_MIN, MOVE_FLOOR_MAX)
end

---How long a known dash lasts, from what has been measured.
---@param id number
---@return number?
function Moves.duration(id)
	local times = Brain.dashTimes[id]
	return times and #times >= 2 and median(times) or nil
end

---Start watching a play of an animation nobody knows.
---@param record table
---@param track AnimationTrack
---@param id number?
function Moves.watch(record, track, id)
	if not id or not record.ready or not record.alive or #Moves.list >= MOVE_MAX_WATCHED then
		return
	end

	if track.Looped or track.Length < MOVE_LENGTH_MIN or track.Length > MOVE_LENGTH_MAX or Brain.rejected[id] then
		return
	end

	local root = getRoot()
	if not root or flatOffset(record, root.Position) > MOVE_RANGE or dashBroken(record) then
		return
	end

	local fresh, began = newPlay(record.movePlays, track)
	if not fresh then
		return
	end

	table.insert(Moves.list, { record = record, id = id, track = track, began = began, peak = 0, fast = 0 })
	record.lastMove = { id = id, at = began, known = false }
end

---A known dash played: the screen is told, and the time it lasts is measured once more.
---@param record table
---@param track AnimationTrack
---@param id number
function Moves.known(record, track, id)
	local fresh, began = newPlay(record.knownPlays, track)
	if not fresh then
		return
	end

	record.lastMove = { id = id, at = began, known = true, kind = Brain.dashes[id] }
	if Sophy.settings.learn and #Moves.list < MOVE_MAX_WATCHED and not dashBroken(record) then
		table.insert(Moves.list, { record = record, id = id, track = track, began = began, peak = 0, fast = 0 })
	end
end

---Read the run of each watched play and turn it into a vote.
---@param now number
function Moves.step(now)
	for index = #Moves.list, 1, -1 do
		local watch = Moves.list[index]
		local record = watch.record
		local age = now - watch.began
		local done = false
		if not record.alive or not record.root.Parent or dashBroken(record) or (watch.id and Brain.rejected[watch.id]) then
			-- Knocked about: the speed is not the animation's.
			table.remove(Moves.list, index)
		else
			local velocity = flatVelocity(record)
			local speed = velocity.Magnitude
			if speed >= Moves.floor(MOVE_SPEED) then
				local look = record.root.CFrame.LookVector * FLAT
				local right = record.root.CFrame.RightVector * FLAT
				if look.Magnitude > 0.01 and right.Magnitude > 0.01 then
					local direction = velocity.Unit
					watch.forward = direction:Dot(look.Unit)
					watch.across = math.abs(direction:Dot(right.Unit))
				end

				watch.fast = watch.fast + 1
				watch.firstFast = watch.firstFast or now
				watch.lastFast = now
				watch.peak = math.max(watch.peak, speed)
			end

			done = age >= MOVE_WATCH or (watch.lastFast and now - watch.lastFast > 0.1)
			if done then
				table.remove(Moves.list, index)
				if watch.lastFast and watch.lastFast - watch.firstFast >= MOVE_SUSTAIN and watch.forward then
					local kind
					if watch.forward >= MOVE_ALIGN then
						kind = "front"
					elseif watch.forward <= -MOVE_ALIGN then
						kind = "back"
					elseif watch.across >= MOVE_ALIGN then
						kind = "side"
					end

					if kind then
						Moves.vote(watch.id, kind, watch.lastFast - watch.began, watch.peak)
					end
				end
			end
		end
	end
end

-- Dashes at us. A front dash is Front Dash Block's, with its own switch and key. A side dash that comes at us is M1 Block's:
-- block goes up the frame it starts and is let go when the dash is over. A dash is told by its animation once the brain
-- knows that animation, and before that by the way the enemy moves.

---Whether a dasher has been knocked about, which makes its speed nothing of the dash's.
---@param record table
---@return boolean
function dashBroken(record)
	local model = record.model
	return model:FindFirstChild("Ragdoll") ~= nil or model:FindFirstChild("BeingLaunched") ~= nil
end

---How an enemy moves across the ground right now: its speed, how much of it is toward us, how much of it is the way it
---faces, how far away it is, and how much of it lies across the way it faces.
---@param record table
---@param myPos Vector3
---@return number speed, number closing, number facing, number distance, number across
function Front.motion(record, myPos)
	local distance, toMe = flatOffset(record, myPos)
	local velocity = flatVelocity(record)
	local speed = velocity.Magnitude
	if distance < 0.01 or speed < 0.01 then
		return 0, 0, 0, distance, 0
	end

	local direction = velocity.Unit
	local look = record.root.CFrame.LookVector * FLAT
	local right = record.root.CFrame.RightVector * FLAT
	local facing = look.Magnitude > 0.01 and direction:Dot(look.Unit) or 0
	local across = right.Magnitude > 0.01 and math.abs(direction:Dot(right.Unit)) or 0
	return speed, direction:Dot(toMe.Unit), facing, distance, across
end

---Whether a dash of this enemy is already followed.
---@param record table
---@return boolean
function Front.followed(record)
	for _, item in ipairs(Front.list) do
		if item.record == record then
			return true
		end
	end

	return false
end

---Whether front dashes are being blocked to be learned: M1 Block is on and the brain has not yet seen enough of them.
---@return boolean
function Front.training()
	return Sophy.settings.train and Sophy.settings.block and Sophy.settings.learn and Brain.frontBlocks < FRONT_GRAD
end

---Whether a kind of dash is switched on to be blocked.
---@param kind string
---@return boolean
function Front.wanted(kind)
	if kind == "front" then
		return Sophy.settings.front or Front.training()
	end

	return kind == "side" and Sophy.settings.block
end

---Block goes up now, and stays up for the dash: as long as it was measured to last once that is known, otherwise for as
---long as the dasher keeps moving.
---@param record table
---@param id number?
---@param kind string
---@param now number
function Front.start(record, id, kind, now)
	local item = { record = record, id = id, kind = kind, startedAt = now, ping = pingLead(now), train = not Sophy.settings.front, slack = kind == "front" and Brain.frontSlack or 0 }
	local measured = id and Moves.duration(id)
	local least, most = kind == "side" and SIDE_MIN or FRONT_MIN, kind == "side" and SIDE_MAX or FRONT_MAX
	item.least, item.most = least, most
	if measured then
		item.holdFor = math.clamp(measured + FRONT_SLACK + item.slack, least, most)
		Block.hold(item, item.holdFor, now)
	else
		Block.hold(item, FRONT_RENEW + item.ping, now)
	end

	table.insert(Front.list, item)
	Sophy.frontCount = Sophy.frontCount + 1
	Vision.log(string.format("%s dash block: %s", kind, record.model.Name))
end

---A known dash played: block it at once if it is coming at us.
---@param record table
---@param track AnimationTrack
---@param id number
---@param kind string
function Front.seen(record, track, id, kind)
	if not Front.wanted(kind) or not record.ready or not record.alive then
		return
	end

	local fresh = newPlay(record.frontPlays, track)
	if not fresh then
		return
	end

	local now = os.clock()
	local root = getRoot()
	if not root or not focused() or Front.followed(record) or (record.frontAt and now - record.frontAt < FRONT_COOLDOWN) or not answerable(record) or dashBroken(record) then
		return
	end

	local distance, toMe = flatOffset(record, root.Position)
	if kind == "side" then
		if distance <= SIDE_RANGE then
			Front.start(record, id, kind, now)
		end

		return
	end

	local look = record.root.CFrame.LookVector * FLAT
	local aimed = distance > 0.01 and look.Magnitude > 0.01 and look.Unit:Dot(toMe.Unit) or 0
	if distance <= FRONT_RANGE and aimed >= FRONT_AIMED then
		Front.start(record, id, kind, now)
	end
end

---Follow the dashes being blocked, and find the ones that no animation told of.
---@param now number
function Front.step(now)
	if not (Sophy.settings.front or Sophy.settings.block) then
		if #Front.list > 0 then
			Front.reset()
		end

		return
	end

	local root = getRoot()
	if not root then
		return
	end

	for index = #Front.recent, 1, -1 do
		if now - Front.recent[index].at > FRONT_AFTER then
			Front.resolve(Front.recent[index])
			table.remove(Front.recent, index)
		end
	end

	for index = #Front.list, 1, -1 do
		local item = Front.list[index]
		local record = item.record
		local finished = false
		if not record.alive or not record.root.Parent or selfDown() or dashBroken(record) then
			Block.cut(item)
			finished = true
		else
			local age = now - item.startedAt
			if item.holdFor then
				finished = age >= item.holdFor
			else
				local speed, closing = Front.motion(record, root.Position)
				if speed >= FRONT_END_SPEED and closing > 0 then
					item.movingAt = now
				end

				finished = age >= item.most or (age >= item.least and now - (item.movingAt or item.startedAt) > 0.05 + item.slack)
				if not finished then
					Block.hold(item, FRONT_RENEW + item.ping, now)
				end
			end

			-- A side dash that turns out to be leaving is let go of.
			if not finished and item.kind == "side" and age >= 0.1 then
				local speed, closing = Front.motion(record, root.Position)
				finished = speed >= FRONT_END_SPEED and closing < SIDE_AWAY
			end

			if finished then
				Block.cut(item)
				record.frontAt = now
				if item.kind == "front" then
					table.insert(Front.recent, { record = record, at = now })
				end
			end
		end

		if finished then
			table.remove(Front.list, index)
		end
	end

	if not focused() then
		return
	end

	for _, record in pairs(Enemies.byModel) do
		if record.ready and record.alive and record.root.Parent and (not record.frontAt or now - record.frontAt >= FRONT_COOLDOWN) and not Front.followed(record) then
			local speed, closing, facing, distance, across = Front.motion(record, root.Position)
			local kind
			if speed >= Moves.floor(FRONT_SPEED) and closing >= FRONT_CLOSING and facing >= FRONT_FACING and distance <= FRONT_RANGE then
				kind = "front"
			elseif speed >= Moves.floor(MOVE_SPEED) and closing >= SIDE_CLOSING and across >= MOVE_ALIGN and distance <= SIDE_RANGE then
				kind = "side"
			end

			if kind and Front.wanted(kind) and answerable(record) and not dashBroken(record) then
				Front.start(record, nil, kind, now)
			end
		end
	end
end

---A blocked front dash has gone by without a hit, or with one: the hold is lengthened or eased back, and it counts toward the
---training.
---@param entry table
function Front.resolve(entry)
	Brain.frontBlocks = Brain.frontBlocks + 1
	if not entry.hurt then
		Brain.frontSlack = math.max(0, Brain.frontSlack - FRONT_SLACK_BACK)
	end

	Brain.dirty = true
	if Brain.frontBlocks == FRONT_GRAD then
		Vision.log("front dash trained: Front Dash Block is ready", "good")
	end
end

---We lost health: a hit soon after a blocked front dash means block was let go too soon.
---@param drop number
---@param now number
function Front.hurt(drop, now)
	if drop < BRAIN_MIN_DAMAGE or not Sophy.settings.learn then
		return
	end

	local root = getRoot()
	if not root then
		return
	end

	for _, entry in ipairs(Front.recent) do
		if not entry.hurt and now - entry.at <= FRONT_AFTER and entry.record.root.Parent and flatOffset(entry.record, root.Position) <= FRONT_HURT_RANGE then
			entry.hurt = true
			Brain.frontSlack = math.min(FRONT_SLACK_MAX, Brain.frontSlack + FRONT_SLACK_STEP)
			Brain.adapted = Brain.adapted + 1
			Brain.dirty = true
			Vision.log(string.format("hit %d ms after the front dash block, hold longer", (now - entry.at) * 1000))
		end
	end
end

---Let go of every dash being followed.
function Front.reset()
	for _, item in ipairs(Front.list) do
		Block.cut(item)
	end

	table.clear(Front.list)
	table.clear(Front.recent)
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
	Dash.lastAnim = string.format("%s %s", track.Name, tostring(animationNumber(track)))
	if isSideDash(track) then
		Dash.start("anim " .. tostring(animationNumber(track)))
	end
end

---Start watching a dash.
---@param source string what started it
function Dash.start(source)
	local root = getRoot()
	local now = os.clock()
	if not Sophy.settings.dash or not root or (Dash.phase == "watch" and now - Dash.startedAt < 0.3) then
		return
	end

	Dash.phase = "watch"
	Dash.startedAt = now
	Dash.lastAt = now
	Dash.lastPosition = root.Position
	Dash.peak = 0
	Dash.traveled = 0
	Dash.moving = false
	Dash.velocity = nil
	Dash.info = source
	Dash.seenPeak = 0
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
	Dash.seenPeak = math.max(Dash.seenPeak or 0, speed)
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
			Dash.info = string.format("%s  no push, top %.0f", Dash.info, Dash.seenPeak)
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
		for _, key in ipairs({ "shove", "consec", "dash", "block", "learn", "vision", "front", "train", "rings" }) do
			if type(data[key]) == "boolean" then
				Sophy.settings[key] = data[key]
			end
		end

		if type(data.dashScale) == "number" then
			Sophy.settings.dashScale = math.clamp(math.floor(data.dashScale * 20 + 0.5) / 20, 1, 2)
		end

		for name, keyName in pairs(type(data.keys) == "table" and data.keys or {}) do
			if type(keyName) == "string" and table.find(KEY_FEATURES, name) then
				if keyName == "None" then
					Keys[name] = false
				else
					local found, code = pcall(function()
						return Enum.KeyCode[keyName]
					end)

					if found and code then
						Keys[name] = code
					end
				end
			end
		end
	end
end

---Save the switches.
function Config.save()
	pcall(function()
		if not isfolder(FOLDER) then
			makefolder(FOLDER)
		end

		local data = table.clone(Sophy.settings)
		data.keys = {}
		for name, code in pairs(Keys) do
			data.keys[name] = code and code.Name or "None"
		end

		writefile(CONFIG_PATH, httpService:JSONEncode(data))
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
	elseif name == "block" then
		Swings.reset()
	elseif name == "front" then
		Front.reset()
	end

	Config.save()
	Gui.refresh(true)
end

---How a key is written on a card.
---@param code EnumItem|boolean
---@return string
local function keyDisplay(code)
	if not code then
		return "none"
	end

	local short = { LeftBracket = "[", RightBracket = "]", Quote = "'", BackSlash = "\\", Slash = "/", Period = ".", Comma = ",", Semicolon = ";", Equals = "=", Minus = "-", Backquote = "`" }
	return short[code.Name] or code.Name
end

---Draw the keys on the cards as they are bound.
function Gui.keysRefresh()
	for name, chip in pairs(Gui.chips) do
		chip.Text = "key  " .. keyDisplay(Keys[name]) .. (Gui.listening == name and "   press a key" or "")
		chip.TextColor3 = Gui.listening == name and COLORS.text or COLORS.dim
	end
end

---Wait for the next key to bind to a feature. Escape keeps the old one, Backspace clears it.
---@param name string
function Gui.listen(name)
	Gui.listening = Gui.listening ~= name and name or nil
	Gui.keysRefresh()
end

---Take the key that is pressed as the new key of the feature that waits for one.
---@param code EnumItem
---@return boolean used
function Gui.bind(code)
	local name = Gui.listening
	if not name or code == Enum.KeyCode.Unknown then
		return false
	end

	Gui.listening = nil
	if code == Enum.KeyCode.Backspace then
		Keys[name] = false
	elseif code ~= Enum.KeyCode.Escape and code ~= MENU_KEY and code ~= PANIC_KEY then
		for other, bound in pairs(Keys) do
			if other ~= name and bound == code then
				Keys[other] = false
			end
		end

		Keys[name] = code
	end

	Gui.keysRefresh()
	Config.save()
	return true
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

	local pill = create("Frame", { Size = UDim2.fromOffset(40, 22), Position = UDim2.new(1, -54, 0, 14), BackgroundColor3 = COLORS.off, BorderSizePixel = 0 }, card)
	corner(pill, 11)
	local knob = create("Frame", { Size = UDim2.fromOffset(16, 16), Position = UDim2.fromOffset(3, 3), BackgroundColor3 = COLORS.knobOff, BorderSizePixel = 0 }, pill)
	corner(knob, 8)

	local area = create("TextButton", { Text = "", AutoButtonColor = false, BackgroundTransparency = 1, Size = slider and UDim2.new(1, 0, 0, 56) or UDim2.fromScale(1, 1) }, card)
	connect(area.MouseButton1Click, function()
		Sophy.toggle(name)
	end)

	Gui.rows[name] = { pill = pill, knob = knob }

	-- Above the card's own button, so that a click on the key rebinds it instead of switching the feature.
	local chip = create("TextButton", { Text = "", Font = Enum.Font.Gotham, TextColor3 = COLORS.dim, TextSize = 11, TextXAlignment = Enum.TextXAlignment.Left, AutoButtonColor = false, BackgroundTransparency = 1, Size = UDim2.new(1, -80, 0, 16), Position = UDim2.fromOffset(14, 31) }, card)
	Gui.chips[name] = chip
	connect(chip.MouseButton1Click, function()
		Gui.listen(name)
	end)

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
	buildCard(Gui.tabs.Combat.page, "block", "M1 Block", "Blocks enemy M1s as they land.", "'", 0, 1)
	buildCard(Gui.tabs.Combat.page, "learn", "Brain", "Learns when M1s land and adapts block as you play.", "\\", 1, 1)
	buildCard(Gui.tabs.Combat.page, "front", "Front Dash Block", "Blocks a front dash coming at you.", "/", 0, 2)
	buildCard(Gui.tabs.Combat.page, "train", "Front Training", "Blocks front dashes with M1 Block on, to learn them.", ",", 1, 2)
	buildCard(Gui.tabs.Vision.page, "vision", "Vision", "Shows what the brain sees on your game screen.", ".", 0, 0)
	buildCard(Gui.tabs.Vision.page, "rings", "Reach rings", "Draws how far block reaches around you.", "", 1, 0)
	buildCard(Gui.tabs.Movement.page, "dash", "Side Dash Booster", "", ";", 0, 0, true)

	Gui.stats = label(window, { Text = "", TextColor3 = COLORS.dim, TextSize = 11, TextWrapped = true, TextYAlignment = Enum.TextYAlignment.Top, Size = UDim2.fromOffset(SIDE_WIDTH - 28, 130), Position = UDim2.fromOffset(18, WINDOW_HEIGHT - 212) })
	label(window, { Text = "Right Shift  menu\nDelete  unload\nclick a key to rebind", TextColor3 = COLORS.dim, TextSize = 11, TextYAlignment = Enum.TextYAlignment.Top, Size = UDim2.fromOffset(SIDE_WIDTH - 28, 46), Position = UDim2.fromOffset(18, WINDOW_HEIGHT - 70) })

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

	local brainPage = Gui.tabs.Brain.page
	Gui.brainText = label(brainPage, { Text = "", Font = Enum.Font.Code, TextColor3 = COLORS.text, TextSize = 11, TextWrapped = true, TextYAlignment = Enum.TextYAlignment.Top, Size = UDim2.new(1, 0, 1, -44), Position = UDim2.fromOffset(0, 0) })
	local forget = create("TextButton", { Text = "Forget everything", Font = Enum.Font.GothamMedium, TextSize = 12, TextColor3 = COLORS.text, AutoButtonColor = false, BackgroundColor3 = COLORS.off, BorderSizePixel = 0, Size = UDim2.fromOffset(150, 30), Position = UDim2.new(0, 0, 1, -34) }, brainPage)
	corner(forget, 8)
	connect(forget.MouseButton1Click, function()
		Brain.forget()
	end)

	Gui.keysRefresh()
	Gui.select("Combat")
	Gui.refresh(false)
end

---How an event reads: as good news, a warning, a hit we took, or just information.
---@param text string
---@return string
local function toneOf(text)
	if string.find(text, "^hit ") or string.find(text, "no block") then
		return "bad"
	end

	if string.find(text, "^learned") or string.find(text, "clean") or string.find(text, "dash block") or string.find(text, "trained") or string.find(text, "blocked again") then
		return "good"
	end

	if string.find(text, "^string hit") or string.find(text, "left out") or string.find(text, "^dropped") or string.find(text, "unsure") or string.find(text, "goes through") then
		return "warn"
	end

	return "info"
end

---Flash the edges of the screen for a moment.
---@param color Color3
function Vision.flash(color)
	local frame = Vision.flashFrame
	if not frame or not Sophy.settings.vision then
		return
	end

	frame.BackgroundColor3 = color
	frame.BackgroundTransparency = 0.82
	tweenService:Create(frame, TweenInfo.new(0.35, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { BackgroundTransparency = 1 }):Play()
end

---Write a line in the event list on the screen. A hit we took flashes the screen red.
---@param text string
---@param tone string?
function Vision.log(text, tone)
	tone = tone or toneOf(text)
	if tone == "bad" then
		Vision.flash(VISION_RED)
	end

	table.insert(Vision.events, { text = text, at = os.clock(), tone = tone })
	while #Vision.events > VISION_EVENTS do
		table.remove(Vision.events, 1)
	end
end

---Make the overlay: one screen gui with the corner panel, and a tag for each enemy on demand.
function Vision.build()
	local screen = create("ScreenGui", { Name = "SophyVision", ResetOnSpawn = false, ZIndexBehavior = Enum.ZIndexBehavior.Sibling, DisplayOrder = 998, IgnoreGuiInset = false, Enabled = false })
	local success = pcall(function()
		screen.Parent = (gethui and gethui()) or coreGui
	end)

	if not success then
		screen.Parent = localPlayer:WaitForChild("PlayerGui")
	end

	Maid.give(screen)
	Vision.screen = screen
	Vision.panel = create("TextLabel", { Name = "Panel", Text = "", Font = Enum.Font.Code, TextSize = 13, TextColor3 = Color3.fromRGB(232, 232, 238), TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Top, BackgroundColor3 = Color3.fromRGB(12, 12, 16), BackgroundTransparency = 0.35, BorderSizePixel = 0, Size = UDim2.fromOffset(370, 214), Position = UDim2.fromOffset(12, 12), RichText = true }, screen)
	corner(Vision.panel, 8)
	create("UIPadding", { PaddingLeft = UDim.new(0, 10), PaddingTop = UDim.new(0, 8) }, Vision.panel)

	Vision.flashFrame = create("Frame", { Name = "Flash", Size = UDim2.fromScale(1, 1), BackgroundColor3 = VISION_RED, BackgroundTransparency = 1, BorderSizePixel = 0, ZIndex = 0, Active = false }, screen)

	-- The reach rings lie on the ground around us. If they cannot be made here, the overlay goes without them.
	pcall(function()
		local folder = Instance.new("Folder")
		folder.Name = "SophyRings"
		folder.Parent = (gethui and gethui()) or coreGui
		Maid.give(folder)

		local function ring()
			local adornment = Instance.new("CylinderHandleAdornment")
			adornment.Height = 0.06
			adornment.Transparency = 0.45
			adornment.AlwaysOnTop = true
			adornment.ZIndex = 1
			adornment.Visible = false
			adornment.CFrame = CFrame.new(0, -2.9, 0) * CFrame.Angles(math.rad(90), 0, 0)
			adornment.Parent = folder
			return adornment
		end

		Vision.rings = { block = ring(), consec = ring() }
	end)
end

---Show one reach ring, or hide it.
---@param adornment Instance?
---@param root BasePart?
---@param radius number
---@param color Color3
function Vision.ring(adornment, root, radius, color)
	if not adornment then
		return
	end

	adornment.Visible = root ~= nil
	if root then
		adornment.Adornee = root
		adornment.Radius = radius
		adornment.InnerRadius = math.max(radius - 0.25, 0)
		adornment.Color3 = color
	end
end

---The tag that follows one enemy: two lines of text and a bar of the swing's time.
---@param record table
---@return table
function Vision.tag(record)
	local tag = Vision.tags[record]
	if tag then
		return tag
	end

	local frame = create("Frame", { Size = UDim2.fromOffset(VISION_BAR + 20, 48), BackgroundTransparency = 1, Visible = false }, Vision.screen)
	local text = create("TextLabel", { Text = "", Font = Enum.Font.Code, TextSize = 12, TextColor3 = Color3.fromRGB(232, 232, 238), TextStrokeTransparency = 0.4, BackgroundTransparency = 1, Size = UDim2.fromOffset(VISION_BAR + 20, 28), Position = UDim2.fromOffset(0, 0) }, frame)
	local bar = create("Frame", { BackgroundColor3 = Color3.fromRGB(20, 20, 26), BackgroundTransparency = 0.2, BorderSizePixel = 0, Size = UDim2.fromOffset(VISION_BAR, 8), Position = UDim2.fromOffset(10, 32) }, frame)
	local window = create("Frame", { BorderSizePixel = 0, Size = UDim2.fromScale(0.2, 1) }, bar)
	local hit = create("Frame", { BackgroundColor3 = Color3.fromRGB(255, 255, 255), BorderSizePixel = 0, Size = UDim2.new(0, 2, 1, 4), Position = UDim2.fromScale(0.5, -0.25) }, bar)
	local cursor = create("Frame", { BackgroundColor3 = Color3.fromRGB(255, 70, 70), BorderSizePixel = 0, Size = UDim2.new(0, 2, 1, 4), Position = UDim2.fromScale(0, -0.25) }, bar)

	tag = { frame = frame, text = text, bar = bar, window = window, hit = hit, cursor = cursor }
	Vision.tags[record] = tag
	return tag
end

---What the brain makes of an enemy right now: the swing it is timing, or the newest one it is only watching.
---@param record table
---@param now number
---@return table? view
function Vision.view(record, now)
	for _, item in ipairs(Consec.list) do
		if item.record == record then
			local status, color = "in reach, waiting", VISION_YELLOW
			if item.holding then
				status, color = "BLOCKING", VISION_GREEN
			elseif item.distance and item.distance > consecReach() then
				status, color = string.format("out of reach (%.1f)", item.distance), VISION_RED
			end

			return { kind = "STRING", id = CONSEC_ID, began = item.began, hitAt = item.endsAt, from = item.began, to = item.endsAt, status = status, color = color, lead = 0, tail = 0 }
		end
	end

	for _, item in ipairs(Swings.list) do
		if item.record == record then
			local status, color = "waiting", VISION_YELLOW
			if item.holding then
				status, color = "BLOCKING", VISION_GREEN
			elseif item.failed and now >= item.hitAt - item.lead - item.ping then
				status, color = "no block: " .. item.failed, VISION_RED
			elseif now >= item.hitAt - item.lead - item.ping then
				status, color = "armed", VISION_YELLOW
			end

			return { kind = "M1", conf = Brain.confidence(item.id), id = item.id, began = item.began, hitAt = item.hitAt, from = item.hitAt - item.lead - item.ping, to = item.hitAt + item.tail, status = status, color = color, lead = item.lead, tail = item.tail }
		end
	end

	local newest
	for _, entry in ipairs(Brain.recent) do
		if entry.record == record and now - entry.began < 1.2 and (not newest or entry.began > newest.began) then
			newest = entry
		end
	end

	if not newest then
		local move = record.lastMove
		if move and now - move.at < 0.9 then
			local duration = Moves.duration(move.id) or 0.3
			local kind = move.known and Brain.dashes[move.id] or nil
			local text = kind and string.upper(kind) .. " DASH" or "DASH?"
			local status = "learning"
			if kind == "front" then
				status = Sophy.settings.front and "front block on" or (Front.training() and "front training" or "front block off")
			elseif kind == "side" then
				status = Sophy.settings.block and "side block on" or "side block off"
			elseif kind then
				status = "ignored"
			end

			return { kind = text, id = move.id, began = move.at, hitAt = move.at + duration, from = move.at, to = move.at + duration, status = status, color = kind and VISION_BLUE or VISION_ORANGE, lead = 0, tail = 0 }
		end

		return nil
	end

	local hit, margin = Brain.estimate(newest.id)
	local hitAt = newest.began + hit / newest.speed
	local known = SWING_IDS[newest.id] or Brain.found[newest.id]
	return { kind = known and "M1" or "???", conf = Brain.confidence(newest.id), id = newest.id, began = newest.began, hitAt = hitAt, from = hitAt - margin, to = hitAt + margin, status = known and "block off" or "learning", color = known and VISION_BLUE or VISION_ORANGE, lead = margin, tail = margin }
end

---Draw one frame of the overlay.
---@param now number
function Vision.step(now)
	if not Vision.screen then
		return
	end

	local on = Sophy.settings.vision
	Vision.screen.Enabled = on
	local camera = workspace.CurrentCamera
	local root = getRoot()

	-- The rings around us: how far M1 block and the strings reach, green while block is held.
	local rings = Vision.rings
	if rings then
		local drawn = on and Sophy.settings.rings and root
		local blocking, stringing = false, false
		for _, item in ipairs(Swings.list) do
			blocking = blocking or item.holding
		end

		for _, item in ipairs(Consec.list) do
			stringing = stringing or item.holding
		end

		Vision.ring(rings.block, drawn and Sophy.settings.block and root or nil, SWING_RANGE + (Sophy.settings.learn and Brain.rangeBonus or 0), blocking and VISION_GREEN or VISION_CYAN)
		Vision.ring(rings.consec, drawn and Sophy.settings.consec and root or nil, consecReach(), stringing and VISION_GREEN or VISION_YELLOW)
	end

	if not on or not camera or not root then
		return
	end

	for record, tag in pairs(Vision.tags) do
		if not record.alive or not record.root or not record.root.Parent then
			tag.frame:Destroy()
			Vision.tags[record] = nil
		end
	end

	-- Read every enemy first, so the one whose swing lands next can be told from the others.
	local range = SWING_RANGE + (Sophy.settings.learn and Brain.rangeBonus or 0)
	local shown, threat = {}, nil
	for _, record in pairs(Enemies.byModel) do
		if record.ready and record.alive and record.root.Parent then
			local distance = flatOffset(record, root.Position)
			local tag = Vision.tag(record)
			local position = camera:WorldToScreenPoint(record.root.Position + Vector3.new(0, 3.6, 0))
			if distance > VISION_RANGE or position.Z <= 0 then
				tag.frame.Visible = false
			else
				local entry = { record = record, tag = tag, position = position, distance = distance, view = Vision.view(record, now) }
				table.insert(shown, entry)
				local view = entry.view
				if view and view.kind ~= "???" and view.status ~= "block off" and view.status ~= "ignored" and view.hitAt - now >= -0.15 and (not threat or view.hitAt < threat.view.hitAt) then
					threat = entry
				end
			end
		end
	end

	for _, entry in ipairs(shown) do
		local tag, view, distance = entry.tag, entry.view, entry.distance
		local first = entry == threat
		tag.frame.Visible = true
		tag.frame.Position = UDim2.fromOffset(entry.position.X - (VISION_BAR + 20) / 2, entry.position.Y - 50)
		tag.bar.Visible = view ~= nil
		tag.text.TextSize = first and 14 or 12
		tag.text.TextTransparency = view and (first and 0 or 0.3) or 0.5
		tag.text.TextStrokeTransparency = first and 0.1 or 0.55
		tag.bar.BackgroundTransparency = first and 0.05 or 0.5
		if not view then
			tag.text.Text = string.format("%.0f st  %.0f/s", distance, flatVelocity(entry.record).Magnitude)
			tag.text.TextColor3 = COLORS.dim
		else
			local total = math.max(view.to, view.hitAt) + 0.15 - view.began
			local function at(time)
				return math.clamp((time - view.began) / total, 0, 1)
			end

			local reach = distance <= range and "in reach" or "OUT of reach"
			tag.text.Text = string.format("%s%s %d%s  %.0f st  %s\n%s  t %.2f  hit %.2f  -%d +%d ms", first and "> " or "", view.kind, view.id, view.conf and string.format("  c%d%%", view.conf * 100) or "", distance, reach, view.status, now - view.began, view.hitAt - view.began, view.lead * 1000, view.tail * 1000)
			tag.text.TextColor3 = view.color
			tag.window.BackgroundColor3 = view.color
			tag.window.Position = UDim2.fromScale(at(view.from), 0)
			tag.window.Size = UDim2.fromScale(math.max(at(view.to) - at(view.from), 0.01), 1)
			tag.hit.Position = UDim2.new(at(view.hitAt), -1, -0.25, 0)
			tag.cursor.Position = UDim2.new(at(now), -1, -0.25, 0)
		end
	end

	if now - Vision.textAt < 0.1 then
		return
	end

	Vision.textAt = now
	while #Vision.events > 0 and now - Vision.events[1].at > VISION_EVENT_KEEP do
		table.remove(Vision.events, 1)
	end

	local found = 0
	for _ in pairs(Brain.found) do
		found = found + 1
	end

	local dashesKnown = 0
	for _ in pairs(Brain.dashes) do
		dashesKnown = dashesKnown + 1
	end

	local function chip(name, label)
		return string.format('<font color="#%s">%s</font>', Sophy.settings[name] and TONES.good or "6b6b78", label)
	end

	local upcoming = "none"
	if threat then
		upcoming = string.format("%s  %s %d  in %d ms  %s", threat.record.model.Name, threat.view.kind, threat.view.id, math.max(threat.view.hitAt - now, 0) * 1000, threat.view.status)
	end

	local lines = {
		string.format("<b>SOPHY VISION</b>   %s  %s  %s  %s  %s  %s", chip("shove", "shove"), chip("consec", "string"), chip("block", "block"), chip("front", "front"), chip("train", "train"), chip("learn", "learn")),
		string.format("<font color=\"#%s\">next  %s</font>", TONES.info, upcoming),
		string.format("lead +%d  tail +%d  reach %.1f (+%.1f)  string %.1f", Brain.leadBias * 1000, Brain.tailBias * 1000, range, Brain.rangeBonus, consecReach()),
		string.format("hits %d  adapted %d  learned %d  dashes %d  odd %d", Brain.hits, Brain.adapted, found, dashesKnown, Brain.outliers),
		string.format("front blocks %d  training %d/%d  hold +%d ms", Sophy.frontCount, math.min(Brain.frontBlocks, FRONT_GRAD), FRONT_GRAD, Brain.frontSlack * 1000),
		Block.holding and string.format('<font color="#%s"><b>BLOCK UP</b></font>', TONES.good) or '<font color="#6b6b78">block down</font>',
		"",
	}

	for _, event in ipairs(Vision.events) do
		table.insert(lines, string.format('<font color="#%s">%s</font>', TONES[event.tone] or TONES.info, event.text))
	end

	Vision.panel.Text = table.concat(lines, "\n")
end

---Keep the counts in the window current.
---@param now number
function Gui.tick(now)
	if now - Gui.statsAt < 0.25 or not Gui.stats then
		return
	end

	Gui.statsAt = now
	if Gui.brainText and Gui.tabs.Brain.page.Visible then
		Gui.brainText.Text = Brain.report()
	end

	Gui.stats.Text = string.format("shove  %d\nconsecutive  %d\nm1 block  %d\nside dash  %d\nbrain  %d hits  %d new  %d adapted\nlead +%d  tail +%d  reach +%.1f\n%s", Sophy.shoveCount, Sophy.consecCount, Sophy.blockCount, Sophy.dashCount, Brain.hits, Brain.promoted, Brain.adapted, Brain.leadBias * 1000, Brain.tailBias * 1000, Brain.rangeBonus, (Dash.info or "") .. "\n" .. (Dash.lastAnim or ""))
end

---Unload: let go of everything and remove the window.
function Sophy.detach()
	if Sophy.dead then
		return
	end

	Sophy.dead = true
	Shove.reset()
	Consec.reset()
	Swings.reset()
	Front.reset()
	Dash.reset()
	Block.reset()
	Brain.save()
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

		if Gui.bind(input.KeyCode) then
			return
		end

		local key = input.KeyCode
		if key == DASH_INPUT and Sophy.settings.dash and (userInputService:IsKeyDown(Enum.KeyCode.A) or userInputService:IsKeyDown(Enum.KeyCode.D)) then
			Dash.start("Q side")
		end

		if key == MENU_KEY then
			Gui.window.Visible = not Gui.window.Visible
		elseif key == PANIC_KEY then
			Sophy.detach()
		else
			for _, name in ipairs(KEY_FEATURES) do
				if Keys[name] and Keys[name] == key then
					Sophy.toggle(name)
					break
				end
			end
		end
	end)
end

---One frame of work. Each part runs in its own guard, and block is updated last so that nothing can leave it stuck.
local function onStep()
	local now = os.clock()
	guard("sweep", Enemies.sweep, now)
	guard("shove", Shove.step, now)
	guard("consecutive", Consec.step, now)
	guard("swings", Swings.step, now)
	guard("dash", Dash.step, now)
	guard("motion", Enemies.track, now)
	guard("moves", Moves.step, now)
	guard("front", Front.step, now)
	guard("hold", Block.update, now)
	guard("brain", Brain.step, now)
	guard("vision", Vision.step, now)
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
	Brain.load()
	for id in pairs(DASH_IDS) do
		Brain.dashes[id] = Brain.dashes[id] or "side"
	end

	Gui.build()
	Vision.build()
	bindKeys()
	shared.Sophy = Sophy

	task.spawn(Enemies.start)

	connect(localPlayer.CharacterAdded, function(character)
		Dash.attach(character)
		Brain.attach(character)
	end)

	if localPlayer.Character then
		task.spawn(Dash.attach, localPlayer.Character)
		task.spawn(Brain.attach, localPlayer.Character)
	end

	connect(runService.Heartbeat, onStep)
end

xpcall(initializeScript, onInitializeError)
