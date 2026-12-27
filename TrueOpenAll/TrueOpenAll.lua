-- True Open All: replaces what the inbox's Open All button does.
-- The game's version makes one pass over the loaded mail (100 at most), and one mail error
-- makes it skip every other stack of that item. This one takes one thing at a time, waits for
-- the answer, retries errors, and waits for the server to send the rest of the mail.
-- As in the game's version, cash on delivery and GM mail are left for you to open yourself.
--
-- Also adds a Take button to an opened mail, which takes everything in that one mail.

local STEP_DELAY = 0.15    -- between takes, the same as the game's own button
local RETRY_DELAY = 1      -- after an error
local ANSWER_WAIT = 5      -- no change in the inbox by then counts as an error
local MAX_TRIES = 3        -- errors in a row for one item (or gold) before leaving it
local REFRESH_WAIT = 150   -- longest wait for more mail with nothing new arriving
local SLOTS = ATTACHMENTS_MAX_RECEIVE or 16

local button
local takeButton
local running = false
local wait = 0
local pending          -- { key, before, age }: the take we're waiting on
local errors = {}      -- key -> errors in a row
local refreshFor = 0   -- seconds spent waiting for more mail
local bagsFull = false

local events = CreateFrame("Frame")
local ticker = CreateFrame("Frame")
ticker:Hide()

local function Print(text)
    print("|cff66ccffTrue Open All:|r " .. text)
end

-- Changes whenever something leaves (or enters) the inbox.
local function Signature()
    local shown, total = GetInboxNumItems()
    local gold, items = 0, 0
    for i = 1, shown do
        local _, _, _, _, money, _, _, count = GetInboxHeaderInfo(i)
        gold = gold + (money or 0)
        items = items + (count or 0)
    end
    return shown .. ":" .. total .. ":" .. gold .. ":" .. items
end

local function GaveUp(key)
    return (errors[key] or 0) >= MAX_TRIES
end

-- The next thing to take: mail index, attachment slot (nil for gold), and its error key.
local function FindNext()
    bagsFull = false
    local noRoom = C_Container.CalculateTotalNumberOfFreeBagSlots() == 0
    for i = 1, (GetInboxNumItems()) do
        local _, _, _, _, money, cod, _, count, _, _, _, _, isGM = GetInboxHeaderInfo(i)
        if not isGM and not (cod and cod > 0) then
            if money and money > 0 and not GaveUp("gold") then
                return i, nil, "gold"
            end
            if count and count > 0 then
                for slot = SLOTS, 1, -1 do
                    if HasInboxItem(i, slot) then
                        local _, id, _, _, _, _, isCurrency = GetInboxItem(i, slot)
                        local key = isCurrency and "currency" or id or "unknown"
                        if not GaveUp(key) then
                            if isCurrency or not noRoom then return i, slot, key end
                            bagsFull = true
                        end
                    end
                end
            end
        end
    end
end

-- The Take button works when the opened mail holds something that's free to take.
local function UpdateTakeButton()
    if not takeButton then return end
    local index = InboxFrame.openMailID
    local canTake = false
    if not running and index and index > 0 and index <= (GetInboxNumItems()) then
        local _, _, _, _, money, cod, _, count = GetInboxHeaderInfo(index)
        canTake = not (cod and cod > 0) and ((money or 0) > 0 or (count or 0) > 0)
    end
    takeButton:SetEnabled(canTake)
end

local function OnTakeClick()
    if C_Mail.IsCommandPending() then return end
    UpdateTakeButton() -- the mail may have changed since the button was last drawn
    if takeButton:IsEnabled() then AutoLootMailItem(InboxFrame.openMailID) end
end

local function Stop(message)
    if not running then return end
    running = false
    pending = nil
    ticker:Hide()
    events:UnregisterEvent("MAIL_FAILED")
    button:SetText(OPEN_ALL_MAIL_BUTTON)
    UpdateTakeButton()
    if message then Print(message) end
