-- Mail sent: how many, to whom, the gold and cash-on-delivery in them, the attachments. Logic apart
-- from the hook and the events, which Tracker.lua owns.
--
-- MAIL_SEND_SUCCESS and MAIL_FAILED were never seen firing on Forever (MAIL_CLOSED had the same
-- problem), so a mail counts once, on whichever comes first within MAIL_FOR seconds: the success
-- event, or the loss of money that postage plus the gold sent adds up to. MAIL_FAILED forgets a mail
-- that wasn't counted yet. That loss of money is the mail's: Money.lua asks `ns.MailMoneyLoss` first,
-- so it never becomes "Gold spent at vendors" when a merchant window closed a moment ago.
--
-- Recipients' names are saved only in the player's own SavedVariables. Never printed or sent.
local _, ns = ...

ns.MAIL = {
  MAIL_FOR = 5, -- seconds a sent mail waits for its success event or its money
  MAX_RECIPIENTS = 200, -- different "A > B" pairs kept per character
  MAX_PENDING = 10,
  SLOTS = 12, -- attachment slots looked at when ATTACHMENTS_MAX_SEND isn't there
}

local pending = {} -- mails sent and not settled yet, oldest first
local draft -- what the send form held at the last MAIL_SEND_INFO_UPDATE

local function Read(f)
  if type(f) ~= "function" then
    return 0
  end
  local ok, v = pcall(f)
  if ok and type(v) == "number" and ns.IsReadable(v) and v > 0 then
    return v
  end
  return 0
end

-- What the send form holds now: gold, cash on delivery, postage, attachments.
local function ReadForm()
  local items = 0
  if type(HasSendMailItem) == "function" then
    for slot = 1, _G.ATTACHMENTS_MAX_SEND or ns.MAIL.SLOTS do
      local ok, has = pcall(HasSendMailItem, slot)
      if ok and has and ns.IsReadable(has) then
        items = items + 1
      end
    end
  end
  return {
    money = Read(GetSendMailMoney),
    cod = Read(GetSendMailCOD),
    price = Read(GetSendMailPrice),
    items = items,
  }
end

-- Postage doesn't count: the game may charge it for an empty form.
local function Filled(form)
  return form.money > 0 or form.cod > 0 or form.items > 0
end

-- MAIL_SHOW: a form remembered earlier must not leak into the next mail.
function ns.ForgetMailForm()
  draft = nil
end

-- MAIL_SEND_INFO_UPDATE: the form changed. Remembered in case it's already emptied when SendMail's
-- hook runs.
function ns.RememberMailForm()
  draft = ReadForm()
end

local function Purge(now)
  for i = #pending, 1, -1 do
    if now > pending[i].untilTime then
      table.remove(pending, i)
    end
  end
end

local function Count(mail)
  if mail.counted then
    return
  end
  mail.counted = true
  ns.Add("mailsSent")
  if mail.recipient then
    local char = ns.char
    local key = (char and char.name or "?") .. " > " .. mail.recipient
    -- Typed by hand: "friend" and "Friend" are one row (the first spelling is kept).
    local saved = char and char.stats.mailRecipients
    if saved and saved[key] == nil then
      local lower = key:lower()
      for existing in pairs(saved) do
        if existing:lower() == lower then
          key = existing
          break
        end
      end
    end
    ns.AddCapped("mailRecipients", key, ns.MAIL.MAX_RECIPIENTS)
  end
  if mail.money > 0 then
    ns.Add("goldMailed", mail.money)
  end
  if mail.cod > 0 then
    ns.Add("codMails")
  end
  if mail.items > 0 then
    ns.Add("mailItems", mail.items)
  end
end

-- hooksecurefunc("SendMail"): a mail was sent to `recipient` (arguments are the player's own).
function ns.OnSendMail(recipient, now)
  Purge(now)
  local form = ReadForm()
  if not Filled(form) and draft then
    local price = form.price
    form = draft
    form.price = math.max(form.price, price)
  end
  draft = nil
  if type(recipient) == "string" and ns.IsReadable(recipient) then
    recipient = recipient:match("^%s*(.-)%s*$")
    recipient = recipient ~= "" and recipient:sub(1, 60) or nil
  else
    recipient = nil
  end
  if #pending >= ns.MAIL.MAX_PENDING then
    table.remove(pending, 1)
  end
  pending[#pending + 1] = {
    recipient = recipient,
    money = form.money,
    cod = form.cod,
    expected = form.price + form.money, -- what leaves the purse: postage, and the gold if not COD
    items = form.items,
    untilTime = now + ns.MAIL.MAIL_FOR,
  }
end

-- MAIL_SEND_SUCCESS.
function ns.OnMailSent(now)
  Purge(now)
  for i, mail in ipairs(pending) do
    if not mail.succeeded then
      mail.succeeded = true
      Count(mail)
      if mail.lossSeen or mail.expected == 0 then
        table.remove(pending, i)
      end
      return
    end
  end
end

-- MAIL_FAILED: the oldest mail that wasn't counted didn't go.
function ns.OnMailFailed(now)
  Purge(now)
  for i, mail in ipairs(pending) do
    if not mail.counted then
      table.remove(pending, i)
      return
    end
  end
end

-- A loss of money (copper): true if it's postage and gold of a mail just sent, which counts it. Money.lua
-- doesn't give a loss like that to anything else.
function ns.MailMoneyLoss(spent, now)
  Purge(now)
  -- The newest first: a mistyped name that failed without MAIL_FAILED is older than the one sent after it.
  for i = #pending, 1, -1 do
    local mail = pending[i]
    if not mail.lossSeen and mail.expected > 0 and mail.expected == spent then
      mail.lossSeen = true
      Count(mail)
      if mail.succeeded then
        table.remove(pending, i)
      end
      return true
    end
  end
  return false
end

-- Forgets the mails waiting (a loading screen).
function ns.ClearMails()
  pending, draft = {}, nil
end

-- A recipient row's name: "You > Name", with "(yours)" after one of the player's own characters.
function ns.MailRecipientName(key)
  local to = type(key) == "string" and key:match(" > (.+)$")
  if not to then
    return key
  end
  local name = (to:match("^([^%-]+)") or to):lower()
  to = to:lower()
  for _, char in pairs(CountlessDB and CountlessDB.chars or {}) do
    local own = type(char) == "table" and type(char.name) == "string" and char.name:lower()
    if own and (own == to or own == name) then
      return key .. " (yours)"
    end
  end
  return key
end
