--[[----------------------------------------------------------------------------
	Roster Search
	Adds a search box to the Guild & Communities roster that filters members.

	Blizzard's member tables are never modified (sorting, "Show Offline Members"
	and other addons read them). Instead we let RefreshListDisplay build its list
	as usual and then swap the ScrollBox's data provider for a filtered copy.
------------------------------------------------------------------------------]]

local ADDON = ...

local tokens = {}       -- lowercased search terms; all must match
local setupDone = false

local function SetSearchText(text)
	wipe(tokens)
	for word in string.gmatch(string.lower(text or ""), "%S+") do
		tokens[#tokens + 1] = word
	end
end

local function TokensKey()
	return table.concat(tokens, " ")
end

local function Matches(memberInfo)
	local className
	if memberInfo.classID then
		local classInfo = C_CreatureInfo.GetClassInfo(memberInfo.classID)
		className = classInfo and classInfo.className
	end
	local hay = string.lower(table.concat({
		memberInfo.name or "",
		className or "",
		memberInfo.zone or "",
		memberInfo.guildRank or "",
		memberInfo.memberNote or "",
		memberInfo.officerNote or "",
		memberInfo.profession1Name or "",
		memberInfo.profession2Name or "",
	}, "\n"))

	for i = 1, #tokens do
		local token = tokens[i]
		local level = tonumber(token)
		if level then
			if memberInfo.level ~= level then return false end
		elseif not string.find(hay, token, 1, true) then
			return false
		end
	end
	return true
end

local function FilterList(self)
	if #tokens == 0 or not self.expandedDisplay then return end

	local src = self.ScrollBox:GetDataProvider()
	if not src then return end

	local filtered = CreateDataProvider()
	local pendingHeader
	for _, elementData in src:EnumerateEntireRange() do
		local memberInfo = elementData.memberInfo
		if memberInfo and memberInfo.professionHeaderId then
			if memberInfo.professionHeaderCollapsed then
				filtered:Insert(elementData)
				pendingHeader = nil
			else
				pendingHeader = elementData
			end
		elseif memberInfo and Matches(memberInfo) then
			-- Sections with no matches never get their header inserted.
			if pendingHeader then
				filtered:Insert(pendingHeader)
				pendingHeader = nil
			end
			filtered:Insert(elementData)
		end
		-- Pending invitations are dropped while filtering.
	end

	self.ScrollBox:SetDataProvider(filtered, ScrollBoxConstants.RetainScrollPosition)
	self.ScrollBox:ForEachFrame(function(button)
		button:SetExpanded(self.expandedDisplay)
	end)
end

local function Setup()
	if setupDone then return end
	local ml = CommunitiesFrame and CommunitiesFrame.MemberList
	if not ml then return end
	setupDone = true

	hooksecurefunc(ml, "RefreshListDisplay", FilterList)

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
		ml:RefreshListDisplay()
		ml.ScrollBox:ScrollToBegin()
	end)

	box:HookScript("OnEnterPressed", function(self)
		self:ClearFocus()
	end)

	box:HookScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_TOP")
		GameTooltip:SetText("Search roster")
		GameTooltip:AddLine("Name, class, zone, rank, notes, professions.", 1, 1, 1, true)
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
