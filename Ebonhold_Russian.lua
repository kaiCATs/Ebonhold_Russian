local _, addon = ...
local hookedFontStrings = setmetatable({}, { __mode = "k" })
local originalFontStringText = setmetatable({}, { __mode = "k" })
local translatedFontStringText = setmetatable({}, { __mode = "k" })
local writingFontStringText = setmetatable({}, { __mode = "k" })
local originalFontStringFonts = setmetatable({}, { __mode = "k" })
local hookedTooltipOwners = setmetatable({}, { __mode = "k" })
local hookedTreeFrames = setmetatable({}, { __mode = "k" })
local patchVisibleTooltip
local globalTooltipHooked = false
local callboardUIHooked = false
local russianFontPath = "Interface\\AddOns\\Ebonhold_Russian\\Fonts\\DejaVuSans.ttf"

if type(EbonholdRU_Config) ~= "table" then EbonholdRU_Config = {} end
if EbonholdRU_Config.enabled == nil then EbonholdRU_Config.enabled = true end
if EbonholdRU_Config.echoEnabled == nil then EbonholdRU_Config.echoEnabled = true end
if EbonholdRU_Config.equipmentEnabled == nil then EbonholdRU_Config.equipmentEnabled = true end
if EbonholdRU_Config.affixEnabled == nil then EbonholdRU_Config.affixEnabled = true end
if EbonholdRU_Config.callboardEnabled == nil then EbonholdRU_Config.callboardEnabled = true end
if type(EbonholdRU_Config.minimapAngle) ~= "number" then EbonholdRU_Config.minimapAngle = 225 end
if type(EbonholdRU_Config.echoMinimapAngle) ~= "number" then EbonholdRU_Config.echoMinimapAngle = 180 end

local function isTranslationEnabled()
    return EbonholdRU_Config.enabled ~= false
end

local function isEquipmentTranslationEnabled()
    return EbonholdRU_Config.equipmentEnabled ~= false
end

local function updateFontStringFont(region, text)
    if not region or type(region.GetFont) ~= "function" or type(region.SetFont) ~= "function" then return false end

    local savedFont = originalFontStringFonts[region]
    if type(text) == "string" and text:find("[\208\209]") then
        if not savedFont then
            local path, size, flags = region:GetFont()
            if not path then return false end
            savedFont = { path = path, size = size, flags = flags }
            originalFontStringFonts[region] = savedFont
        end

        local currentPath = region:GetFont()
        if currentPath ~= russianFontPath then
            region:SetFont(russianFontPath, savedFont.size, savedFont.flags)
            return true
        end
    elseif savedFont then
        region:SetFont(savedFont.path, savedFont.size, savedFont.flags)
        originalFontStringFonts[region] = nil
        return true
    end
    return false
end

local function treeDataReady()
    local database = _G.TalentDatabase
    local tree = type(database) == "table" and database[0]
    if type(tree) ~= "table" then return false end
    return true
end

local function patchFontString(region, addHook, translateText, translationEnabled)
    if not region or type(region.GetText) ~= "function" then return false end
    translateText = translateText or EbonholdRU_Translate
    translationEnabled = translationEnabled or isTranslationEnabled
    local changed = false

    local text = region:GetText()
    if type(text) == "string" then
        local original = originalFontStringText[region]
        if original == nil or (text ~= translatedFontStringText[region] and text ~= original) then
            original = text
            originalFontStringText[region] = original
        end

        local displayed = translationEnabled() and translateText(original) or original
        translatedFontStringText[region] = displayed ~= original and displayed or nil
        if displayed ~= text then
            writingFontStringText[region] = true
            region:SetText(displayed)
            writingFontStringText[region] = nil
            changed = true
        end
        if updateFontStringFont(region, displayed) then changed = true end
    end

    if not addHook or hookedFontStrings[region] or not hooksecurefunc then return changed end
    hookedFontStrings[region] = true
    hooksecurefunc(region, "SetText", function(self, newText)
        if type(newText) ~= "string" or writingFontStringText[self] then return end
        originalFontStringText[self] = newText
        local displayed = translationEnabled() and translateText(newText) or newText
        translatedFontStringText[self] = displayed ~= newText and displayed or nil
        if displayed ~= newText then
            writingFontStringText[self] = true
            self:SetText(displayed)
            writingFontStringText[self] = nil
        end
        updateFontStringFont(self, displayed)
    end)
    return changed
end

local function isCallboardTranslationEnabled()
    return EbonholdRU_Config.callboardEnabled ~= false
end

local function originalCallboardText(text)
    return text
end

local function patchCallboardFrame()
    local frame = _G.EbonholdCallboardFrame
    if not frame or not frame.GetRegions then return false end

    local panel = frame.panel
    local panelCategory
    local title = panel and panel.title and panel.title:GetText()
    if type(title) == "string" then
        if title == translatedFontStringText[panel.title] then title = originalFontStringText[panel.title] end
        title = title:gsub("^|c%x%x%x%x%x%x%x%x%b[]|r%s*", "")
        local service = ProjectEbonhold and ProjectEbonhold.Callboard
        local board = service and service.board
        for _, quest in ipairs(board and board.quests or {}) do
            if quest.title == title then panelCategory = quest.category break end
        end
        panelCategory = panelCategory or addon.callboardCatalog.category[title]
    end

    local objectives = {}
    for _, region in ipairs(panel and panel.objectives or {}) do objectives[region] = true end

    local function visit(parent)
        for _, region in ipairs({ parent:GetRegions() }) do
            if region:GetObjectType() == "FontString" then
                local field, category
                if parent.quest and parent.title == region then
                    field, category = "title", parent.quest.category
                elseif panel and panel.title == region and panelCategory then
                    field, category = "title", panelCategory
                elseif panel and panel.desc == region and panelCategory then
                    field, category = "note", panelCategory
                elseif objectives[region] then
                    field, category = "objective", panelCategory
                end
                patchFontString(region, false, function(text)
                    return EbonholdRU_TranslateCallboardText(text, category, field)
                end, isCallboardTranslationEnabled)
            end
        end
        for _, child in ipairs({ parent:GetChildren() }) do visit(child) end
    end

    visit(frame)
    for index = 1, 7 do
        local tab = _G["EbonholdCallboardFrameTab" .. index]
        local resize = tab and tab.GetScript and tab:GetScript("OnShow")
        if resize then resize(tab) end
    end
    return true
end

local function hookCallboardUI()
    if not hooksecurefunc then return false end
    local project = _G.ProjectEbonhold
    local callboardUI = project and project.CallboardUI
    if not callboardUI or type(callboardUI.Refresh) ~= "function" then return false end

    if not callboardUIHooked then
        hooksecurefunc(callboardUI, "Refresh", function()
            patchCallboardFrame()
        end)
        if type(callboardUI.RefreshTimers) == "function" then
            hooksecurefunc(callboardUI, "RefreshTimers", function()
                local frame = _G.EbonholdCallboardFrame
                if frame then
                    patchFontString(frame.resets, false, EbonholdRU_TranslateCallboardText, isCallboardTranslationEnabled)
                end
            end)
        end
        callboardUIHooked = true
    end
    patchCallboardFrame()
    return true
