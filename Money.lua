-- Where gold goes and comes from: each change of the character's money is given to at most one
-- cause (a repair, a vendor, a trainer, the auction house, mail), or to none. What matches
-- nothing stays only in "Gold earned" and "Gold spent", so the causes never add up to more than
-- those two. Pure logic: Tracker.lua feeds it the money difference and the events around it.
--
-- Contexts come from the windows that are open (merchant, trainer, auction house) and stay on
-- for CLOSE_GRACE seconds after closing, because the money can arrive after the window is gone.
-- Marks (a repair, money taken from a mail, a quest reward) are set by hooks and events just
-- before the money moves, and used up by the first change of money that fits. Mail has no
-- context: MAIL_CLOSED was never seen firing on Forever, so an open mailbox could stay "open"
-- and claim looted gold.
local _, ns = ...

local CLOSE_GRACE = 1 -- seconds a context counts after its window closed
local MARK_FOR = 2 -- seconds a repair or quest mark waits for its money
local MAIL_FOR = 5 -- seconds money taken from a mail is waited for

local open = {} -- [context] = true while its window is open
local closedAt = {} -- [context] = GetTime() it closed
local repairUntil, repairCost -- a repair of this much (nil: unknown) is expected until then
local mails = {} -- money taken from mails, oldest first: { id = metric, amount = copper or nil, untilTime }
local questMoney, questUntil -- a quest reward of this much (copper) is expected until then

-- A window opened or closed. context: "merchant", "trainer" or "auction".
function ns.MoneyContext(context, isOpen, now)
  if isOpen then
    open[context] = true
  elseif open[context] then
    open[context] = nil
    closedAt[context] = now
  end
end

local function Active(context, now)
  return open[context] or (closedAt[context] ~= nil and now - closedAt[context] <= CLOSE_GRACE)
end

-- Forgets every context and mark (a loading screen, or the catch-up at login).
function ns.ClearMoneyContexts()
  open, closedAt, mails = {}, {}, {}
  repairUntil, repairCost, questMoney, questUntil = nil, nil, nil, nil
end

-- Repair all, paid by the player. cost: what it costs; nil or 0 if unknown, then the next loss
-- is the repair.
function ns.MarkRepair(cost, now)
  repairUntil = now + MARK_FOR
  repairCost = type(cost) == "number" and cost > 0 and cost or nil
end

-- Money is being taken from a mail. isSale: an auction sale's mail; amount: copper, or nil if
-- unknown (then the next gain that fits nothing else is this mail's).
function ns.MarkMail(isSale, amount, now)
  local id = isSale and "goldFromAuctions" or "goldFromMail"
  mails[#mails + 1] = { id = id, amount = amount, untilTime = now + MAIL_FOR }
end

-- Counts a gain that came from mail: the mail with that amount, else all waiting mails if they
-- add up to it (two mails in one change of money), else the oldest with an unknown amount.
local function CountMail(gain, now)
  for i = #mails, 1, -1 do
    if now > mails[i].untilTime then
      table.remove(mails, i)
    end
  end
  local sum, unknown = 0, nil
  for i, mail in ipairs(mails) do
    if mail.amount == gain then
      ns.Add(mail.id, gain)
      table.remove(mails, i)
      return
    end
    sum = sum + (mail.amount or 0)
    unknown = unknown or (not mail.amount and i or nil)
  end
  if unknown then
    ns.Add(mails[unknown].id, gain)
    table.remove(mails, unknown)
  elseif sum == gain then
    for _, mail in ipairs(mails) do
      ns.Add(mail.id, mail.amount)
    end
    mails = {}
  end
end

-- A quest was turned in with this reward: that gain is not caused by an open window.
function ns.MarkQuestMoney(amount, now)
  if type(amount) == "number" and amount > 0 then
    questMoney, questUntil = amount, now + MARK_FOR
  end
end

local function InRepairMode()
  return _G.InRepairMode ~= nil and _G.InRepairMode() == true
end

-- Gives a change of money (copper, not zero) to a cause, if any, and counts it there.
function ns.MoneyChanged(diff, now)
  if diff < 0 then
    local spent = -diff
    if ns.MailMoneyLoss and ns.MailMoneyLoss(spent, now) then
      return -- postage and gold of a mail just sent: counted there
    end
    if repairUntil and now <= repairUntil and (not repairCost or repairCost == spent) then
      repairUntil, repairCost = nil, nil
      ns.Add("goldOnRepairs", spent)
    elseif Active("merchant", now) and open.merchant and InRepairMode() then
      ns.Add("goldOnRepairs", spent)
    elseif Active("merchant", now) then
      ns.Add("goldAtVendors", spent)
    elseif Active("trainer", now) then
      ns.Add("goldOnTraining", spent)
    elseif Active("auction", now) then
      ns.Add("goldAtAuction", spent)
    end
  elseif diff > 0 then
    if questUntil and now <= questUntil and diff == questMoney then
      questMoney, questUntil = nil, nil -- a quest reward: no window caused it
    else
      CountMail(diff, now)
    end
  end
end

-- What a trade moved, from the amounts both sides put in the trade window. Never taken from
-- the money difference. Returns the amounts, or nil if they can't be read.
function ns.TradeAmounts()
  if not (GetPlayerTradeMoney and GetTargetTradeMoney) then
    return nil
  end
  local give, get = GetPlayerTradeMoney(), GetTargetTradeMoney()
  if type(give) == "number" and type(get) == "number" and ns.IsReadable(give) and ns.IsReadable(get) then
    return give, get
  end
  return nil
end
