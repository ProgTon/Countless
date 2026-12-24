-- Where gold goes and comes from: repairs, vendors, trainers, the auction house, mail, trades.
-- Run from the repo root:
--   lua5.1 tests/test_gold.lua
local wow = dofile("../wow-addon-kit/testing/wowstub.lua")
local t = wow.runner()
local game = dofile("tests/support/game.lua")

-- The parts of the game this reads.
local repairMode, invoice = false, nil
_G.InRepairMode = function()
  return repairMode
end
function RepairAllItems() end
function TakeInboxMoney() end
function AutoLootMailItem() end
function GetInboxInvoiceInfo()
  return invoice
end
local mailMoney -- the mail's money; nil: unreadable
function GetInboxHeaderInfo()
  return nil, nil, "Sender", "Subject", mailMoney
end
local repairCost
function GetRepairAllCost()
  return repairCost
end
local tradeGive, tradeGet = 0, 0
function GetPlayerTradeMoney()
  return tradeGive
end
function GetTargetTradeMoney()
  return tradeGet
end
ERR_TRADE_COMPLETE = "Trade complete."

game.money = 1000000
wow.clock = 1000
local ns = wow.loadAddon("Countless")
wow.fire("ADDON_LOADED", "Countless")
wow.fire("PLAYER_LOGIN")
wow.fire("PLAYER_ENTERING_WORLD", true, false)

local function stat(id)
  return ns.char.stats[id] or 0
end
local function snapshot()
  local ids = { "goldOnRepairs", "goldAtVendors", "goldOnTraining", "goldAtAuction", "goldFromAuctions",
    "goldFromMail", "goldTradedAway", "goldFromTrades", "moneyEarned", "moneySpent" }
  local s = {}
  for _, id in ipairs(ids) do
    s[id] = stat(id)
  end
  return s
end
-- How much each stat rose since a snapshot, as a table with only the ones that did.
local function rose(before)
  local out = {}
  for id, value in pairs(before) do
    if stat(id) ~= value then
      out[id] = stat(id) - value
    end
  end
  return out
end
local function pay(copper) -- the character's money changes by copper (negative: spends)
  game.money = game.money + copper
  wow.fire("PLAYER_MONEY")
end
local function at(seconds)
  wow.clock = wow.clock + seconds
end
local function window(open, name)
  wow.fire(name .. (open and "_SHOW" or "_CLOSED"))
end
local function onlyCause(before, id, amount)
  local r = rose(before)
  local expected = amount < 0 and { moneySpent = -amount } or { moneyEarned = amount }
  if id then
    expected[id] = math.abs(amount)
  end
  for key, value in pairs(expected) do
    t.eq(r[key], value, key)
  end
  for key in pairs(r) do
    t.eq(expected[key] ~= nil, true, "unexpected " .. key)
  end
end

t.test("the new metrics get since/sinceTime", function()
  for _, id in ipairs({ "goldOnRepairs", "goldAtVendors", "goldOnTraining", "goldAtAuction", "goldFromAuctions",
    "goldFromMail", "goldTradedAway", "goldFromTrades" }) do
    t.eq(ns.char.since[id] ~= nil and ns.char.sinceTime[id] ~= nil, true, id)
  end
end)

t.test("money with no window open has no cause", function()
  local b = snapshot()
  pay(-500)
  pay(300)
  t.eq(rose(b).moneySpent, 500, "spent")
  t.eq(rose(b).moneyEarned, 300, "earned")
  t.eq(rose(b).goldAtVendors, nil, "no cause")
end)

t.test("vendors: buying counts, selling at the same vendor doesn't", function()
  local b = snapshot()
  window(true, "MERCHANT")
  pay(-1200)
  onlyCause(b, "goldAtVendors", -1200)
  b = snapshot()
  pay(700) -- selling: the game already counts gold from vendors
  onlyCause(b, nil, 700)
  window(false, "MERCHANT")
  window(false, "MERCHANT") -- fires twice: harmless
end)

