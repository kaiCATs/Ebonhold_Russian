local _, addon = ...
local catalog = addon.callboardCatalog

local labels = {
    ["Hero's Call Board"] = "Доска «Зов героя»",
    ["Objectives Board"] = "Доска «Зов героя»",
    ["Hero's Call Cache"] = "Тайник «Зов героя»",
    ["Open World"] = "Открытый мир",
    ["Dungeons"] = "Подземелья",
    ["Raids"] = "Рейды",
    ["Profession"] = "Профессии",
    ["Other"] = "Прочее",
    ["Challenge"] = "Испытания",
    ["Torment"] = "Мучение",
    ["Starting Zone"] = "Стартовая зона",
    ["Today"] = "Сегодня",
    ["This Week"] = "На этой неделе",
    ["This week"] = "На этой неделе",
    ["Once Per Account"] = "Один раз на аккаунт",
    ["Once per account"] = "Один раз на аккаунт",
    ["Objectives"] = "Цели",
    ["Rewards"] = "Награды",
    ["Claim All"] = "Забрать все награды",
    ["Claim Reward"] = "Забрать награду",
    ["Ready to claim"] = "Награда готова",
    ["Abandon"] = "Отказаться",
    ["Accept"] = "Принять",
    ["Close"] = "Закрыть",
    ["Travel to Waystone"] = "Переместиться к путевому камню",
    ["Nothing to take here"] = "Здесь пока нет заданий",
    ["Come back after the reset for new contracts."] = "Возвращайтесь за новыми контрактами после сброса.",
    ["Loading..."] = "Загрузка…",
    ["Board disabled"] = "Доска недоступна",
    ["No reward"] = "Без награды",
}
local titlePrefixes = {
    ["Bounty"] = "Награда за голову",
    ["Wanted"] = "Разыскивается",
    ["Culling"] = "Истребление",
    ["Purge"] = "Зачистка",
    ["Pest Control"] = "Борьба с вредителями",
    ["Warband"] = "Боевой отряд",
    ["First Blood"] = "Первая кровь",
}
local objectiveVerbs = {
    { "Hunt down", "Выследите и убейте" },
    { "Clear out", "Истребите" },
    { "Slay", "Убейте" },
    { "Kill", "Убейте" },
    { "Cull", "Убейте" },
    { "Purge", "Уничтожьте" },
    { "Bring", "Принесите" },
    { "Collect", "Соберите" },
    { "Gather", "Соберите" },
    { "Loot", "Добудьте" },
    { "Defeat", "Победите" },
}

function EbonholdRU_TranslateCallboardStatus(text)
    if type(text) ~= "string" then return text end
    text = text:gsub("^Daily(%s+%d+/%d+)", "Ежедневно%1")
    text = text:gsub("^Weekly(%s+%d+/%d+)", "Еженедельно%1")
    text = text:gsub("(|c%x%x%x%x%x%x%x%x)In progress(|r)", "%1Выполняется%2")
    text = text:gsub("(|c%x%x%x%x%x%x%x%x)Ready to claim(|r)", "%1Награда готова%2")
    text = text:gsub("(%-%s+)Daily(%s+%d+/%d+)", "%1Ежедневно%2")
    text = text:gsub("(%-%s+)Weekly(%s+%d+/%d+)", "%1Еженедельно%2")
    text = text:gsub("(%s+%-%s+)account$", "%1на аккаунт")
    text = text:gsub("^In progress", "Выполняется")
    text = text:gsub(" — In progress", " — Выполняется")
    return (text:gsub(" %- In progress", " — Выполняется"))
end

