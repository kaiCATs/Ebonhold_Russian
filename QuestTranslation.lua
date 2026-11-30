local _, addon = ...
local questText = addon.questText
local itemNames = addon.questItemNames
local catalog = addon.callboardCatalog
local byTitle

local classNames = {
    WARRIOR = "warrior", PALADIN = "paladin", HUNTER = "hunter", ROGUE = "rogue",
    PRIEST = "priest", DEATHKNIGHT = "death knight", SHAMAN = "shaman", MAGE = "mage",
    WARLOCK = "warlock", DRUID = "druid",
}
local raceNames = {
    Human = "human", Orc = "orc", Dwarf = "dwarf", NightElf = "night elf",
    Scourge = "undead", Tauren = "tauren", Gnome = "gnome", Troll = "troll",
    BloodElf = "blood elf", Draenei = "draenei",
}

local function render(text, localized)
    local class, classID = UnitClass("player")
    local race, raceID = UnitRace("player")
    local female = UnitSex("player") == 3
    local player = UnitName("player") or ""
    text = text:gsub("%$[Bb]", "\n"):gsub("%$[Nn]", function() return player end)
    text = text:gsub("%$[Cc]", function() return (localized and class or classNames[classID]) or "" end)
    text = text:gsub("%$[Rr]", function() return (localized and race or raceNames[raceID]) or "" end)
    text = text:gsub("%$[Gg]([^:;]*):([^;]*);", function(male, feminine)
        return female and feminine or male
    end)
    text = text:gsub("|3%-%d+%(([^()]*)%)", function(word)
        local male, feminine = word:match("^([^,]+),([^,]+)$")
        return male and (female and feminine or male) or word
    end)
    return text
end

local function comparable(text)
    return (text:lower():gsub("%s+", " "):match("^%s*(.-)%s*$"))
end

