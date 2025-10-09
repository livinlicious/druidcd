-- DCD - BigWigs cooldown data collector with local storage
local DCD = {
    cooldowns = {},  -- [playerName][spellKey] = timestamp
    syncInProgress = false,
    lastSyncTime = 0,
    autoSyncInterval = 60,  -- 60 seconds between checks (normal mode)
    nextSpellToCheck = "brez",  -- Alternate between brez and tranquility
    testMode = false,  -- Test mode = 10sec intervals + debug output
    enabled = true,  -- Master on/off toggle
}

-- Spell definitions with cooldown durations
local SPELLS = {
    brez = {
        name = "Rebirth",
        duration = 1800,  -- 30 minutes
    },
    tranquility = {
        name = "Tranquility",
        duration = 600,  -- 10 minutes
    }
}

-- Storage for original BigWigs function
local originalBigWigsMessage = nil

-- Temporary data collection during sync
local tempSyncData = {}
local syncStartTime = 0

-- Hook into BigWigs message system
local function HookBigWigsMessages()
    if not BigWigsSpellRequests or not BigWigsSpellRequests.Message then
        return false
    end

    if not originalBigWigsMessage then
        originalBigWigsMessage = BigWigsSpellRequests.Message
    end

    BigWigsSpellRequests.Message = function(self, text, color, noraidsay, sound, broadcastonly)
        -- Capture cooldown responses during sync
        if DCD.syncInProgress and text then
            if DCD.testMode then
                DEFAULT_CHAT_FRAME:AddMessage("|cFFFFFF00[DCD Debug]|r BW Message: " .. text)
            end
            local playerName, spellKey, cooldown = DCD:ParseCooldownMessage(text)
            if playerName and spellKey and (spellKey == "brez" or spellKey == "tranquility") then
                if DCD.testMode then
                    DEFAULT_CHAT_FRAME:AddMessage("|cFFFFFF00[DCD Debug]|r Captured: " .. playerName .. " " .. spellKey .. " " .. cooldown)
                end
                -- Store the response
                if not tempSyncData[spellKey] then
                    tempSyncData[spellKey] = {}
                end
                table.insert(tempSyncData[spellKey], {
                    name = playerName,
                    cd = cooldown
                })
                -- Suppress output during sync
                return
            end
        end

        -- Call original for all other messages
        return originalBigWigsMessage(self, text, color, noraidsay, sound, broadcastonly)
    end

    return true
end

-- Parse cooldown messages from BigWigs
function DCD:ParseCooldownMessage(text)
    local _, _, playerName, cooldown

    -- Try "Player has spell" (ready)
    _, _, playerName = string.find(text, "(.+) has brez")
    if playerName then
        return playerName, "brez", 0
    end

    _, _, playerName = string.find(text, "(.+) has tranquility")
    if playerName then
        return playerName, "tranquility", 0
    end

    -- Try "Player spell: number" (on cooldown)
    _, _, playerName, cooldown = string.find(text, "(.+) tranquility: (%d+)")
    if playerName and cooldown then
        return playerName, "tranquility", tonumber(cooldown)
    end

    _, _, playerName, cooldown = string.find(text, "(.+) brez: (%d+)")
    if playerName and cooldown then
        return playerName, "brez", tonumber(cooldown)
    end

    return nil, nil, nil
end

-- Process sync responses and update local storage
function DCD:ProcessSyncData()
    local now = GetTime()
    local totalResponses = 0

    for spellKey, responses in pairs(tempSyncData) do
        if self.testMode then
            DEFAULT_CHAT_FRAME:AddMessage("|cFFFFFF00[DCD Debug]|r Processing " .. table.getn(responses) .. " responses for " .. spellKey)
        end
        totalResponses = totalResponses + table.getn(responses)

        for _, data in ipairs(responses) do
            local playerName = data.name
            local cdRemaining = data.cd

            if not self.cooldowns[playerName] then
                self.cooldowns[playerName] = {}
            end

            if cdRemaining == 0 then
                -- Spell is ready - store as 0 (not nil!)
                self.cooldowns[playerName][spellKey] = 0
                if self.testMode then
                    DEFAULT_CHAT_FRAME:AddMessage("|cFFFFFF00[DCD Debug]|r " .. playerName .. " " .. spellKey .. " is READY")
                end
            else
                -- Calculate when the spell was cast
                local castTime = now - (SPELLS[spellKey].duration - cdRemaining)
                self.cooldowns[playerName][spellKey] = castTime
                if self.testMode then
                    DEFAULT_CHAT_FRAME:AddMessage("|cFFFFFF00[DCD Debug]|r " .. playerName .. " " .. spellKey .. " has " .. cdRemaining .. "s left")
                end
            end
        end
    end

    if totalResponses == 0 and self.testMode then
        DEFAULT_CHAT_FRAME:AddMessage("|cFFFF0000[DCD Debug]|r No responses received!")
    end

    -- Save to DB
    self:SaveData()

    -- Clear temp data
    tempSyncData = {}
end