local function translateLabel(text)
    if labels[text] then return labels[text] end
    if catalog.place[text] then return catalog.place[text] end
    local category, count = text:match("^(.-)( |c%x%x%x%x%x%x%x%x%(%d+%)|r)$")
    if labels[category] then return labels[category] .. count end
    text = EbonholdRU_TranslateCallboardStatus(text)
    text = text:gsub("^Daily reset ", "Ежедневный сброс ")
    text = text:gsub("\nWeekly reset ", "\nЕженедельный сброс ")
    text = text:gsub("^Equipped item level ", "Уровень экипировки ")
    text = text:gsub("\nCaches opened ", "\nОткрыто тайников ")
    text = text:gsub("^Hero's Call Cache  ", "Тайник «Зов героя»  ")
    text = text:gsub("^Claim All (%(%d+%))$", "Забрать все награды %1")
    text = text:gsub("^Ready to claim$", "Награда готова")
    text = text:gsub("^Accept %(costs (.+)%)$", "Принять (цена %1)")
    text = text:gsub("^Today:(.+) claimed", "Сегодня получено%1")
    text = text:gsub("^This week:(.+) claimed", "На этой неделе получено%1")
    text = text:gsub("  %-  one character of your account$", " — один персонаж на аккаунте")
    text = text:gsub("^(|c%x%x%x%x%x%x%x%x)No reward(|r)$", "%1Без награды%2")
    text = text:gsub("^(|c%x%x%x%x%x%x%x%x)You are above level (%d+), the top of this contract: claiming it pays nothing%.(|r)$",
        "%1Вы выше максимального уровня задания (%2). За сдачу награды нет.%3")
    return text
end

local function craftItemName(text)
    return catalog.craft[text] or text
end

local function trackedObjective(text, category)
    local subject, count = text:match("^(.-)(:%s*%d+%s*/%s*%d+.*)$")
    if not subject then return end
    local localized = catalog.objective[subject]
    if not localized and category == 4 then
        localized = craftItemName(subject)
    end
    if not localized then
        local monster = subject:match("^(.+) slain$")
        if monster then localized = "Убито: " .. monster end
    end
    return localized and localized .. count
end

local function translateObjective(text, category)
    local exact = catalog.log[text] or catalog.objective[text] or trackedObjective(text, category)
    if exact then return exact end
    if category == 4 then
        local count, item = text:match("^Bring (%d+) (.-) to the Call Board%.?$")
        if count then
            return "Принесите " .. count .. " шт. предмета «" .. craftItemName(item) .. "» на доску «Зов героя»."
        end
    end

    for _, pair in ipairs(objectiveVerbs) do
        local remainder = text:match("^" .. pair[1] .. " (.+)$")
        if remainder then
            -- Join only separate counted objectives. The target or item may contain "and".
            remainder = remainder:gsub(" and (%d+ )", " и %1")
            remainder = remainder:gsub(" in (.+)%.?$", function(location)
                local bare = location:gsub("%.$", "")
                if not catalog.place[bare] then return " in " .. location end
                local kind = category == 1 and "подземелье" or category == 2 and "рейде" or "зоне"
                return " в " .. kind .. " «" .. catalog.place[bare] .. "»" .. (location:sub(-1) == "." and "." or "")
            end)
            return pair[2] .. " " .. remainder
        end
    end
    return text
end

function EbonholdRU_TranslateCallboardText(text, category, field)
    if type(text) ~= "string" or text == "" then return text end
    if not field then return translateLabel(text) end
    local prefix, body = text:match("^(|c%x%x%x%x%x%x%x%x%b[]|r%s*)(.*)$")
    if not prefix then prefix, body = text:match("^([%s%-]+)(%S.*)$") end
    if not prefix then prefix, body = text:match("^(%b[]%s+)(.*)$") end
    prefix, body = prefix or "", body or text

    local translated
    if field == "title" then
        translated = catalog.title[body]
        if not translated then
            local lead, name = body:match("^([^:]+): (.+)$")
            if titlePrefixes[lead] then translated = titlePrefixes[lead] .. ": " .. name end
            if lead == "Clear the Halls" then translated = "Зачистка залов: " .. (catalog.place[name] or name) end
        end
    elseif field == "note" then
        translated = catalog.note[body] or catalog.log[body]
        if not translated and body:match("^No need to reach the end of .+: the halls themselves are worth clearing%.?$") then
            translated = "До конца подземелья идти не обязательно. Достаточно зачистить его залы."
        end
    else
        translated = translateObjective(body, category)
    end
    return prefix .. (translated or body)
end