local function withLiveCounts(expected, shown, translated)
    if expected:gsub("%d+", "#") ~= shown:gsub("%d+", "#") then return end
    local old, actual, expectedUses, translatedUses = {}, {}, {}, {}
    for n in expected:gmatch("%d+") do old[#old + 1] = n end
    for n in shown:gmatch("%d+") do actual[#actual + 1] = n end
    local replacements = {}
    for i, number in ipairs(old) do
        if replacements[number] and replacements[number] ~= actual[i] then return end
        replacements[number] = actual[i]
        expectedUses[number] = (expectedUses[number] or 0) + 1
    end
    for n in translated:gmatch("%d+") do
        translatedUses[n] = (translatedUses[n] or 0) + 1
    end
    for number, copies in pairs(expectedUses) do
        if translatedUses[number] ~= copies then return end
    end
    for number in pairs(translatedUses) do
        if not expectedUses[number] then return end
    end
    return (translated:gsub("%d+", replacements))
end

local function matchField(record, field, shown)
    local pair = record[field]
    if not pair then return end
    local live = comparable(shown)
    local expected = comparable(render(pair[1], false))
    if live == expected or live == comparable(pair[1]) or live == comparable(render(pair[1], true)) then
        return render(pair[2], true)
    end
    if field == 4 then return withLiveCounts(expected, live, render(pair[2], true)) end
end

local function recordsFor(title, id)
    if id and id > 0 then
        local record = questText[id]
        if record and record[1] == title then return { record } end
        return
    end
    if not byTitle then
        byTitle = {}
        for _, record in pairs(questText) do
            local key = record[1]
            byTitle[key] = byTitle[key] or {}
            table.insert(byTitle[key], record)
        end
    end
    return byTitle[title]
end

local function boardCategory(title, id)
    if not title then return end
    local board = ProjectEbonhold and ProjectEbonhold.Callboard
    local entry = id and board and board.GetQuest and board.GetQuest(id)
    if entry and entry.title == title then return entry.category end
    local vanilla = id and questText[id]
    if not vanilla or vanilla[1] ~= title then return catalog.category[title] end
end

local function translateBoardText(text, category, field)
    if field == 2 then return EbonholdRU_TranslateCallboardText(text, category, "title") end
    if field == 3 or field == 5 or field == 6 then return EbonholdRU_TranslateCallboardText(text, category, "note") end
    return EbonholdRU_TranslateCallboardText(text, category, "objective")
end

function addon.TranslateQuestText(text, field, title, id, boardEnabled)
    if type(text) ~= "string" or type(title) ~= "string" or title == "" then return text end
    local category = boardCategory(title, id)
    if category then return boardEnabled and translateBoardText(text, category, field) or text end

    local prefix = ""
    if field == 2 then
        prefix = text:match("^(%b[]%s+)") or ""
        text = text:sub(#prefix + 1)
    end
    local records = recordsFor(title, id)
    local localized
    for _, record in ipairs(records or {}) do
        local candidate = matchField(record, field, text)
        if candidate then
            if localized and localized ~= candidate then return prefix .. text end
            localized = candidate
        end
    end
    return prefix .. (localized or text)
end

local function progressLine(line, objectiveType)
    local shell, content, ending = line:match("^(|c%x%x%x%x%x%x%x%x)(.*)(|r)$")
    if not content then shell, content, ending = "", line, "" end
    local prefix, body = content:match("^([%s%-]+)(%S.*)$")
    prefix, body = prefix or "", body or content
    local name, count = body:match("^(.-)(:%s*%d+%s*/%s*%d+.*)$")
    if not name then return line end
    local reference = name:match("^(.+) slain$")
    if reference then
        return shell .. prefix .. "Убито: " .. reference .. count .. ending
    end
    if (objectiveType == nil or objectiveType == "item") and itemNames[name] then
        return shell .. prefix .. itemNames[name] .. count .. ending
    end
    return line
end

function addon.TranslateQuestProgress(text, title, id, objectiveType, boardEnabled)
    if type(text) ~= "string" then return text end
    local category = boardCategory(title, id)
    if category then
        if not boardEnabled then return text end
        return (text:gsub("[^\n]+", function(line)
            local color, content, tail = line:match("^(|c%x%x%x%x%x%x%x%x)(.*)(|r)$")
            if color then
                return color .. EbonholdRU_TranslateCallboardText(content, category, "objective") .. tail
            end
            return EbonholdRU_TranslateCallboardText(line, category, "objective")
        end))
    end
    if not title or not recordsFor(title, id) then return text end
    return (text:gsub("[^\n]+", function(line) return progressLine(line, objectiveType) end))
end

local function logSource(index)
    if not index or index <= 0 then return end
    local title, _, _, _, header, _, _, _, id = GetQuestLogTitle(index)
    if not header then return title, id end
end

local function selectedQuest()
    return logSource(GetQuestLogSelection())
end

local function dialogueQuest()
    return GetTitleText(), GetQuestID and GetQuestID()
end

local function questInfoSource()
    if QuestInfoFrame and QuestInfoFrame.questLog then return selectedQuest() end
    return dialogueQuest()
end

local function logIndex(id)
    if not id then return end
    for i = 1, GetNumQuestLogEntries() or 0 do
        local title, found = logSource(i)
        if found == id then return i, title end
    end
end

local installed
function addon.InstallQuestTranslation(paint, boardEnabled)
    if installed or not hooksecurefunc then return end
    installed = true

    local always = function() return true end
    local function textField(region, field, source)
        paint(region, true, function(text)
            local title, id = source()
            return addon.TranslateQuestText(text, field, title, id, boardEnabled())
        end, always)
    end
    local function objective(region, source)
        paint(region, true, function(text)
            local title, id, objectiveType = source()
            return addon.TranslateQuestProgress(text, title, id, objectiveType, boardEnabled())
        end, always)
    end
    local function itemName(region, source)
        paint(region, true, function(text)
            local title, id = source()
            if title and not boardCategory(title, id) and recordsFor(title, id) then
                return itemNames[text] or text
            end
            return text
        end, always)
    end

    local function refreshDetail()
        local detail = _G.DragonUIWorldMapQuestDetail
        if detail then
            textField(detail.title, 2, selectedQuest)
            textField(detail.description, 3, selectedQuest)
            textField(detail.objectives, 4, selectedQuest)
            for index, line in ipairs(detail.lines or {}) do
                objective(line, function()
                    local title, id = selectedQuest()
                    local _, objectiveType = GetQuestLogLeaderBoard(index, GetQuestLogSelection())
                    return title, id, objectiveType
                end)
            end
        end
    end

    local function refreshDialog()
        textField(QuestInfoTitleHeader, 2, questInfoSource)
        textField(QuestInfoDescriptionText, 3, questInfoSource)
        textField(QuestInfoObjectivesText, 4, questInfoSource)
        textField(QuestInfoRewardText, 6, dialogueQuest)
        textField(QuestProgressTitleText, 2, dialogueQuest)
        textField(QuestProgressText, 5, dialogueQuest)
        for i = 1, 12 do
            objective(_G["QuestInfoObjective" .. i], selectedQuest)
            itemName(_G["QuestInfoItem" .. i .. "Name"], questInfoSource)
            itemName(_G["QuestProgressItem" .. i .. "Name"], dialogueQuest)
        end
    end

    local function refreshTracker()
        local tracker = _G.EbonholdQuestTracker
        if not tracker then return end
        for _, block in ipairs(tracker.blocks or {}) do
            local function source()
                if block.kind == "quest" then return logSource(block.questIndex) end
            end
            textField(block.title, 2, source)
            for index, line in ipairs(block.lines or {}) do
                objective(line, function()
                    local title, id = source()
                    if not title then return end
                    local _, objectiveType = GetQuestLogLeaderBoard(index, block.questIndex)
                    return title, id, objectiveType
                end)
            end
        end
    end

    local function refreshLists()
        local buttons = _G.QuestLogScrollFrame and QuestLogScrollFrame.buttons
        for _, row in ipairs(buttons or {}) do
            textField(row.text or row.normalText or (row.GetFontString and row:GetFontString()), 2, function()
                return logSource(row:GetID())
            end)
        end

        local list = _G.DragonUIWorldMapQuestList
        local content = list and list:GetScrollChild()
        if content then
            for _, row in ipairs({ content:GetChildren() }) do
                if row.title then
                    local function source()
                        local index, title = logIndex(row._questID)
                        if index then return title, row._questID end
                    end
                    textField(row.title, 2, source)
                    objective(row.objectives, source)
                end
            end
        end

        for i = 1, 32 do
            local row = _G["GossipTitleButton" .. i]
            if row and (row.type == "Available" or row.type == "Active") then
                paint(row:GetFontString(), true, function(text)
                    if row.type ~= "Available" and row.type ~= "Active" then return text end
                    return addon.TranslateQuestText(text, 2, text, nil, boardEnabled())
                end, always)
            end
            local quest = _G["QuestTitleButton" .. i]
            if quest then
                paint(quest:GetFontString(), true, function(text)
                    return addon.TranslateQuestText(text, 2, text, nil, boardEnabled())
                end, always)
            end
        end
    end

    local function refresh()
        refreshDialog()
        refreshDetail()
        refreshLists()
        refreshTracker()
    end
    addon.RefreshQuestTranslation = refresh

    local frame = CreateFrame("Frame")
    local function schedule()
        frame:SetScript("OnUpdate", function(self)
            self:SetScript("OnUpdate", nil)
            refresh()
        end)
    end
    for _, event in ipairs({
        "PLAYER_ENTERING_WORLD", "QUEST_LOG_UPDATE", "QUEST_WATCH_UPDATE",
        "QUEST_DETAIL", "QUEST_PROGRESS", "QUEST_COMPLETE", "QUEST_GREETING", "GOSSIP_SHOW",
    }) do
        frame:RegisterEvent(event)
    end
    frame:SetScript("OnEvent", schedule)
    for _, name in ipairs({ "QuestInfo_Display", "QuestLog_Update", "QuestLog_UpdateQuestDetails", "GossipFrameUpdate" }) do
        if type(_G[name]) == "function" then hooksecurefunc(name, schedule) end
    end
    local map = DragonUI and DragonUI.WorldMap
    if map then
        if map.BuildQuestDetail then hooksecurefunc(map, "BuildQuestDetail", refreshDetail) end
        if map.RefreshQuestDetail then hooksecurefunc(map, "RefreshQuestDetail", refreshDetail) end
        if map.BuildQuestLog then hooksecurefunc(map, "BuildQuestLog", schedule) end
        if map.RefreshQuestLog then hooksecurefunc(map, "RefreshQuestLog", schedule) end
    end
    if WorldMapFrame and WorldMapFrame.HookScript then WorldMapFrame:HookScript("OnShow", schedule) end
    refresh()
end