t.test("repair all, then a purchase; a guild-paid repair marks nothing", function()
  local b = snapshot()
  window(true, "MERCHANT")
  wow.callHooks("RepairAllItems", false)
  pay(-4000)
  onlyCause(b, "goldOnRepairs", -4000)
  b = snapshot()
  pay(-100) -- the mark is used up
  onlyCause(b, "goldAtVendors", -100)
  b = snapshot()
  wow.callHooks("RepairAllItems", true) -- the guild pays
  pay(-50)
  onlyCause(b, "goldAtVendors", -50)
  window(false, "MERCHANT")
end)

t.test("repairing one item in repair mode is a repair", function()
  window(true, "MERCHANT")
  repairMode = true
  local b = snapshot()
  pay(-250)
  onlyCause(b, "goldOnRepairs", -250)
  repairMode = false
  window(false, "MERCHANT")
end)

t.test("a repair mark runs out after 2 seconds", function()
  window(true, "MERCHANT")
  wow.callHooks("RepairAllItems", false)
  at(3)
  local b = snapshot()
  pay(-80)
  onlyCause(b, "goldAtVendors", -80)
  window(false, "MERCHANT")
end)

t.test("a loss shortly after closing still counts; much later it doesn't", function()
  window(true, "MERCHANT")
  window(false, "MERCHANT")
  at(0.5)
  local b = snapshot()
  pay(-30)
  onlyCause(b, "goldAtVendors", -30)
  at(2)
  b = snapshot()
  pay(-30)
  onlyCause(b, nil, -30)
end)

t.test("training and the auction house", function()
  local b = snapshot()
  window(true, "TRAINER")
  pay(-900)
  onlyCause(b, "goldOnTraining", -900)
  window(false, "TRAINER")
  at(5)
  b = snapshot()
  window(true, "AUCTION_HOUSE")
  pay(-3000) -- a bid, a buyout or a deposit
  onlyCause(b, "goldAtAuction", -3000)
  window(false, "AUCTION_HOUSE")
  at(5)
end)

t.test("mail: an auction sale, other mail, and a quest reward with the mailbox open", function()
  window(true, "MAIL")
  invoice = "seller"
  local b = snapshot()
  wow.callHooks("TakeInboxMoney", 1)
  pay(8000)
  onlyCause(b, "goldFromAuctions", 8000)
  invoice = nil
  b = snapshot()
  wow.callHooks("TakeInboxMoney", 2)
  pay(500) -- another mail
  onlyCause(b, "goldFromMail", 500)
  b = snapshot()
  wow.fire("QUEST_TURNED_IN", 123, 400, 777)
  pay(777)
  onlyCause(b, nil, 777) -- the quest, not the mail
  b = snapshot()
  pay(777) -- the same amount again, but no mail was taken: loot, say
  onlyCause(b, nil, 777)
  window(false, "MAIL")
  at(5)
end)

t.test("a secret or other invoice type is plain mail", function()
  window(true, "MAIL")
  local secret = {}
  issecretvalue = function(v)
    return v == secret
  end
  invoice = secret
  local b = snapshot()
  wow.callHooks("AutoLootMailItem", 1)
  pay(900)
  issecretvalue = nil
  onlyCause(b, "goldFromMail", 900)
  invoice = "buyer"
  b = snapshot()
  wow.callHooks("AutoLootMailItem", 1)
  pay(100)
  onlyCause(b, "goldFromMail", 100)
  window(false, "MAIL")
  invoice = nil
  at(5)
end)

t.test("mails taken quickly go to the right cause, by amount", function()
  local b = snapshot()
  invoice, mailMoney = nil, 0 -- only items
  wow.callHooks("AutoLootMailItem", 1)
  invoice, mailMoney = "seller", 100
  wow.callHooks("AutoLootMailItem", 1)
  invoice, mailMoney = nil, 250
  wow.callHooks("TakeInboxMoney", 2)
  pay(250)
  pay(100)
  local r = rose(b)
  t.eq(r.goldFromAuctions, 100, "the sale")
  t.eq(r.goldFromMail, 250, "the other mail")
  b = snapshot()
  invoice, mailMoney = "seller", 40
  wow.callHooks("TakeInboxMoney", 1)
  invoice, mailMoney = nil, 60
  wow.callHooks("TakeInboxMoney", 2)
  pay(100) -- both in one change
  r = rose(b)
  t.eq(r.goldFromAuctions, 40, "the sale's part")
  t.eq(r.goldFromMail, 60, "the mail's part")
  b = snapshot()
  mailMoney = 500
  wow.callHooks("TakeInboxMoney", 1)
  pay(33) -- loot in between
  onlyCause(b, nil, 33)
  invoice, mailMoney = nil, nil
  at(10)
end)