end

local function translateEchoPreview(text, spellId, limit, stacks)
    local spellUtils = _G.utils
    if type(text) == "string" and #text == limit and text:sub(-3) == "..." and spellId
        and spellUtils and spellUtils.GetSpellDescription then
        local full = spellUtils.GetSpellDescription(spellId, 4000, stacks)
        if type(full) == "string" and #full > limit and full:sub(1, limit - 3) == text:sub(1, -4) then
            local translated = EbonholdRU_TranslateEchoText(full)
            if translated ~= full then return translated end
        end
    end
    return EbonholdRU_TranslateEchoText(text)
end

local function patchEchoCardDescription(card, seen)
    local region = card.descText
    local name = region and card.GetName and card:GetName()
    if not name or not name:match("^PerkChoice%d+$") then return end

    local function translateDescription(text)
        return translateEchoPreview(text, card._spellId, 200)
    end
    seen[region] = true
    patchFontString(region, false, translateDescription, EbonholdRU_IsEchoTranslationEnabled)
    -- The card sets its spell ID after writing the preview and before showing it.
    if not hookedFontStrings[region] and hooksecurefunc then
        hookedFontStrings[region] = true
        hooksecurefunc(region, "Show", function(self)
            patchFontString(self, false, translateDescription, EbonholdRU_IsEchoTranslationEnabled)
        end)
    end
end

local function hookTooltipOwner(owner)
    if not owner or not owner.HookScript or hookedTooltipOwners[owner] then return end
    hookedTooltipOwners[owner] = true
    owner:HookScript("OnEnter", function(self)
        if patchVisibleTooltip then patchVisibleTooltip(self) end
    end)
end

local function patchFrame(root, addHooks, seen, translateText, translationEnabled)
    if not root then return end
    seen = seen or {}
    if seen[root] then return end
    seen[root] = true

    local objectType = root.GetObjectType and root:GetObjectType()
    if objectType == "FontString" then
        patchFontString(root, addHooks, translateText, translationEnabled)
    elseif not translateText then
        hookTooltipOwner(root)
    elseif translateText == EbonholdRU_TranslateEchoText then
        patchEchoCardDescription(root, seen)
    end

    if type(root.GetFontString) == "function" then
        local fontString = root:GetFontString()
        if fontString and fontString ~= root then
            patchFrame(fontString, addHooks, seen, translateText, translationEnabled)
        end
    end

    if type(root.GetRegions) == "function" then
        local regions = { root:GetRegions() }
        for _, region in ipairs(regions) do
            patchFrame(region, addHooks, seen, translateText, translationEnabled)
        end
    end

    if type(root.GetChildren) == "function" then
        local children = { root:GetChildren() }
        for _, child in ipairs(children) do
            patchFrame(child, addHooks, seen, translateText, translationEnabled)
        end
    end
end

local classTokenNames = {
    DEATHKNIGHT = "Death Knight",
    WARRIOR = "Warrior",
    HUNTER = "Hunter",
    SHAMAN = "Shaman",
    MAGE = "Mage",
    ROGUE = "Rogue",
    WARLOCK = "Warlock",
    PALADIN = "Paladin",
    PRIEST = "Priest",
    DRUID = "Druid",
}

local function recognizedClass(value)
    if type(value) ~= "string" then return nil end
    local canonical = classTokenNames[string.upper(value)] or value
    if EbonholdRU_Translate(canonical) ~= canonical then return canonical end
    for _, russianName in pairs(classTokenNames) do
        if EbonholdRU_Translate(russianName) == value then return value end
    end
    return nil
end

local function classFromTooltipOwner(owner)
    local current = owner
    while current do
        for _, field in ipairs({ "class", "className", "classToken", "token" }) do
            local ok, value = pcall(function() return current[field] end)
            if ok then
                local className = recognizedClass(value)
                if className then return className end
                if type(value) == "table" then
                    for _, nestedField in ipairs({ "name", "className", "classToken", "token" }) do
                        local nestedOk, nestedValue = pcall(function() return value[nestedField] end)
                        if nestedOk then
                            className = recognizedClass(nestedValue)
                            if className then return className end
                        end
                    end
                end
            end
        end

        if type(current.GetName) == "function" then
            local ok, name = pcall(current.GetName, current)
            if ok and type(name) == "string" then
                local hubIndex = name:lower():match("hub[%a_]*(%d+)$")
                local database = _G.TalentDatabase
                local tree = type(database) == "table" and database[0]
                local hubs = tree and tree.classHubs
                local hub = hubIndex and type(hubs) == "table" and hubs[tonumber(hubIndex)]
                local className = hub and recognizedClass(hub.name)
                if className then return className end
                className = recognizedClass(name)
                if className then return className end
            end
        end

        current = type(current.GetParent) == "function" and current:GetParent() or nil
    end

    if UnitClass then
        local playerClass = UnitClass("player")
        return recognizedClass(playerClass)
    end
end

local function rebuildTooltipLayout(tooltip, translateLine, keepTranslatedEchoText)
    if not tooltip or not tooltip.NumLines or not tooltip.ClearLines or not tooltip.AddLine then return end

    local linePrefix = tooltip:GetName() .. "Text"
    local lines = {}
    local translated = false
    for index = 1, tooltip:NumLines() do
        local left = _G[linePrefix .. "Left" .. index]
        local right = _G[linePrefix .. "Right" .. index]
        if translateLine and right and not right:IsShown() then right = nil end
        local leftText = left and left:GetText()
        local rightText = right and right:GetText()
        if leftText ~= nil or rightText ~= nil then
            if translateLine then
                local newLeft, newRight = translateLine(leftText), translateLine(rightText)
                translated = translated or newLeft ~= leftText or newRight ~= rightText
                leftText, rightText = newLeft, newRight
            end
            local leftRed, leftGreen, leftBlue = 1, 1, 1
            local rightRed, rightGreen, rightBlue = 1, 1, 1
            if left and type(left.GetTextColor) == "function" then
                leftRed, leftGreen, leftBlue = left:GetTextColor()
            end
            if right and type(right.GetTextColor) == "function" then
                rightRed, rightGreen, rightBlue = right:GetTextColor()
            end
            lines[#lines + 1] = {
                left = leftText,
                right = rightText,
                leftRed = leftRed,
                leftGreen = leftGreen,
                leftBlue = leftBlue,
                rightRed = rightRed,
                rightGreen = rightGreen,
                rightBlue = rightBlue,
                wrap = true,
            }
        end
    end
    if #lines == 0 or (translateLine and not translated) then return end

    tooltip:ClearLines()
    for _, line in ipairs(lines) do
        if line.right and line.right ~= "" and tooltip.AddDoubleLine then
            tooltip:AddDoubleLine(
                line.left or "",
                line.right,
                line.leftRed,
                line.leftGreen,
                line.leftBlue,
                line.rightRed,
                line.rightGreen,
                line.rightBlue
            )
        else
            tooltip:AddLine(line.left or "", line.leftRed, line.leftGreen, line.leftBlue, line.wrap)
        end
    end

    for index = 1, tooltip:NumLines() do
        local left = _G[linePrefix .. "Left" .. index]
        local right = _G[linePrefix .. "Right" .. index]
        if keepTranslatedEchoText then
            if left then updateFontStringFont(left, left:GetText()) end
            if right then updateFontStringFont(right, right:GetText()) end
        else
            patchFontString(left, false)
            patchFontString(right, false)
        end
    end
    tooltip:Show()
