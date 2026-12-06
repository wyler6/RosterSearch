--[[----------------------------------------------------------------------------
	Roster Search
	Adds a search box to the Guild & Communities roster. Members that do not match
	are dimmed in place, and a match count and scrollbar markers help you find the
	ones that do.

	TAINT RULE: never write to Blizzard's roster; only read it and draw our own
	overlays. Filtering the list (swapping the ScrollBox data provider, calling
	RefreshListDisplay / SetExpanded / ScrollTo*, etc. from addon code) taints the
	rows, which later taints the member detail frame and makes protected calls such
	as C_GuildInfo.SetNote fail with "blocked from an action only available to the
	Blizzard UI" until /reload. So we do none of that:
	  - Blizzard's list keeps every row, scrolls normally and stays clickable.
	  - Our own textures (children of a RosterSearch frame, anchored to the rows)
	    are drawn over non-matching rows.
	  - Reads of Blizzard state are limited to Lua field reads, read-only C widget
	    queries, and accessors that only return data (GetDataProvider, GetSize,
	    GetCollection, GetFrames, frame:GetElementData).
	  - hooksecurefunc / HookScript are the only ways we attach to Blizzard code.
	Do not reintroduce data-provider swapping.
------------------------------------------------------------------------------]]

local ADDON = ...

local MAX_MARKS = 200
local RECOMPUTE_INTERVAL = 1     -- seconds between count/marker/cache refreshes
local DIM_ALPHA = 0.6

local tokens = {}                -- lowercased search terms; all must match
local setupDone = false
local searchDirty = false        -- search text changed since the last recompute

-- memberInfo -> boolean. Weak keys so Blizzard's tables are never kept alive.
local matchCache = setmetatable({}, { __mode = "k" })