t.test("looted gold after a mailbox visit is never gold from mail", function()
  window(true, "MAIL") -- MAIL_CLOSED may never come
  at(60)
  local b = snapshot()
  pay(45)
  onlyCause(b, nil, 45)
end)

t.test("repair all with a known cost: a purchase in between isn't the repair", function()
  window(true, "MERCHANT")
  repairCost = 4000
  wow.callHooks("RepairAllItems", false)
  local b = snapshot()
  pay(-100)
  onlyCause(b, "goldAtVendors", -100)
  b = snapshot()
  pay(-4000)
  onlyCause(b, "goldOnRepairs", -4000)
  repairCost = nil
  window(false, "MERCHANT")
  at(5)
end)

t.test("a mail mark runs out", function()
  invoice = "seller"
  wow.callHooks("TakeInboxMoney", 1)
  invoice = nil
  at(6)
  local b = snapshot()
  pay(600) -- too late: no cause
  onlyCause(b, nil, 600)
end)

t.test("a catch-up at a loading screen has no cause, even next to a window", function()
  window(true, "MERCHANT")
  local b = snapshot()
  game.money = game.money - 400 -- money moved without PLAYER_MONEY
  wow.fire("PLAYER_ENTERING_WORLD", false, false)
  onlyCause(b, nil, -400)
  window(false, "MERCHANT")
  at(5)
end)

t.test("trades: the window's amounts, only when the trade completes", function()
  local b = snapshot()
  wow.fire("TRADE_SHOW")
  tradeGive, tradeGet = 5000, 0
  wow.fire("TRADE_MONEY_CHANGED")
  tradeGive, tradeGet = 3000, 1200 -- changed their minds
  wow.fire("TRADE_MONEY_CHANGED")
  wow.fire("TRADE_ACCEPT_UPDATE", 1, 0)
  wow.fire("TRADE_ACCEPT_UPDATE", 1, 1)
  tradeGive, tradeGet = 0, 0 -- the window empties as the trade completes
  wow.fire("TRADE_ACCEPT_UPDATE", 0, 0)
  wow.fire("TRADE_MONEY_CHANGED")
  wow.fire("UI_INFO_MESSAGE", 1, ERR_TRADE_COMPLETE)
  wow.fire("TRADE_CLOSED")
  local r = rose(b)
  t.eq(r.goldTradedAway, 3000, "given")
  t.eq(r.goldFromTrades, 1200, "received")
  b = snapshot()
  pay(-3000) -- the money itself moves: never counted again
  pay(1200)
  local r2 = rose(b)
  t.eq(r2.goldTradedAway, nil, "not from the difference")
  t.eq(r2.goldFromTrades, nil, "not from the difference")
  t.eq(r2.goldAtVendors, nil, "no vendor")
end)

t.test("a trade that fails after both accepted counts what was accepted last", function()
  local b = snapshot()
  wow.fire("TRADE_SHOW")
  tradeGive, tradeGet = 3000, 0
  wow.fire("TRADE_ACCEPT_UPDATE", 1, 1)
  wow.fire("TRADE_ACCEPT_UPDATE", 0, 0) -- bags full, say: the window stays open
  tradeGive = 700
  wow.fire("TRADE_MONEY_CHANGED")
  wow.fire("TRADE_ACCEPT_UPDATE", 1, 1)
  tradeGive = 0
  wow.fire("TRADE_CLOSED")
  wow.fire("UI_INFO_MESSAGE", 1, ERR_TRADE_COMPLETE)
  t.eq(rose(b).goldTradedAway, 700, "the second amount")
end)
t.test("a cancelled trade adds nothing", function()
  local b = snapshot()
  wow.fire("TRADE_SHOW")
  tradeGive, tradeGet = 9000, 9000
  wow.fire("TRADE_MONEY_CHANGED")
  wow.fire("TRADE_CLOSED")
  C_Timer.RunPending()
  tradeGive, tradeGet = 0, 0
  local r = rose(b)
  t.eq(r.goldTradedAway, nil, "nothing given")
  t.eq(r.goldFromTrades, nil, "nothing received")
end)