end

patchVisibleTooltip = function(owner)
    if not GameTooltip or not GameTooltip.NumLines then return end
    local needsLayout = false
    local isClassLevelTooltip = false
    for line = 1, GameTooltip:NumLines() do
        local left = _G["GameTooltipTextLeft" .. line]
        local leftText = left and left:GetText()
        if leftText == "Class level" or leftText == "Уровень класса" then
            isClassLevelTooltip = true
        end
        if patchFontString(left, false) then needsLayout = true end
        if patchFontString(_G["GameTooltipTextRight" .. line], false) then needsLayout = true end
    end

    local title = _G.GameTooltipTextLeft1
    local titleText = title and title:GetText()
    local titleColor, plainTitle, titleReset
    if type(titleText) == "string" then
        titleColor, plainTitle, titleReset = titleText:match("^(|c%x%x%x%x%x%x%x%x)(.-)(|r)$")
    end
    plainTitle = plainTitle or titleText
    if isClassLevelTooltip and title and plainTitle == "?" then
        local className = classFromTooltipOwner(owner)
        if className then
            local translatedTitle = EbonholdRU_Translate(className)
            if titleColor then translatedTitle = titleColor .. translatedTitle .. titleReset end
            originalFontStringText[title] = titleText
            translatedFontStringText[title] = translatedTitle
            title:SetText(translatedTitle)
            updateFontStringFont(title, translatedTitle)
            needsLayout = true
        end
    end
    if needsLayout then rebuildTooltipLayout(GameTooltip) end
end

local function tooltipHasClassLevel(tooltip)
    if not tooltip or not tooltip.NumLines then return false end
    for line = 1, tooltip:NumLines() do
        local fontString = _G["GameTooltipTextLeft" .. line]
        local text = fontString and fontString:GetText()
        if text == "Class level" or text == "Уровень класса" then return true end
    end
    return false
end

local function isEbonholdTooltipOwner(owner)
    local current = owner
    while current do
        if current == _G.skillTreeFrame then return true end
        if type(current.GetName) == "function" then
            local ok, name = pcall(current.GetName, current)
            if ok and type(name) == "string" then
                local lowerName = name:lower()
                if lowerName:find("skilltree", 1, true) or lowerName:find("classhub", 1, true) then
                    return true
                end
            end
        end
        current = type(current.GetParent) == "function" and current:GetParent() or nil
    end
    return false
end

local function tooltipHasEbonholdResource(tooltip)
    if not tooltip or not tooltip.NumLines or tooltip:NumLines() == 0 then return false end
    local title = _G.GameTooltipTextLeft1 and _G.GameTooltipTextLeft1:GetText()
    if type(title) ~= "string" then return false end
    title = title:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("|T.-|t", ""):gsub("|A.-|a", "")
    title = title:gsub("^%s+", ""):gsub("%s+$", "")
    return title == "Soul Ashes" or title == "Soul Shards" or title == "Soul Essence" or title == "Artisan Soul"
end

local function tooltipHasEbonholdTreeNode(tooltip)
    if not tooltip or not tooltip.NumLines or tooltip:NumLines() == 0 then return false end
    local hasRank = false
    local hasCurrency = false
    local hasTreeRequirement = false

    for line = 1, tooltip:NumLines() do
        local fontString = _G["GameTooltipTextLeft" .. line]
        local text = fontString and fontString:GetText()
        if type(text) == "string" then
            text = text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("|T.-|t", ""):gsub("|A.-|a", "")
            text = text:gsub("^%s+", ""):gsub("%s+$", "")
            if text:match("^Rank:?%s*%d+/%d+$") then hasRank = true end
            if text:find("Soul Ash", 1, true) or text:find("Soul Shard", 1, true) or text:find("Soul Essence", 1, true) or text:find("Artisan Soul", 1, true) then
                hasCurrency = true
            end
            if text:match("^Requires .+ class level %d+$") or text:match("^Requires .+ at max rank$") then
                hasTreeRequirement = true
            end
        end
    end

    return hasRank and (hasCurrency or hasTreeRequirement)
end

local function isEchoTooltipOwner(owner)
    local project = _G.ProjectEbonhold
    local database = project and project.PerkDatabase

    local current = owner
    while current do
        if current == _G.ProjectEbonholdEchoJournal or current == _G.ProjectEbonholdPerkFrame
            or current == _G.EbonholdOrbBubble or current == _G.PerkChooseButton
            or current == _G.EchoJournalMicroButton or current == _G.ProjectEbonholdOrbSpendDialog then
            return true
        end
        if type(database) == "table" and (database[tonumber(current.spellId)] or database[tonumber(current._spellId)]) then
            return true
        end
        current = type(current.GetParent) == "function" and current:GetParent() or nil
    end
    return false
end

local rebuildingEchoTooltip = false
local function patchVisibleEchoTooltip(tooltip)
    if rebuildingEchoTooltip or not EbonholdRU_IsEchoTranslationEnabled() then return end
    if tooltip.GetItem and select(2, tooltip:GetItem()) then return end
    local owner = tooltip.GetOwner and tooltip:GetOwner()
    if not isEchoTooltipOwner(owner) then return end
    local function translateLine(text)
        return translateEchoPreview(text, owner._spellId, 500, owner._stacks or 1)
    end
    rebuildingEchoTooltip = true
    rebuildTooltipLayout(tooltip, translateLine, true)
    rebuildingEchoTooltip = false
end

local function tooltipHasUntranslatedText(tooltip)
    if not tooltip or not tooltip.NumLines then return false end
    for line = 1, tooltip:NumLines() do
        local left = _G["GameTooltipTextLeft" .. line]
        local right = _G["GameTooltipTextRight" .. line]
        local leftText = left and left:GetText()
        local rightText = right and right:GetText()
        if type(leftText) == "string" and EbonholdRU_Translate(leftText) ~= leftText then return true end
        if type(rightText) == "string" and EbonholdRU_Translate(rightText) ~= rightText then return true end
    end
    return false
end