end

local function Finish()
    local shown, total = GetInboxNumItems()
    if bagsFull then
        return Stop("your bags are full, so some items are still in the mail.")
    end
    for _, count in pairs(errors) do
        if count >= MAX_TRIES then
            return Stop("done, but the game refused some of it (see the red error text). It's still in the mail.")
        end
    end
    if total > shown then
        return Stop(("stopped with %d more mails the server hasn't sent. Clear some of the mail left here, or reopen the mailbox."):format(total - shown))
    end
    Stop("done.")
end

local function Failed(key)
    errors[key] = (errors[key] or 0) + 1
    pending = nil
    wait = RETRY_DELAY
end

-- Nothing left to take in the loaded mail, but the server has more.
local function WaitForMore()
    if refreshFor >= REFRESH_WAIT then return Finish() end
    local canCheck, seconds = C_Mail.CanCheckInbox()
    if canCheck then
        CheckInbox()
        button:SetText("Loading...")
    else
        button:SetText(("More in %ds"):format(math.ceil(seconds or 0)))
    end
    wait = 1
    refreshFor = refreshFor + 1
end

local function Step()
    if C_Mail.IsCommandPending() then
        wait = STEP_DELAY
        return
    end
    if pending then
        if Signature() == pending.before then
            if pending.age >= ANSWER_WAIT then return Failed(pending.key) end
            wait = STEP_DELAY
            return
        end
        errors[pending.key] = nil
        pending = nil
    end

    local index, slot, key = FindNext()
    if index then
        refreshFor = 0
        button:SetText("Stop")
        pending = { key = key, before = Signature(), age = 0 }
        wait = STEP_DELAY
        if slot then TakeInboxItem(index, slot) else TakeInboxMoney(index) end
        return
    end

    local shown, total = GetInboxNumItems()
    if total > shown and not bagsFull then return WaitForMore() end
    Finish()
end

ticker:SetScript("OnUpdate", function(_, elapsed)
    if pending then pending.age = pending.age + elapsed end
    wait = wait - elapsed
    if wait <= 0 then Step() end
end)

local function OnClick()
    if running then return Stop("stopped.") end
    running = true
    wait, refreshFor, pending = 0, 0, nil
    wipe(errors)
    events:RegisterEvent("MAIL_FAILED")
    button:SetText("Stop")
    UpdateTakeButton()
    ticker:Show()
end

-- Fills the gap left of Reply, at the size of the buttons beside it. It's Reply's child so it
-- hides with the others when the game switches to its gamepad layout.
local function InstallTakeButton()
    if takeButton or not (OpenMailFrame and OpenMailReplyButton) then return end
    takeButton = CreateFrame("Button", nil, OpenMailReplyButton, "UIPanelButtonTemplate")
    takeButton:SetSize(82, 22)
    takeButton:SetPoint("RIGHT", OpenMailReplyButton, "LEFT", 0, 0)
    takeButton:SetText("Take")
    takeButton:SetScript("OnClick", OnTakeClick)
    hooksecurefunc(OpenMailFrame, "Update", UpdateTakeButton)
    UpdateTakeButton()
end

local function Install()
    InstallTakeButton()
    if button or not OpenAllMail then return end
    button = OpenAllMail
    button:SetScript("OnClick", OnClick)
    button:HookScript("OnHide", function() Stop() end)
end

events:RegisterEvent("MAIL_SHOW")
events:RegisterEvent("MAIL_CLOSED")
events:SetScript("OnEvent", function(_, event)
    if event == "MAIL_SHOW" then
        Install()
        -- In case the game loads its mail window after telling us.
        if not button then C_Timer.After(0, Install) end
    elseif event == "MAIL_CLOSED" then
        Stop()
    elseif event == "MAIL_FAILED" and pending then
        Failed(pending.key)
    end
end)