t.test("unreadable trade amounts add nothing", function()
  local b = snapshot()
  wow.fire("TRADE_SHOW")
  local secret = 1234
  issecretvalue = function(v)
    return v == secret
  end
  tradeGive, tradeGet = secret, 5
  wow.fire("TRADE_MONEY_CHANGED")
  wow.fire("UI_INFO_MESSAGE", 1, ERR_TRADE_COMPLETE)
  issecretvalue = nil
  tradeGive, tradeGet = 0, 0
  t.eq(rose(b).goldTradedAway, nil, "hidden")
  wow.fire("TRADE_CLOSED")
end)

t.test("the causes never add up to more than gold earned and spent", function()
  local spent = stat("goldOnRepairs") + stat("goldAtVendors") + stat("goldOnTraining") + stat("goldAtAuction")
  local earned = stat("goldFromAuctions") + stat("goldFromMail")
  t.eq(spent <= stat("moneySpent"), true, "spending causes")
  t.eq(earned <= stat("moneyEarned"), true, "income causes")
end)

t.test("a trade completed without a both-accepted event keeps the accepted amounts", function()
  local b = snapshot()
  wow.fire("TRADE_SHOW")
  tradeGive, tradeGet = 400, 50
  wow.fire("TRADE_ACCEPT_UPDATE", 1, 0)
  tradeGive, tradeGet = 0, 0 -- the other side accepts: the trade is done and the window empties
  wow.fire("TRADE_ACCEPT_UPDATE", 0, 0)
  wow.fire("TRADE_CLOSED")
  wow.fire("UI_INFO_MESSAGE", 1, ERR_TRADE_COMPLETE)
  t.eq(rose(b).goldTradedAway, 400, "given")
  t.eq(rose(b).goldFromTrades, 50, "received")
end)

t.test("a both-accepted event with the window already empty keeps the accepted amounts", function()
  local b = snapshot()
  wow.fire("TRADE_SHOW")
  tradeGive, tradeGet = 400, 0
  wow.fire("TRADE_ACCEPT_UPDATE", 1, 0)
  tradeGive = 0
  wow.fire("TRADE_ACCEPT_UPDATE", 1, 1)
  wow.fire("TRADE_CLOSED")
  wow.fire("UI_INFO_MESSAGE", 1, ERR_TRADE_COMPLETE)
  t.eq(rose(b).goldTradedAway, 400, "given")
end)

t.test("gold taken back after an acceptance isn't counted", function()
  local b = snapshot()
  wow.fire("TRADE_SHOW")
  tradeGive, tradeGet = 400, 0
  wow.fire("TRADE_ACCEPT_UPDATE", 0, 1)
  tradeGive = 0
  wow.fire("TRADE_MONEY_CHANGED")
  wow.fire("TRADE_ACCEPT_UPDATE", 0, 0)
  wow.fire("TRADE_ACCEPT_UPDATE", 1, 0)
  wow.fire("TRADE_CLOSED")
  wow.fire("UI_INFO_MESSAGE", 1, ERR_TRADE_COMPLETE)
  t.eq(rose(b).goldTradedAway or 0, 0, "nothing given")
end)

t.test("only the other side's acceptance was seen: the accepted amounts are kept", function()
  local b = snapshot()
  wow.fire("TRADE_SHOW")
  tradeGive, tradeGet = 0, 250
  wow.fire("TRADE_ACCEPT_UPDATE", 0, 1)
  tradeGet = 0 -- you accept: the trade is done and the window empties
  wow.fire("TRADE_MONEY_CHANGED")
  wow.fire("TRADE_CLOSED")
  wow.fire("UI_INFO_MESSAGE", 1, ERR_TRADE_COMPLETE)
  t.eq(rose(b).goldFromTrades, 250, "received")
end)

t.done()