local function hookGlobalTooltip()
    if not GameTooltip or not GameTooltip.HookScript or globalTooltipHooked then return end
    globalTooltipHooked = true
    if hooksecurefunc then
        hooksecurefunc(GameTooltip, "Show", patchVisibleEchoTooltip)
    end
    GameTooltip:HookScript("OnShow", function(tooltip)
        local owner = tooltip.GetOwner and tooltip:GetOwner()
        if isEchoTooltipOwner(owner) then return end
        if isEbonholdTooltipOwner(owner) or tooltipHasClassLevel(tooltip) or tooltipHasEbonholdResource(tooltip) or tooltipHasEbonholdTreeNode(tooltip) then
            patchVisibleTooltip(owner)
        end
    end)
    GameTooltip:HookScript("OnUpdate", function(tooltip)
        local owner = tooltip.GetOwner and tooltip:GetOwner()
        if not isTranslationEnabled() or isEchoTooltipOwner(owner) then return end
        if (isEbonholdTooltipOwner(owner) or tooltipHasEbonholdTreeNode(tooltip)) and tooltipHasUntranslatedText(tooltip) then
            patchVisibleTooltip(owner)
        end
    end)
    GameTooltip:HookScript("OnHide", function()
        for line = 1, 40 do
            updateFontStringFont(_G["GameTooltipTextLeft" .. line], "")
            updateFontStringFont(_G["GameTooltipTextRight" .. line], "")
        end
    end)
end

local itemTooltipNames = {
    "GameTooltip", "ItemRefTooltip", "ShoppingTooltip1", "ShoppingTooltip2",
    "ShoppingTooltip3", "ItemRefShoppingTooltip1", "ItemRefShoppingTooltip2",
}
local hookedItemTooltips = setmetatable({}, { __mode = "k" })
local itemTooltipFonts = setmetatable({}, { __mode = "k" })

local function isEchoTomeTooltip(tooltip)
    if not tooltip.GetItem then return false end
    local name, link = tooltip:GetItem()
    if type(link) ~= "string" then return false end
    local itemId = tonumber(link:match("item:(%d+)"))
    local project = _G.ProjectEbonhold
    local database = project and project.PerkDatabase
    local echo = itemId and database and database[itemId - 100000]
    if echo and echo.isTome then return true end
    return type(name) == "string" and (name:find("^Tome of Echo:") ~= nil or name == "Tome of Quickened Tempo")
end

local function hasLocalizedTomeEffect(tooltip, prefix)
    for index = 1, tooltip:NumLines() - 1 do
        local label = _G[prefix .. "Left" .. index]
        local text = label and label:GetText()
        if text == "Unlocks Echo:" or text == "Открывает эхо:" then
            local line = _G[prefix .. "Left" .. (index + 1)]
            local description = line and line:GetText()
            if type(description) == "string" then
                return description:find("[\208\209]") ~= nil or EbonholdRU_TranslateEchoText(description) ~= description
            end
            return false
        end
    end
    return false
end

local function patchItemTooltip(tooltip)
    local prefix = tooltip:GetName()
    if not prefix then return end
    prefix = prefix .. "Text"
    local tome = isEchoTomeTooltip(tooltip)
    local translate = EbonholdRU_TranslateEquipmentText
    local enabled = isEquipmentTranslationEnabled
    if tome then
        local hasEffect = hasLocalizedTomeEffect(tooltip, prefix)
        translate = function(text) return EbonholdRU_TranslateEchoTomeText(text, hasEffect) end
        enabled = EbonholdRU_IsEchoTranslationEnabled
    end
    local changed = false
    local function patchLine(line)
        if patchFontString(line, false, translate, enabled) then changed = true end
        if originalFontStringFonts[line] then
            local fonts = itemTooltipFonts[tooltip] or {}
            fonts[line] = true
            itemTooltipFonts[tooltip] = fonts
        end
    end
    for index = 1, tooltip:NumLines() do
        local left = _G[prefix .. "Left" .. index]
        local right = _G[prefix .. "Right" .. index]
        if left and (tome or EbonholdRU_IsEquipmentEffect(left:GetText())) then patchLine(left) end
        if tome and right and right:IsShown() then patchLine(right) end
    end
    if changed and tooltip:IsShown() then tooltip:Show() end
end

local function restoreItemTooltipFonts(tooltip)
    local fonts = itemTooltipFonts[tooltip]
    if not fonts then return end
    for line in pairs(fonts) do updateFontStringFont(line, "") end
    itemTooltipFonts[tooltip] = nil
end

local function hookItemTooltips()
    for _, name in ipairs(itemTooltipNames) do
        local tooltip = _G[name]
        if tooltip and tooltip.HookScript and not hookedItemTooltips[tooltip] then
            hookedItemTooltips[tooltip] = true
            tooltip:HookScript("OnTooltipSetItem", patchItemTooltip)
            tooltip:HookScript("OnTooltipCleared", restoreItemTooltipFonts)
        end
    end
end

local function refreshItemTooltips()
    for _, name in ipairs(itemTooltipNames) do
        local tooltip = _G[name]
        if tooltip and tooltip:IsShown() then patchItemTooltip(tooltip) end
    end
end

local affixTooltipHooked = false
local hookedAnvil = false
local rebuildingAffixTooltip = false

local function isAffixTranslationEnabled()
    return EbonholdRU_Config.affixEnabled ~= false
end

local function patchAnvil()
    local anvil = _G.EbonholdExtractionFrame
    if anvil and anvil:IsShown() then
        patchFrame(anvil, false, {}, addon.TranslateAnvilText, isAffixTranslationEnabled)
    end
end

local function patchAffixTooltip(tooltip)
    if rebuildingAffixTooltip or not isAffixTranslationEnabled() then return end
    local anvil = _G.EbonholdExtractionFrame
    local owner = tooltip:GetOwner()
    local fromAnvil = false
    while anvil and owner do
        if owner == anvil then
            fromAnvil = true
            break
        end
        owner = owner.GetParent and owner:GetParent()
    end

    local prefix = tooltip:GetName() .. "TextLeft"
    if not fromAnvil then
        local learning = false
        for line = 2, tooltip:NumLines() do
            local text = _G[prefix .. line]
            if text and addon.IsAffixEngravingEffect(text:GetText()) then
                learning = true
                break
            end
        end
        if not learning then return end
    end

    local item = fromAnvil and tooltip.GetItem and select(2, tooltip:GetItem())
    local function translate(text)
        if addon.IsAffixEngravingEffect(text) then return addon.TranslateAffixEffect(text) end
        if fromAnvil then return addon.TranslateAnvilText(text, item) end
        return text
    end
    rebuildingAffixTooltip = true
    rebuildTooltipLayout(tooltip, translate, true)
    rebuildingAffixTooltip = false
end

local function hookAffixUI()
    if not hooksecurefunc then return end
    if GameTooltip and not affixTooltipHooked then
        hooksecurefunc(GameTooltip, "Show", patchAffixTooltip)
        affixTooltipHooked = true
    end
    local anvilUI = _G.ExtractionUI
    if anvilUI and type(anvilUI.Refresh) == "function" and not hookedAnvil then
        hooksecurefunc(anvilUI, "Refresh", patchAnvil)
        hookedAnvil = true
        patchAnvil()
    end
end

