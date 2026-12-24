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
  CONFIRM_FOR = 120, -- the same, when the game asks the player to confirm a mail to a stranger
  MAX_RECIPIENTS = 200, -- different "A > B" pairs kept per character
  MAX_PENDING = 10,
  SLOTS = 12, -- attachment slots looked at when ATTACHMENTS_MAX_SEND isn't there
}

local pending = {} -- mails sent and not settled yet, oldest first
local draft -- what the send form held at the last MAIL_SEND_INFO_UPDATE
local confirmAt -- GetTime() the game last asked to confirm a mail, until SendMail's hook takes it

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

-- Mails whose confirm dialog must be gone, because the player sends another mail or opened another
-- window: a purchase of the same amount isn't their postage. One asked about just now stays (the event
-- can belong to the mail being sent, not to the one it was noted on).
function ns.DropUnconfirmedMails(now)
  for i = #pending, 1, -1 do
    local mail = pending[i]
    if mail.askedAt and mail.askedAt < now and not mail.counted then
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

-- SECURE_TRANSFER_CONFIRM_SEND_MAIL: gold or items to a stranger; the mail goes only once the player
-- confirms, which can take longer than MAIL_FOR. The event can come before SendMail's hook (fired
-- inside SendMail) or after it, in the same frame or a later one.
function ns.OnMailConfirm(now)
  Purge(now)
  local newest = pending[#pending]
  if newest and not newest.counted then
    newest.askedAt = now
    newest.untilTime = now + ns.MAIL.CONFIRM_FOR
  end
  if not (newest and newest.sentAt == now) then
    confirmAt = now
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
  if form.price + form.money > 0 then -- an emptied form may be the confirmed mail itself going out
    ns.DropUnconfirmedMails(now)
  end
  if #pending >= ns.MAIL.MAX_PENDING then
    table.remove(pending, 1)
  end
  local asked = confirmAt == now
  confirmAt = nil
  pending[#pending + 1] = {
    sentAt = now,
    askedAt = asked and now or nil, -- when the game asked to confirm it
    recipient = recipient,
    money = form.money,
    cod = form.cod,
    expected = form.price + form.money, -- what leaves the purse: postage, and the gold if not COD
    items = form.items,
    untilTime = now + (asked and ns.MAIL.CONFIRM_FOR or ns.MAIL.MAIL_FOR),
  }
end

-- MAIL_SEND_SUCCESS: the mail whose money already left, else the newest (an older one that is still
-- waiting may have failed without an event).
function ns.OnMailSent(now)
  Purge(now)
  local at
  for i = #pending, 1, -1 do
    local mail = pending[i]
    if not mail.succeeded and (mail.lossSeen or not at) then
      at = i
      if mail.lossSeen then
        break
      end
    end
  end
  local mail = at and pending[at]
  if mail then
    mail.succeeded = true
    Count(mail)
    if mail.lossSeen or mail.expected == 0 then
      table.remove(pending, at)
    end
  end
end

-- MAIL_FAILED: the newest mail that wasn't counted didn't go. An older one can still be there after its
-- confirm dialog was cancelled.
function ns.OnMailFailed(now)
  Purge(now)
  for i = #pending, 1, -1 do
    if not pending[i].counted then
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
  pending, draft, confirmAt = {}, nil, nil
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