local function SetSearchText(text)
	wipe(tokens)
	for word in string.gmatch(string.lower(text or ""), "%S+") do
		tokens[#tokens + 1] = word
	end
end

local function TokensKey()
	return table.concat(tokens, " ")
end

-- Secret values (restricted states such as instances/combat) cannot be used in
-- string operations or comparisons from addon code; treat them as empty.
local function IsSecret(v)
	return issecretvalue and issecretvalue(v) or false
end

local function Text(v)
	if type(v) == "string" and not IsSecret(v) then return v end
	return ""
end

local function Matches(memberInfo)
	local className
	local classID = memberInfo.classID
	if classID and not IsSecret(classID) then
		local classInfo = C_CreatureInfo.GetClassInfo(classID)
		className = classInfo and classInfo.className
	end
	local hay = string.lower(table.concat({
		Text(memberInfo.name),
		Text(className),
		Text(memberInfo.zone),
		Text(memberInfo.guildRank),
		Text(memberInfo.memberNote),
		Text(memberInfo.officerNote),
		Text(memberInfo.profession1Name),
		Text(memberInfo.profession2Name),
	}, "\n"))

	for i = 1, #tokens do
		local token = tokens[i]
		local level = tonumber(token)
		if level then
			local memberLevel = memberInfo.level
			-- Unknown (secret) level: don't exclude on uncertainty.
			if not IsSecret(memberLevel) and memberLevel ~= level then return false end
		elseif not string.find(hay, token, 1, true) then
			return false
		end
	end
	return true
end

-- Runs under pcall (see IsMatch), so any error counts as a match.
local function MatchCached(memberInfo)
	local cached = matchCache[memberInfo]
	if cached ~= nil then return cached end
	local result = Matches(memberInfo)
	matchCache[memberInfo] = result
	return result
end

local function IsMatch(memberInfo)
	local ok, result = pcall(MatchCached, memberInfo)
	if not ok then return true end
	return result
end

-- Row kinds. Mirrors the elementData built by CommunitiesMemberListMixin:RefreshListDisplay:
-- {memberInfo=...}, {invitationHeaderCount=n}, {invitationInfo=...}.
local KIND_OTHER, KIND_MEMBER, KIND_INVITE = 0, 1, 2

local function ClassifyRaw(elementData)
	if elementData.invitationHeaderCount or elementData.invitationInfo then
		return KIND_INVITE
	end
	local memberInfo = elementData.memberInfo
	if memberInfo and not memberInfo.professionHeaderId then
		return KIND_MEMBER, memberInfo
	end
	return KIND_OTHER   -- profession header
end

-- Returns kind[, memberInfo]. On any error: KIND_OTHER (never dim, never count).
local function Classify(elementData)
	if type(elementData) ~= "table" then return KIND_OTHER end
	local ok, kind, memberInfo = pcall(ClassifyRaw, elementData)
	if not ok then return KIND_OTHER end
	return kind, memberInfo
end

local function Setup()
	if setupDone then return end
	local ml = CommunitiesFrame and CommunitiesFrame.MemberList
	if not ml then return end
	setupDone = true

	local scrollBox = ml.ScrollBox
	local scrollBar = ml.ScrollBar

	----------------------------------------------------------------------------
	-- Search box
	----------------------------------------------------------------------------
	local box = CreateFrame("EditBox", "RosterSearchBox", ml, "SearchBoxTemplate")
	box:SetSize(170, 20)
	box:SetAutoFocus(false)
	box:SetMaxLetters(50)

	-- Sit left of Blizzard's member-list dropdown when one is visible.
	local dropdowns = { CommunitiesFrame.GuildMemberListDropdown, CommunitiesFrame.CommunityMemberListDropdown }
	local function PositionBox()
		box:ClearAllPoints()
		for _, dropdown in pairs(dropdowns) do
			if dropdown:IsShown() then
				box:SetPoint("RIGHT", dropdown, "LEFT", -8, 0)
				return
			end
		end
		box:SetPoint("RIGHT", ml, "TOPRIGHT", 0, 26 + ml.ShowOfflineButton:GetHeight() / 2)
	end
	PositionBox()
	box:HookScript("OnShow", PositionBox)
	for _, dropdown in pairs(dropdowns) do
		dropdown:HookScript("OnShow", PositionBox)
		dropdown:HookScript("OnHide", PositionBox)
	end
	box:SetShown(ml.expandedDisplay and true or false)

	hooksecurefunc(ml, "SetExpandedDisplay", function(_, expanded)
		box:SetShown(expanded and true or false)
	end)

	local lastKey = ""
	box:HookScript("OnTextChanged", function(self)
		SetSearchText(self:GetText())
		local key = TokensKey()
		if key == lastKey then return end
		lastKey = key
		wipe(matchCache)
		searchDirty = true
	end)

	box:HookScript("OnEnterPressed", function(self)
		self:ClearFocus()
	end)

	box:HookScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_TOP")
		GameTooltip:SetText("Search roster")
		GameTooltip:AddLine("Name, class, zone, rank, notes, professions. Members that don't match are dimmed.", 1, 1, 1, true)
		GameTooltip:AddLine("A number matches level exactly. Multiple words must all match.", 1, 1, 1, true)
		GameTooltip:Show()
	end)
	box:HookScript("OnLeave", function()
		GameTooltip:Hide()
	end)

	CommunitiesFrame:HookScript("OnHide", function()
		box:SetText("")
		box:ClearFocus()
	end)

	----------------------------------------------------------------------------
	-- Our own frames: dim overlays, match count, scrollbar markers
	----------------------------------------------------------------------------
	local scrollTarget = scrollBox.ScrollTarget or scrollBox

	-- Overlay container. Draws above the rows, clipped to the list, never
	-- intercepts the mouse, so clicks and hovers reach Blizzard's rows.
	local container = CreateFrame("Frame", nil, scrollBox)
	container:SetAllPoints(scrollBox)
	container:SetClipsChildren(true)
	container:EnableMouse(false)
	container:SetFrameLevel(scrollTarget:GetFrameLevel() + 10)

	local overlays = {}          -- pool of textures
	local overlayRow = {}        -- texture -> row it is currently anchored to
	local overlaysShown = 0

	local function GetOverlay(i)
		local tex = overlays[i]
		if not tex then
			tex = container:CreateTexture(nil, "OVERLAY")
			tex:SetColorTexture(0, 0, 0, DIM_ALPHA)
			overlays[i] = tex
		end
		return tex
	end

	local countText = box:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
	countText:SetPoint("RIGHT", box, "LEFT", -6, 0)
	countText:Hide()

	local markerFrame = CreateFrame("Frame", nil, scrollBar)
	markerFrame:EnableMouse(false)
	markerFrame:SetWidth(4)
	local markers = {}           -- pool of textures
	local markersShown = 0
	local bucketUsed = {}        -- scratch: one mark per 1/MAX_MARKS slice
	local markerTrack            -- track the marker frame is anchored to

	local function GetMarker(i)
		local tex = markers[i]
		if not tex then
			tex = markerFrame:CreateTexture(nil, "OVERLAY")
			tex:SetColorTexture(1, 0.82, 0, 1)
			tex:SetSize(4, 2)
			markers[i] = tex
		end
		return tex
	end

	local function AnchorMarkerFrame()
		local track = scrollBar.Track or scrollBar
		if markerTrack ~= track then
			markerTrack = track
			markerFrame:ClearAllPoints()
			markerFrame:SetPoint("TOPLEFT", track, "TOPLEFT", -5, 0)
			markerFrame:SetPoint("BOTTOMLEFT", track, "BOTTOMLEFT", -5, 0)
		end
		return track
	end

	local countedProvider, countedSize, countedHeight
	local lastRecompute = 0
	local matchCount = 0

	-- Count matching members and lay out scrollbar markers.
	local function Recompute(now)
		lastRecompute = now
		searchDirty = false
		wipe(matchCache)

		local track = AnchorMarkerFrame()
		local provider = scrollBox:GetDataProvider()
		countedProvider = provider
		countedHeight = track:GetHeight()
		matchCount = 0
		markersShown = 0
		wipe(bucketUsed)

		local size = provider and provider:GetSize() or 0
		countedSize = size
		if size > 0 then
			local collection = provider:GetCollection()
			local height = countedHeight   -- track height; markerFrame spans it
			for index = 1, size do
				local kind, memberInfo = Classify(collection[index])
				if kind == KIND_MEMBER and IsMatch(memberInfo) then
					matchCount = matchCount + 1
					local frac = (index - 1) / size
					local bucket = math.floor(frac * MAX_MARKS) + 1
					if not bucketUsed[bucket] then
						bucketUsed[bucket] = true
						markersShown = markersShown + 1
						local mark = GetMarker(markersShown)
						mark:ClearAllPoints()
						mark:SetPoint("TOPLEFT", markerFrame, "TOPLEFT", 0, -frac * height)
						mark:Show()
					end
				end
			end
		end
		for i = markersShown + 1, #markers do
			markers[i]:Hide()
		end

		if matchCount == 0 then
			countText:SetText("No matches")
		elseif matchCount == 1 then
			countText:SetText("1 match")
		else
			countText:SetText(matchCount .. " matches")
		end
	end

	-- Dim visible rows that don't match. Overlays are anchored to the rows, so
	-- they follow scrolling by themselves; what changes per frame is which
	-- member a (recycled) row is showing.
	local function UpdateOverlays()
		-- Toplevel raising can shift frame levels; keep ours above the rows.
		local level = scrollTarget:GetFrameLevel() + 10
		if container:GetFrameLevel() ~= level then
			container:SetFrameLevel(level)
		end

		local used = 0
		local frames = scrollBox:GetFrames()
		for i = 1, #frames do
			local row = frames[i]
			if row:IsShown() and row.GetElementData then
				local kind, memberInfo = Classify(row:GetElementData())
				local dim
				if kind == KIND_MEMBER then
					dim = not IsMatch(memberInfo)
				else
					dim = (kind == KIND_INVITE)
				end
				if dim then
					used = used + 1
					local tex = GetOverlay(used)
					if overlayRow[tex] ~= row then
						overlayRow[tex] = row
						tex:ClearAllPoints()
						tex:SetAllPoints(row)
					end
					tex:Show()
				end
			end
		end
		for i = used + 1, overlaysShown do
			overlays[i]:Hide()
		end
		overlaysShown = used
	end

	local active = false
	local function Deactivate()
		if not active then return end
		active = false
		for i = 1, overlaysShown do overlays[i]:Hide() end
		overlaysShown = 0
		for i = 1, #markers do markers[i]:Hide() end
		markersShown = 0
		countText:Hide()
		wipe(matchCache)
	end

	local driver = CreateFrame("Frame")
	driver:SetScript("OnUpdate", function()
		if #tokens == 0 or not box:IsVisible() then
			Deactivate()
			return
		end

		local now = GetTime()
		local provider = scrollBox:GetDataProvider()
		local size = provider and provider:GetSize() or 0
		local track = scrollBar.Track or scrollBar
		if not active
			or searchDirty
			or provider ~= countedProvider
			or size ~= countedSize
			or track:GetHeight() ~= countedHeight
			or now - lastRecompute >= RECOMPUTE_INTERVAL then
			active = true
			Recompute(now)
			countText:Show()
		end

		markerFrame:SetFrameLevel(scrollBar:GetFrameLevel() + 5)
		UpdateOverlays()
	end)
end

local function IsLoaded(name)
	if C_AddOns and C_AddOns.IsAddOnLoaded then
		return C_AddOns.IsAddOnLoaded(name)
	end
	return IsAddOnLoaded(name)
end

local events = CreateFrame("Frame")
events:RegisterEvent("ADDON_LOADED")
events:SetScript("OnEvent", function(self, _, name)
	if name == ADDON then
		if IsLoaded("Blizzard_Communities") then
			Setup()
			self:UnregisterEvent("ADDON_LOADED")
		end
	elseif name == "Blizzard_Communities" then
		Setup()
		self:UnregisterEvent("ADDON_LOADED")
	end
end)