local function hookShamanTooltip()
    local tooltip = _G.skillTreeCurrentRankTooltip
    if not tooltip or not hooksecurefunc then return end

    local rebuilding = false
    local translatedLineCount = 0
    -- The tree fills this tooltip separately from GameTooltip and calls Show after adding the cost and requirements.
    hooksecurefunc(tooltip, "Show", function(self)
        if rebuilding or not isTranslationEnabled() then return end
        local owner = self:GetOwner()
        if not owner or owner.classId ~= 7 then return end

        rebuilding = true
        rebuildTooltipLayout(self, EbonholdRU_TranslateShamanTooltip)
        translatedLineCount = math.max(translatedLineCount, self:NumLines())
        rebuilding = false
    end)
    tooltip:HookScript("OnHide", function(self)
        local linePrefix = self:GetName() .. "Text"
        for line = 1, translatedLineCount do
            updateFontStringFont(_G[linePrefix .. "Left" .. line], "")
            updateFontStringFont(_G[linePrefix .. "Right" .. line], "")
        end
        translatedLineCount = 0
    end)
end

local function hookPriestTooltip()
    local tooltip = _G.skillTreeCurrentRankTooltip
    if not tooltip or not hooksecurefunc then return end

    local rebuilding = false
    local translatedLineCount = 0
    hooksecurefunc(tooltip, "Show", function(self)
        if rebuilding or not isTranslationEnabled() then return end
        local owner = self:GetOwner()
        if not owner or owner.classId ~= 5 then return end

        rebuilding = true
        rebuildTooltipLayout(self, EbonholdRU_TranslatePriestTooltip)
        translatedLineCount = math.max(translatedLineCount, self:NumLines())
        rebuilding = false
    end)
    tooltip:HookScript("OnHide", function(self)
        local linePrefix = self:GetName() .. "Text"
        for line = 1, translatedLineCount do
            updateFontStringFont(_G[linePrefix .. "Left" .. line], "")
            updateFontStringFont(_G[linePrefix .. "Right" .. line], "")
        end
        translatedLineCount = 0
    end)
end

local function hookAdditionalClassTooltips()
    local tooltip = _G.skillTreeCurrentRankTooltip
    if not tooltip or not hooksecurefunc then return end

    local supportedClassIds = { [1] = true, [2] = true, [3] = true, [4] = true, [6] = true, [8] = true, [9] = true, [11] = true }
    local rebuilding = false
    local translatedLineCount = 0
    hooksecurefunc(tooltip, "Show", function(self)
        if rebuilding or not isTranslationEnabled() then return end
        local owner = self:GetOwner()
        if not owner or not supportedClassIds[owner.classId] then return end

        rebuilding = true
        rebuildTooltipLayout(self, EbonholdRU_TranslateAdditionalClassTooltip)
        translatedLineCount = math.max(translatedLineCount, self:NumLines())
        rebuilding = false
    end)
    tooltip:HookScript("OnHide", function(self)
        local linePrefix = self:GetName() .. "Text"
        for line = 1, translatedLineCount do
            updateFontStringFont(_G[linePrefix .. "Left" .. line], "")
            updateFontStringFont(_G[linePrefix .. "Right" .. line], "")
        end
        translatedLineCount = 0
    end)
end

local function hookCommonTreeTooltip()
    local tooltip = _G.skillTreeCurrentRankTooltip
    if not tooltip or not hooksecurefunc then return end

    local rebuilding = false
    local translatedLineCount = 0
    hooksecurefunc(tooltip, "Show", function(self)
        if rebuilding or not isTranslationEnabled() then return end
        local owner = self:GetOwner()
        if not owner or owner.classId ~= nil or not owner.id or type(owner.spells) ~= "table" then return end

        rebuilding = true
        rebuildTooltipLayout(self, EbonholdRU_TranslateCommonTreeTooltip)
        translatedLineCount = math.max(translatedLineCount, self:NumLines())
        rebuilding = false
    end)
    tooltip:HookScript("OnHide", function(self)
        local linePrefix = self:GetName() .. "Text"
        for line = 1, translatedLineCount do
            updateFontStringFont(_G[linePrefix .. "Left" .. line], "")
            updateFontStringFont(_G[linePrefix .. "Right" .. line], "")
        end
        translatedLineCount = 0
    end)
end

local function hookTreeInfoTooltip()
    local tooltip = _G.skillTreeInfoTooltip
    if not tooltip or not hooksecurefunc then return end

    local rebuilding = false
    local translatedLineCount = 0
    hooksecurefunc(tooltip, "Show", function(self)
        if rebuilding or not isTranslationEnabled() then return end
        local title = _G.skillTreeInfoTooltipTextLeft1
        local titleText = title and title:GetText()
        if titleText ~= "Soul Ashes Progression" and titleText ~= EbonholdRU_Texts["Soul Ashes Progression"]
            and titleText ~= "Apply Changes" and titleText ~= EbonholdRU_Texts["Apply Changes"] then return end

        rebuilding = true
        rebuildTooltipLayout(self, EbonholdRU_Translate)
        translatedLineCount = math.max(translatedLineCount, self:NumLines())
        rebuilding = false
    end)
    tooltip:HookScript("OnHide", function()
        for line = 1, translatedLineCount do
            updateFontStringFont(_G["skillTreeInfoTooltipTextLeft" .. line], "")
        end
        translatedLineCount = 0
    end)
end

local function hookLocalizedConfirmations()
    if not hooksecurefunc or not StaticPopup_FindVisible then return end

    local hookedPopups = setmetatable({}, { __mode = "k" })
    hooksecurefunc("StaticPopup_Show", function(which)
        local translate, enabled
        if which == "PROJECTEBONHOLD_JOURNAL_LOCK_ECHO" then
            translate, enabled = EbonholdRU_TranslateEchoText, EbonholdRU_IsEchoTranslationEnabled
        elseif which == "EBONHOLD_SKILLTREE_FORGET_REBUILD" then
            translate, enabled = EbonholdRU_Translate, isTranslationEnabled
        else
            return
        end
        if not enabled() then return end

        local popup = StaticPopup_FindVisible(which)
        if not popup then return end
        local label = _G[popup:GetName() .. "Text"]
        if patchFontString(label, false, translate, enabled) then
            if StaticPopup_Resize then StaticPopup_Resize(popup, which) end
            if not hookedPopups[popup] then
                hookedPopups[popup] = true
                popup:HookScript("OnHide", function() updateFontStringFont(label, "") end)
            end
        end
    end)
end

local function hookNodeButtons()
    local database = _G.TalentDatabase
    local tree = type(database) == "table" and database[0]
    local nodes = tree and tree.nodes
    if type(nodes) ~= "table" then return end

    for _, node in pairs(nodes) do
        if type(node) == "table" and node.id then
            local button = _G["skillTreeNode" .. node.id]
            hookTooltipOwner(button)
        end
    end
end

local function patchNamedTreeGlobals(seen)
    for name, object in pairs(_G) do
        if type(name) == "string" then
            local lowerName = name:lower()
            if lowerName:find("skilltree", 1, true) or lowerName:find("classhub", 1, true) then
                local objectType = type(object)
                if (objectType == "table" or objectType == "userdata") and object.GetObjectType then
                    patchFrame(object, true, seen)
                end
            end
        end
    end
end

