-- Where gold goes and comes from: each change of the character's money is given to at most one
-- cause (a repair, a vendor, a trainer, the auction house, mail), or to none. What matches
-- nothing stays only in "Gold earned" and "Gold spent", so the causes never add up to more than
-- those two. Pure logic: Tracker.lua feeds it the money difference and the events around it.
--
-- Contexts come from the windows that are open (merchant, trainer, auction house, mailbox) and
-- stay on for CLOSE_GRACE seconds after closing, because the money can arrive after the window
-- is gone. Marks (a repair, an auction sale, a quest reward) are set by hooks and events just
-- before the money moves, and used up by the first change of money that fits.
local _, ns = ...

local CLOSE_GRACE = 1 -- seconds a context counts after its window closed
local MARK_FOR = 2 -- seconds a repair, sale or quest mark waits for its money

local open = {} -- [context] = true while its window is open
local closedAt = {} -- [context] = GetTime() it closed
local repairUntil, saleUntil -- a repair / an auction sale is expected until then
local questMoney, questUntil -- a quest reward of this much (copper) is expected until then

-- A window opened or closed. context: "merchant", "trainer", "auction" or "mail".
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
  open, closedAt = {}, {}
  repairUntil, saleUntil, questMoney, questUntil = nil, nil, nil, nil
end

-- Repair all, paid by the player: the next loss is the repair.
function ns.MarkRepair(now)
  repairUntil = now + MARK_FOR
end

-- An auction sale's mail is being taken: the next gain is the sale.
function ns.MarkAuctionSale(now)
  saleUntil = now + MARK_FOR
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
    if repairUntil and now <= repairUntil then
      repairUntil = nil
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
    elseif saleUntil and now <= saleUntil then
      saleUntil = nil
      ns.Add("goldFromAuctions", diff)
    elseif Active("mail", now) then
      ns.Add("goldFromMail", diff)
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