-- Save data to DB
function DCD:SaveData()
    if not DCD_DB then
        DCD_DB = {}
    end
    DCD_DB.cooldowns = self.cooldowns
    DCD_DB.testMode = self.testMode
    DCD_DB.enabled = self.enabled
end

-- Load data from DB
function DCD:LoadData()
    if DCD_DB then
        self.cooldowns = DCD_DB.cooldowns or {}
        self.testMode = DCD_DB.testMode or false
        if DCD_DB.enabled ~= nil then
            self.enabled = DCD_DB.enabled
        else
            self.enabled = true
        end
    end
end

-- Start background sync (checks one spell at a time, alternating)
function DCD:StartSync(spellKey)
    if self.syncInProgress or not self.enabled then
        return
    end

    -- If no spell specified, use the next one in rotation
    if not spellKey then
        spellKey = self.nextSpellToCheck
        -- Toggle for next time
        if self.nextSpellToCheck == "brez" then
            self.nextSpellToCheck = "tranquility"
        else
            self.nextSpellToCheck = "brez"
        end
    end

    self.syncInProgress = true
    tempSyncData = {}
    syncStartTime = GetTime()

    if self.testMode then
        DEFAULT_CHAT_FRAME:AddMessage("|cFFFFFF00[DCD Debug]|r Syncing " .. spellKey .. "...")
    end

    -- Send request for the specific spell
    BigWigsSpellRequests:SendRequestCooldown(spellKey, UnitName("player"))

    -- Schedule data processing (2.5s wait for responses)
    local processFrame = CreateFrame("Frame")
    local elapsed = 0
    processFrame:SetScript("OnUpdate", function()
        elapsed = elapsed + arg1
        if elapsed >= 2.5 then
            DCD:ProcessSyncData()
            DCD.syncInProgress = false
            DCD.lastSyncTime = GetTime()
            processFrame:Hide()
        end
    end)
    processFrame:Show()
end

-- Calculate remaining cooldown for a player/spell
function DCD:GetCooldownRemaining(playerName, spellKey)
    if not self.cooldowns[playerName] or self.cooldowns[playerName][spellKey] == nil then
        return nil  -- Unknown
    end

    local castTime = self.cooldowns[playerName][spellKey]

    -- If stored as 0, it means ready
    if castTime == 0 then
        return 0
    end

    local spellDuration = SPELLS[spellKey].duration
    local remaining = (castTime + spellDuration) - GetTime()

    return math.max(0, remaining)
end

-- Get all druids in raid
function DCD:GetRaidDruids()
    local druids = {}

    if GetNumRaidMembers() > 0 then
        for i = 1, GetNumRaidMembers() do
            local name, _, _, _, class = GetRaidRosterInfo(i)
            if name and class and string.upper(class) == "DRUID" then
                druids[name] = true
            end
        end
    end

    return druids
end

-- Format output for a single spell
function DCD:FormatSpellStatus(spellKey)
    local druids = self:GetRaidDruids()
    local shortName = (spellKey == "brez") and "BREZ" or "TRANQ"

    local available = {}
    local onCooldown = {}

    for druidName in pairs(druids) do
        local remaining = self:GetCooldownRemaining(druidName, spellKey)

        if remaining == nil then
            -- Unknown status - not in our data
            -- Skip
        elseif remaining == 0 then
            table.insert(available, druidName)
        else
            local minutes = math.ceil(remaining / 60)
            table.insert(onCooldown, druidName .. ":" .. minutes .. "m")
        end
    end

    -- Sort alphabetically
    table.sort(available)
    table.sort(onCooldown)

    -- Format: BREZ - Ready: Livn, Druid1 --- CD: Druid2:24m, Druid3:12m
    local output = shortName .. " - Ready: "

    if table.getn(available) > 0 then
        output = output .. table.concat(available, ", ")
    else
        output = output .. "None"
    end

    if table.getn(onCooldown) > 0 then
        output = output .. " --- CD: " .. table.concat(onCooldown, ", ")
    end

    return output
end

-- Output status
function DCD:OutputStatus(channel)
    local druids = self:GetRaidDruids()

    if not next(druids) then
        DEFAULT_CHAT_FRAME:AddMessage("|cFFFF0000DCD:|r Not in a raid or no druids found")
        return
    end

    local outputs = {}
    table.insert(outputs, self:FormatSpellStatus("brez"))
    table.insert(outputs, self:FormatSpellStatus("tranquility"))

    if channel == "raid" then
        if GetNumRaidMembers() > 0 then
            for _, output in ipairs(outputs) do
                SendChatMessage(output, "RAID")
            end
        else
            DEFAULT_CHAT_FRAME:AddMessage("|cFFFF0000DCD:|r Not in a raid!")
        end
    else
        for _, output in ipairs(outputs) do
            DEFAULT_CHAT_FRAME:AddMessage("|cFF00FF00DCD:|r " .. output)
        end
    end
end