local function patchTreeFrame()
    local frame = _G.skillTreeFrame
    if not frame then return false end

    local seen = {}
    patchFrame(frame, true, seen)
    patchNamedTreeGlobals(seen)
    hookNodeButtons()

    if not hookedTreeFrames[frame] and frame.HookScript then
        hookedTreeFrames[frame] = true
        frame:HookScript("OnShow", function(self)
            treeDataReady()
            local shownSeen = {}
            patchFrame(self, true, shownSeen)
            patchNamedTreeGlobals(shownSeen)
            hookNodeButtons()
        end)
    end
    return true
end

local hookedEchoFrames = setmetatable({}, { __mode = "k" })
local hookedEchoOpeners = setmetatable({}, { __mode = "k" })
local echoFrameNames = {
    ProjectEbonholdEchoJournal = true,
    ProjectEbonholdPerkFrame = true,
    PerkChooseButton = true,
    EchoJournalMicroButton = true,
    EbonholdAutoShowCheck = true,
    EbonholdOrbAlert = true,
    ProjectEbonholdOrbSpendDialog = true,
    ProjectEbonholdOrbRerollSpendPopup = true,
}
local echoFrameCreationHooked = false

local function patchEchoUiFrame(frame)
    if not frame or not frame.GetObjectType then return false end
    patchFrame(frame, true, {}, EbonholdRU_TranslateEchoText, EbonholdRU_IsEchoTranslationEnabled)
    if not hookedEchoFrames[frame] and frame.HookScript then
        hookedEchoFrames[frame] = true
        frame:HookScript("OnShow", function(self)
            patchFrame(self, true, {}, EbonholdRU_TranslateEchoText, EbonholdRU_IsEchoTranslationEnabled)
        end)
    end
    if frame.HookScript and not hookedEchoOpeners[frame] then
        local name = frame.GetName and frame:GetName()
        if name == "EchoJournalMicroButton" or name == "PerkChooseButton" then
            hookedEchoOpeners[frame] = true
            frame:HookScript("OnClick", function()
                for frameName in pairs(echoFrameNames) do
                    patchEchoUiFrame(_G[frameName])
                end
            end)
        end
    end
    return true
end

local echoOffersHooked = false
local function hookEchoOffers()
    if echoOffersHooked or not hooksecurefunc then return end
    local project = _G.ProjectEbonhold
    local perkUI = project and project.PerkUI
    if not perkUI or type(perkUI.Show) ~= "function" then return end

    -- The window's OnShow hook fires before its first cards exist.
    local function patchOffer()
        patchEchoUiFrame(_G.ProjectEbonholdPerkFrame)
    end
    hooksecurefunc(perkUI, "Show", patchOffer)
    if type(perkUI.UpdateSinglePerk) == "function" then
        hooksecurefunc(perkUI, "UpdateSinglePerk", patchOffer)
    end
    echoOffersHooked = true
end

local function patchEchoUiFrames()
    hookEchoOffers()
    local function translateJournalTitle(text)
        if text == "Echoes" then return EbonholdRU_TranslateEchoText(text) end
        return text
    end
    patchFontString(_G.CollectionsJournalTitleText, true, translateJournalTitle, EbonholdRU_IsEchoTranslationEnabled)
    local echoTab = _G.CollectionsJournalTab1
    if echoTab and echoTab.GetFontString then
        local changed = patchFontString(echoTab:GetFontString(), true, translateJournalTitle, EbonholdRU_IsEchoTranslationEnabled)
        if changed and PanelTemplates_TabResize then PanelTemplates_TabResize(echoTab, 0) end
    end
    local found = false
    for frameName in pairs(echoFrameNames) do
        if patchEchoUiFrame(_G[frameName]) then found = true end
    end
    return found
end

local function hookEchoFrameCreation()
    if echoFrameCreationHooked or not hooksecurefunc then return end
    local ok = pcall(hooksecurefunc, "CreateFrame", function(_, frameName)
        if type(frameName) == "string" and echoFrameNames[frameName] then
            patchEchoUiFrame(_G[frameName])
        end
    end)
    if ok then echoFrameCreationHooked = true end
end

local minimapButton
local minimapIcon
local echoMinimapButton
local echoMinimapIcon
local equipmentMinimapButton
local callboardMinimapButton

local function updateMinimapButton()
    if not minimapButton then return end
    local enabled = isTranslationEnabled()
    local tint = enabled and 1 or 0.45
    minimapIcon:SetDesaturated(not enabled)
    minimapIcon:SetVertexColor(tint, tint, tint)
end

local function positionMinimapButton()
    if not minimapButton or not Minimap then return end
    if type(EbonholdRU_Config.minimapAngle) ~= "number" then
        EbonholdRU_Config.minimapAngle = 225
    end
    local angle = math.rad(EbonholdRU_Config.minimapAngle)
    local radius = Minimap:GetWidth() / 2 + 7
    minimapButton:ClearAllPoints()
    minimapButton:SetPoint("CENTER", Minimap, "CENTER", math.cos(angle) * radius, math.sin(angle) * radius)
end

local function updateEchoMinimapButton()
    if not echoMinimapButton then return end
    local enabled = EbonholdRU_IsEchoTranslationEnabled()
    local tint = enabled and 1 or 0.45
    echoMinimapIcon:SetDesaturated(not enabled)
    echoMinimapIcon:SetVertexColor(tint, tint, tint)
end

local function positionEchoMinimapButton()
    if not echoMinimapButton or not Minimap then return end
    if type(EbonholdRU_Config.echoMinimapAngle) ~= "number" then
        EbonholdRU_Config.echoMinimapAngle = 180
    end
    local angle = math.rad(EbonholdRU_Config.echoMinimapAngle)
    local radius = Minimap:GetWidth() / 2 + 7
    echoMinimapButton:ClearAllPoints()
    echoMinimapButton:SetPoint("CENTER", Minimap, "CENTER", math.cos(angle) * radius, math.sin(angle) * radius)
end

local function positionEquipmentMinimapButton()
    if not equipmentMinimapButton or not Minimap then return end
    local angle = math.rad(135)
    local radius = Minimap:GetWidth() / 2 + 7
    equipmentMinimapButton:ClearAllPoints()
    equipmentMinimapButton:SetPoint("CENTER", Minimap, "CENTER", math.cos(angle) * radius, math.sin(angle) * radius)
end

local function positionCallboardMinimapButton()
    if not callboardMinimapButton or not Minimap then return end
    local radius = Minimap:GetWidth() / 2 + 7
    callboardMinimapButton:ClearAllPoints()
    callboardMinimapButton:SetPoint("CENTER", Minimap, "CENTER", 0, -radius)
end

local function createMinimapButton()
    if minimapButton then return true end
    if not Minimap then return false end

    minimapButton = CreateFrame("Button", "EbonholdRussianMinimapButton", Minimap)
    minimapButton:SetWidth(32)
    minimapButton:SetHeight(32)
    minimapButton:SetFrameStrata("MEDIUM")
    minimapButton:SetFrameLevel(Minimap:GetFrameLevel() + 8)
    minimapButton:EnableMouse(true)
    minimapButton:RegisterForClicks("LeftButtonUp")
    minimapButton:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")

    minimapIcon = minimapButton:CreateTexture(nil, "BACKGROUND")
    minimapIcon:SetTexture("Interface\\Icons\\INV_Misc_Book_09")
    minimapIcon:SetWidth(21)
    minimapIcon:SetHeight(21)
    minimapIcon:SetPoint("CENTER", minimapButton, "CENTER", 0, 0)

    local border = minimapButton:CreateTexture(nil, "OVERLAY")
    border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
    border:SetWidth(53)
    border:SetHeight(53)
    border:SetPoint("TOPLEFT", minimapButton, "TOPLEFT", -10, 10)

    minimapButton:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        GameTooltip:AddLine("Ebonhold — Древо талантов", 0.35, 0.8, 1)
        if isTranslationEnabled() then
            GameTooltip:AddLine("Перевод включён", 0.2, 1, 0.2)
        else
            GameTooltip:AddLine("Перевод выключен", 1, 0.3, 0.2)
        end
        GameTooltip:AddLine("Нажмите, чтобы переключить", 1, 1, 1)
        for line = 1, GameTooltip:NumLines() do
            patchFontString(_G["GameTooltipTextLeft" .. line], false)
            patchFontString(_G["GameTooltipTextRight" .. line], false)
        end
        GameTooltip:Show()
    end)
    minimapButton:SetScript("OnLeave", function()
        GameTooltip:Hide()
    end)
    minimapButton:SetScript("OnClick", function()
        EbonholdRU_Config.enabled = not isTranslationEnabled()
        patchTreeFrame()
        updateMinimapButton()
        GameTooltip:Hide()
    end)

    positionMinimapButton()
    updateMinimapButton()
    return true
end

local function createEchoMinimapButton()
    if echoMinimapButton then return true end
    if not Minimap then return false end

    echoMinimapButton = CreateFrame("Button", "EbonholdRussianEchoMinimapButton", Minimap)
    echoMinimapButton:SetWidth(32)
    echoMinimapButton:SetHeight(32)
    echoMinimapButton:SetFrameStrata("MEDIUM")
    echoMinimapButton:SetFrameLevel(Minimap:GetFrameLevel() + 8)
    echoMinimapButton:EnableMouse(true)
    echoMinimapButton:RegisterForClicks("LeftButtonUp")
    echoMinimapButton:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")

    echoMinimapIcon = echoMinimapButton:CreateTexture(nil, "BACKGROUND")
    echoMinimapIcon:SetTexture("Interface\\Icons\\inv_112_arcane_orb")
    echoMinimapIcon:SetWidth(21)
    echoMinimapIcon:SetHeight(21)
    echoMinimapIcon:SetPoint("CENTER", echoMinimapButton, "CENTER", 0, 0)

    local border = echoMinimapButton:CreateTexture(nil, "OVERLAY")
    border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
    border:SetWidth(53)
    border:SetHeight(53)
    border:SetPoint("TOPLEFT", echoMinimapButton, "TOPLEFT", -10, 10)

    echoMinimapButton:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        GameTooltip:AddLine("Ebonhold — Эхо", 0.35, 0.8, 1)
        if EbonholdRU_IsEchoTranslationEnabled() then
            GameTooltip:AddLine("Перевод эха включён", 0.2, 1, 0.2)
        else
            GameTooltip:AddLine("Перевод эха выключен", 1, 0.3, 0.2)
        end
        GameTooltip:AddLine("Нажмите, чтобы переключить", 1, 1, 1)
        for line = 1, GameTooltip:NumLines() do
            patchFontString(_G["GameTooltipTextLeft" .. line], false)
            patchFontString(_G["GameTooltipTextRight" .. line], false)
        end
        GameTooltip:Show()
    end)
    echoMinimapButton:SetScript("OnLeave", function()
        GameTooltip:Hide()
    end)
    echoMinimapButton:SetScript("OnClick", function()
        EbonholdRU_Config.echoEnabled = not EbonholdRU_IsEchoTranslationEnabled()
        patchEchoUiFrames()
        refreshItemTooltips()
        if GameTooltip and GameTooltip.IsShown and GameTooltip:IsShown() then
            if isEchoTooltipOwner(GameTooltip:GetOwner()) then GameTooltip:Hide() end
        end
        updateEchoMinimapButton()
    end)

    positionEchoMinimapButton()
    updateEchoMinimapButton()
    return true
end

local function createEquipmentMinimapButton()
    if equipmentMinimapButton then return true end
    if not Minimap then return false end

    local button = CreateFrame("Button", "EbonholdRussianEquipmentMinimapButton", Minimap)
    equipmentMinimapButton = button
    button:SetWidth(32)
    button:SetHeight(32)
    button:SetFrameStrata("MEDIUM")
    button:SetFrameLevel(Minimap:GetFrameLevel() + 8)
    button:EnableMouse(true)
    button:RegisterForClicks("LeftButtonUp")
    button:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")

    local icon = button:CreateTexture(nil, "BACKGROUND")
    icon:SetTexture("Interface\\Icons\\INV_Chest_Chain_05")
    icon:SetWidth(21)
    icon:SetHeight(21)
    icon:SetPoint("CENTER", button, "CENTER", 0, 0)
    local border = button:CreateTexture(nil, "OVERLAY")
    border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
    border:SetWidth(53)
    border:SetHeight(53)
    border:SetPoint("TOPLEFT", button, "TOPLEFT", -10, 10)

    local function updateIcon()
        local enabled = isEquipmentTranslationEnabled()
        local tint = enabled and 1 or 0.45
        icon:SetDesaturated(not enabled)
        icon:SetVertexColor(tint, tint, tint)
    end
    button:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        GameTooltip:AddLine("Ebonhold — Экипировка", 0.35, 0.8, 1)
        if isEquipmentTranslationEnabled() then
            GameTooltip:AddLine("Перевод эффектов включён", 0.2, 1, 0.2)
        else
            GameTooltip:AddLine("Перевод эффектов выключен", 1, 0.3, 0.2)
        end
        GameTooltip:AddLine("Нажмите, чтобы переключить", 1, 1, 1)
        for index = 1, GameTooltip:NumLines() do
            patchFontString(_G["GameTooltipTextLeft" .. index], false)
        end
        GameTooltip:Show()
    end)
    button:SetScript("OnLeave", function() GameTooltip:Hide() end)
    button:SetScript("OnClick", function()
        EbonholdRU_Config.equipmentEnabled = not isEquipmentTranslationEnabled()
        refreshItemTooltips()
        updateIcon()
        GameTooltip:Hide()
    end)

    positionEquipmentMinimapButton()
    updateIcon()
    return true
end