-- Auto-sync timer (always running in background)
local autoSyncFrame = CreateFrame("Frame")
local timeSinceLastCheck = 0
autoSyncFrame:SetScript("OnUpdate", function()
    if not DCD.syncInProgress then
        timeSinceLastCheck = timeSinceLastCheck + arg1

        -- Use 10s interval in test mode, 60s in normal mode
        local interval = DCD.testMode and 10 or 60

        if timeSinceLastCheck >= interval then
            timeSinceLastCheck = 0

            -- Auto-sync if in a raid (alternates brez/tranq)
            if GetNumRaidMembers() > 0 then
                DCD:StartSync()
            end
        end
    end
end)

-- Slash command handler
SLASH_DCD1 = "/dcd"
SlashCmdList["DCD"] = function(msg)
    msg = string.lower(string.gsub(msg or "", "^%s*(.-)%s*$", "%1"))

    if not BigWigsSpellRequests then
        DEFAULT_CHAT_FRAME:AddMessage("|cFFFF0000DCD Error:|r BigWigs not found!")
        return
    end

    if not BigWigsSpellRequests.db or not BigWigsSpellRequests.db.profile or not BigWigsSpellRequests.db.profile.enabled then
        DEFAULT_CHAT_FRAME:AddMessage("|cFFFF0000DCD Error:|r BigWigs Spell Requests not enabled!")
        return
    end

    if msg == "toggle" then
        -- Toggle enabled state
        DCD.enabled = not DCD.enabled
        DCD:SaveData()
        if DCD.enabled then
            DEFAULT_CHAT_FRAME:AddMessage("|cFF00FF00DCD:|r Enabled")
            timeSinceLastCheck = 0  -- Reset timer to sync immediately
        else
            DEFAULT_CHAT_FRAME:AddMessage("|cFFFF0000DCD:|r Disabled")
        end
        return
    end

    -- Check if disabled for all other commands
    if not DCD.enabled then
        DEFAULT_CHAT_FRAME:AddMessage("|cFFFF0000Druid Cooldown Check disabled, type /dcd toggle to enable")
        return
    end

    if msg == "" then
        -- Show status from stored data
        DCD:OutputStatus("chat")
    elseif msg == "raid" then
        -- Send to raid
        DCD:OutputStatus("raid")
    elseif msg == "testmode" or msg == "test" then
        -- Toggle test mode
        DCD.testMode = not DCD.testMode
        DCD:SaveData()
        if DCD.testMode then
            DEFAULT_CHAT_FRAME:AddMessage("|cFF00FF00DCD:|r Test mode ON (10sec intervals + debug)")
            timeSinceLastCheck = 0  -- Reset timer to sync immediately
        else
            DEFAULT_CHAT_FRAME:AddMessage("|cFF00FF00DCD:|r Test mode OFF (60sec intervals)")
        end
    else
        DEFAULT_CHAT_FRAME:AddMessage("|cFF00FF00DCD Commands:|r")
        DEFAULT_CHAT_FRAME:AddMessage("/dcd - Show cooldowns")
        DEFAULT_CHAT_FRAME:AddMessage("/dcd raid - Announce to raid")
        DEFAULT_CHAT_FRAME:AddMessage("/dcd toggle - Enable/disable auto-tracking")
        DEFAULT_CHAT_FRAME:AddMessage("/dcd testmode - Toggle test mode (10s intervals + debug)")
    end
end

-- Initialization
local function OnLoad()
    -- Load saved data
    DCD:LoadData()

    if HookBigWigsMessages() then
        local modeText = DCD.testMode and " (Test mode)" or ""
        local statusText = DCD.enabled and "Auto-tracking cooldowns" or "Disabled"
        DEFAULT_CHAT_FRAME:AddMessage("|cFF00FF00DCD loaded!|r " .. statusText .. modeText .. ". Type /dcd")

        -- Start initial sync after 2 seconds (if in raid)
        local initFrame = CreateFrame("Frame")
        local elapsed = 0
        initFrame:SetScript("OnUpdate", function()
            elapsed = elapsed + arg1
            if elapsed >= 2 then
                if GetNumRaidMembers() > 0 then
                    DCD:StartSync("brez")  -- Start with brez
                end
                initFrame:Hide()
            end
        end)
        initFrame:Show()
    else
        DEFAULT_CHAT_FRAME:AddMessage("|cFFFF0000DCD Error:|r Failed to hook BigWigs")
    end
end

-- Event handler
local eventFrame = CreateFrame("Frame")
eventFrame:RegisterEvent("PLAYER_ENTERING_WORLD")
eventFrame:SetScript("OnEvent", function()
    if event == "PLAYER_ENTERING_WORLD" then
        local initFrame = CreateFrame("Frame")
        local elapsed = 0
        initFrame:SetScript("OnUpdate", function()
            elapsed = elapsed + arg1
            if elapsed >= 1 then
                OnLoad()
                autoSyncFrame:Show()
                initFrame:Hide()
            end
        end)
        initFrame:Show()
        eventFrame:UnregisterEvent("PLAYER_ENTERING_WORLD")
    end
end)