local function createCallboardMinimapButton()
    if callboardMinimapButton then return true end
    if not Minimap then return false end

    local button = CreateFrame("Button", "EbonholdRussianCallboardMinimapButton", Minimap)
    callboardMinimapButton = button
    button:SetWidth(32)
    button:SetHeight(32)
    button:SetFrameStrata("MEDIUM")
    button:SetFrameLevel(Minimap:GetFrameLevel() + 8)
    button:EnableMouse(true)
    button:RegisterForClicks("LeftButtonUp")
    button:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")

    local icon = button:CreateTexture(nil, "BACKGROUND")
    icon:SetTexture("Interface\\Icons\\INV_Misc_Note_01")
    icon:SetWidth(21)
    icon:SetHeight(21)
    icon:SetPoint("CENTER", button, "CENTER", 0, 0)

    local border = button:CreateTexture(nil, "OVERLAY")
    border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
    border:SetWidth(53)
    border:SetHeight(53)
    border:SetPoint("TOPLEFT", button, "TOPLEFT", -10, 10)

    local function updateIcon()
        local enabled = isCallboardTranslationEnabled()
        local tint = enabled and 1 or 0.45
        icon:SetDesaturated(not enabled)
        icon:SetVertexColor(tint, tint, tint)
    end

    button:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        GameTooltip:AddLine("Ebonhold — Доска «Зов героя»", 0.35, 0.8, 1)
        if isCallboardTranslationEnabled() then
            GameTooltip:AddLine("Перевод включён", 0.2, 1, 0.2)
        else
            GameTooltip:AddLine("Перевод выключен", 1, 0.3, 0.2)
        end
        GameTooltip:AddLine("Нажмите, чтобы переключить", 1, 1, 1)
        for index = 1, GameTooltip:NumLines() do
            patchFontString(_G["GameTooltipTextLeft" .. index], false, originalCallboardText)
        end
        GameTooltip:Show()
    end)
    button:SetScript("OnLeave", function() GameTooltip:Hide() end)
    button:SetScript("OnClick", function()
        EbonholdRU_Config.callboardEnabled = not isCallboardTranslationEnabled()
        patchCallboardFrame()
        if addon.RefreshQuestTranslation then addon.RefreshQuestTranslation() end
        updateIcon()
        GameTooltip:Hide()
    end)

    positionCallboardMinimapButton()
    updateIcon()
    return true
end

local affixMinimapButton

local function positionAffixMinimapButton()
    if not affixMinimapButton or not Minimap then return end
    local radius = Minimap:GetWidth() / 2 + 7
    local angle = math.rad(315)
    affixMinimapButton:ClearAllPoints()
    affixMinimapButton:SetPoint("CENTER", Minimap, "CENTER", math.cos(angle) * radius, math.sin(angle) * radius)
end

local function createAffixMinimapButton()
    if affixMinimapButton then return true end
    if not Minimap then return false end

    local button = CreateFrame("Button", "EbonholdRussianAffixMinimapButton", Minimap)
    affixMinimapButton = button
    button:SetSize(32, 32)
    button:SetFrameStrata("MEDIUM")
    button:SetFrameLevel(Minimap:GetFrameLevel() + 8)
    button:EnableMouse(true)
    button:RegisterForClicks("LeftButtonUp")
    button:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")

    local icon = button:CreateTexture(nil, "BACKGROUND")
    icon:SetTexture("Interface\\Icons\\Trade_BlackSmithing")
    icon:SetWidth(21)
    icon:SetHeight(21)
    icon:SetPoint("CENTER", button, "CENTER", 0, 0)

    local border = button:CreateTexture(nil, "OVERLAY")
    border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
    border:SetWidth(53)
    border:SetHeight(53)
    border:SetPoint("TOPLEFT", button, "TOPLEFT", -10, 10)

    local function updateIcon()
        local enabled = isAffixTranslationEnabled()
        local tint = enabled and 1 or 0.45
        icon:SetDesaturated(not enabled)
        icon:SetVertexColor(tint, tint, tint)
    end

    button:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        GameTooltip:AddLine("Ebonhold — Аффиксы", 0.35, 0.8, 1)
        if isAffixTranslationEnabled() then
            GameTooltip:AddLine("Перевод включён", 0.2, 1, 0.2)
        else
            GameTooltip:AddLine("Перевод выключен", 1, 0.3, 0.2)
        end
        GameTooltip:AddLine("Нажмите, чтобы переключить", 1, 1, 1)
        for line = 1, GameTooltip:NumLines() do
            patchFontString(_G["GameTooltipTextLeft" .. line], false, originalCallboardText)
        end
        GameTooltip:Show()
    end)
    button:SetScript("OnLeave", function() GameTooltip:Hide() end)
    button:SetScript("OnClick", function()
        EbonholdRU_Config.affixEnabled = not isAffixTranslationEnabled()
        patchAnvil()
        updateIcon()
        GameTooltip:Hide()
    end)

    positionAffixMinimapButton()
    updateIcon()
    return true
end

local driver = CreateFrame("Frame")
driver:RegisterEvent("ADDON_LOADED")
driver:RegisterEvent("PLAYER_LOGIN")
driver:RegisterEvent("PLAYER_ENTERING_WORLD")
driver:RegisterEvent("PLAYER_LEVEL_UP")
local retryElapsed = 0

driver:SetScript("OnEvent", function(self, event, loadedAddon)
    if event == "ADDON_LOADED" and loadedAddon ~= "Ebonhold_Russian" then return end
    if event == "ADDON_LOADED" then
        addon.InstallQuestTranslation(patchFontString, isCallboardTranslationEnabled)
        treeDataReady()
        hookShamanTooltip()
        hookPriestTooltip()
        hookAdditionalClassTooltips()
        hookTreeInfoTooltip()
        hookLocalizedConfirmations()
        hookCommonTreeTooltip()
    end
    hookEchoFrameCreation()
    hookGlobalTooltip()
    hookItemTooltips()
    hookAffixUI()
    patchTreeFrame()
    patchEchoUiFrames()
    local callboardReady = hookCallboardUI()
    createMinimapButton()
    createEchoMinimapButton()
    createEquipmentMinimapButton()
    createCallboardMinimapButton()
    createAffixMinimapButton()
    if event == "PLAYER_LOGIN" or event == "PLAYER_ENTERING_WORLD" then
        positionMinimapButton()
        positionEchoMinimapButton()
        positionEquipmentMinimapButton()
        positionCallboardMinimapButton()
        positionAffixMinimapButton()
    end
    self:SetScript("OnUpdate", function(updateFrame, elapsed)
        retryElapsed = retryElapsed + elapsed
        if retryElapsed < 0.5 then return end
        retryElapsed = 0
        hookEchoFrameCreation()
        hookGlobalTooltip()
        hookItemTooltips()
        hookAffixUI()
        local frameReady = patchTreeFrame()
        local buttonReady = createMinimapButton()
        local echoButtonReady = createEchoMinimapButton()
        local equipmentButtonReady = createEquipmentMinimapButton()
        local callboardButtonReady = createCallboardMinimapButton()
        local affixButtonReady = createAffixMinimapButton()
        patchEchoUiFrames()
        callboardReady = hookCallboardUI()
        if treeDataReady() and frameReady and buttonReady and echoButtonReady and equipmentButtonReady
            and callboardButtonReady and affixButtonReady and callboardReady then
            updateFrame:SetScript("OnUpdate", nil)
        end
    end)
end)
