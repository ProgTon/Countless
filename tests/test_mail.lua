-- Mail sent (Mail.lua) and durability lost (Durability.lua). Run from the repo root:
--   lua5.1 tests/test_mail.lua
local wow = dofile("../wow-addon-kit/testing/wowstub.lua")
local t = wow.runner()
local game = dofile("tests/support/game.lua")

-- The send form and the equipped items.
local form = { money = 0, cod = 0, price = 0, items = 0 }
function SendMail() end
function GetSendMailMoney() return form.money end
function GetSendMailCOD() return form.cod end
function GetSendMailPrice() return form.price end
_G.ATTACHMENTS_MAX_SEND = 12
function HasSendMailItem(slot) return slot <= form.items end
local gear = {} -- [slot] = { id, durability }
function GetInventoryItemID(_, slot) return gear[slot] and gear[slot].id end
function GetInventoryItemDurability(slot) return gear[slot] and gear[slot].durability end

game.money = 1000000
wow.clock = 1000
local ns = wow.loadAddon("Countless")
wow.fire("ADDON_LOADED", "Countless")
wow.fire("PLAYER_LOGIN")
wow.fire("PLAYER_ENTERING_WORLD", true, false)

local function stat(id) return ns.char.stats[id] or 0 end
local function pay(copper)
  game.money = game.money + copper
  wow.fire("PLAYER_MONEY")
end
local function at(seconds) wow.clock = wow.clock + seconds end
local function send(to, f)
  form = { money = f.money or 0, cod = f.cod or 0, price = f.price or 30, items = f.items or 0 }
  wow.callHooks("SendMail", to, "subject", "body")
  form = { money = 0, cod = 0, price = 0, items = 0 } -- the game empties the form
end
local function recipients() return ns.char.stats.mailRecipients or {} end

t.test("new metrics get since/sinceTime and sit in their sections", function()
  for _, id in ipairs({ "mailsSent", "mailRecipients", "goldMailed", "codMails", "mailItems" }) do
    t.eq(ns.char.since[id] ~= nil and ns.char.sinceTime[id] ~= nil, true, id)
    t.eq(ns.METRIC_BY_ID[id].section, id == "goldMailed" and "Trades and mail" or "Mail", id)
  end
  for _, id in ipairs({ "durabilityLost", "itemsBroken" }) do
    t.eq(ns.char.since[id] ~= nil, true, id)
    t.eq(ns.METRIC_BY_ID[id].section, "Gear", id)
  end
end)

t.test("a mail counts once, on the success event; the money loss that follows isn't counted again", function()
  send("Friend", { money = 500, items = 2 })
  t.eq(stat("mailsSent"), 0, "not yet")
  wow.fire("MAIL_SEND_SUCCESS")
  t.eq(stat("mailsSent"), 1, "counted")
  t.eq(stat("goldMailed"), 500, "gold")
  t.eq(stat("mailItems"), 2, "items")
  t.eq(stat("codMails"), 0, "not COD")
  pay(-530)
  t.eq(stat("mailsSent"), 1, "the money didn't count it again")
  t.eq(stat("goldAtVendors"), 0, "and isn't a vendor's")
  wow.fire("MAIL_SEND_SUCCESS")
  t.eq(stat("mailsSent"), 1, "a stray success counts nothing")
  at(10)
end)

t.test("the loss of money alone counts it (the success event may never come)", function()
  local before = stat("mailsSent")
  send("Friend", { money = 200 })
  pay(-230)
  t.eq(stat("mailsSent"), before + 1, "counted by the money")
  t.eq(stat("goldMailed"), 700, "gold")
  wow.fire("MAIL_SEND_SUCCESS")
  t.eq(stat("mailsSent"), before + 1, "success afterwards: still once")
  at(10)
end)

t.test("cash on delivery: only postage leaves, and it's counted as COD without gold mailed", function()
  local gold, cod = stat("goldMailed"), stat("codMails")
  send("Buyer", { cod = 9000, items = 1 })
  pay(-30)
  t.eq(stat("codMails"), cod + 1, "COD")
  t.eq(stat("goldMailed"), gold, "no gold sent")
  at(10)
end)

t.test("failed: not counted; two mails in a row are two", function()
  local before = stat("mailsSent")
  send("Friend", { money = 100 })
  wow.fire("MAIL_FAILED")
  wow.fire("MAIL_SEND_SUCCESS")
  t.eq(stat("mailsSent"), before, "dropped")
  at(10)
  send("A", { money = 100 })
  send("B", { money = 100 })
  wow.fire("MAIL_SEND_SUCCESS")
  wow.fire("MAIL_SEND_SUCCESS")
  t.eq(stat("mailsSent"), before + 2, "both")
  pay(-130)
  pay(-130)
  t.eq(stat("mailsSent"), before + 2, "their money doesn't add more")
  t.eq(stat("goldAtVendors"), 0, "not vendors'")
  at(10)
end)

t.test("a vendor window closed a second ago: the mail's loss is still the mail's", function()
  wow.fire("MERCHANT_SHOW")
  wow.fire("MERCHANT_CLOSED")
  local before = stat("mailsSent")
  send("Friend", { money = 70 })
  pay(-100)
  t.eq(stat("mailsSent"), before + 1, "counted")
  t.eq(stat("goldAtVendors"), 0, "not a vendor")
  at(10)
  wow.fire("MERCHANT_SHOW")
  pay(-100)
  t.eq(stat("goldAtVendors"), 100, "an ordinary loss at a vendor still is")
  wow.fire("MERCHANT_CLOSED")
  at(10)
end)

t.test("the form may be empty when the hook runs: the last MAIL_SEND_INFO_UPDATE is used", function()
  local before, gold = stat("mailsSent"), stat("goldMailed")
  form = { money = 40, cod = 0, price = 30, items = 1 }
  wow.fire("MAIL_SEND_INFO_UPDATE")
  form = { money = 0, cod = 0, price = 0, items = 0 }
  wow.callHooks("SendMail", "Late", "s", "b")
  wow.fire("MAIL_SEND_SUCCESS")
  t.eq(stat("mailsSent"), before + 1, "counted")
  t.eq(stat("goldMailed"), gold + 40, "with the remembered gold")
  at(10)
end)

t.test("a mail that settles nothing within 5 seconds is forgotten", function()
  local before = stat("mailsSent")
  send("Ghost", { money = 10 })
  at(6)
  wow.fire("MAIL_SEND_SUCCESS")
  pay(-40)
  t.eq(stat("mailsSent"), before, "too late")
end)

t.test("recipients: 'You > Name' per mail, capped at 200 different, secret names skipped", function()
  at(10)
  local key = ns.char.name .. " > Friend"
  t.eq(recipients()[key] ~= nil, true, "Friend is there")
  t.eq(recipients()[key] >= 2, true, "counted per mail")
  for i = 1, 205 do
    send("Name" .. i, {})
    wow.fire("MAIL_SEND_SUCCESS")
  end
  local n = 0
  for _ in pairs(recipients()) do n = n + 1 end
  t.eq(n, 200, "capped")
  local SECRET = {}
  issecretvalue = function(v) return v == SECRET end
  local mails = stat("mailsSent")
  send(SECRET, {})
  wow.fire("MAIL_SEND_SUCCESS")
  issecretvalue = nil
  t.eq(stat("mailsSent"), mails + 1, "the mail counts")
  n = 0
  for _ in pairs(recipients()) do n = n + 1 end
  t.eq(n, 200, "without a name nothing is added")
end)

t.test("a mistyped name that never fails: the loss goes to the newest mail with that amount", function()
  local before = stat("mailsSent")
  send("Frend", { money = 60 })
  send("Friend", { money = 60 })
  pay(-90)
  t.eq(stat("mailsSent"), before + 1, "one")
  t.eq(recipients()[ns.char.name .. " > Frend"], nil, "the mistyped name isn't credited")
  at(10)
end)

t.test("postage for an empty form doesn't hide the remembered form; MAIL_SHOW forgets it", function()
  local items = stat("mailItems")
  form = { money = 0, cod = 0, price = 30, items = 2 }
  wow.fire("MAIL_SEND_INFO_UPDATE")
  form = { money = 0, cod = 0, price = 30, items = 0 } -- emptied, postage still shown
  wow.callHooks("SendMail", "Late2", "s", "b")
  wow.fire("MAIL_SEND_SUCCESS")
  t.eq(stat("mailItems"), items + 2, "the remembered items")
  form = { money = 0, cod = 0, price = 30, items = 1 }
  wow.fire("MAIL_SEND_INFO_UPDATE")
  wow.fire("MAIL_SHOW")
  form = { money = 0, cod = 0, price = 30, items = 0 }
  wow.callHooks("SendMail", "TextOnly", "s", "b")
  wow.fire("MAIL_SEND_SUCCESS")
  t.eq(stat("mailItems"), items + 2, "an old form doesn't leak into a text mail")
  at(10)
end)

t.test("recipients typed in another case are one row", function()
  send("friend", {})
  wow.fire("MAIL_SEND_SUCCESS")
  send("FRIEND", {})
  wow.fire("MAIL_SEND_SUCCESS")
  local n = 0
  for key in pairs(recipients()) do
    if key:lower() == (ns.char.name .. " > friend"):lower() then n = n + 1 end
  end
  t.eq(n, 1, "one row")
  CountlessDB.chars["Player-9-0000000F"] = { name = "Alt Name", realm = "R", stats = {}, since = {}, sinceTime = {} }
  t.eq(ns.MailRecipientName("Me > alt name"), "Me > alt name (yours)", "own, any case")
  CountlessDB.chars["Player-9-0000000F"] = nil
  at(10)
end)

t.test("own characters are marked when shown", function()
  CountlessDB.chars["Player-9-0000000F"] = { name = "Alt Name", realm = "R", stats = {}, since = {}, sinceTime = {} }
  t.eq(ns.MailRecipientName("Me > Alt Name"), "Me > Alt Name (yours)", "own")
  t.eq(ns.MailRecipientName("Me > Alt Name-Realm"), "Me > Alt Name-Realm (yours)", "with a realm too")
  t.eq(ns.MailRecipientName("Me > Stranger"), "Me > Stranger", "others")
  CountlessDB.chars["Player-9-0000000F"] = nil
end)

-- Durability ----------------------------------------------------------------------

local function look()
  wow.fire("UPDATE_INVENTORY_DURABILITY")
  wow.fire("UPDATE_INVENTORY_DURABILITY") -- many events, one look
  C_Timer.RunPending()
end

t.test("the first look only remembers", function()
  gear = { [1] = { id = 100, durability = 80 }, [5] = { id = 200, durability = 50 } }
  look()
  t.eq(stat("durabilityLost"), 0, "nothing lost yet")
end)

t.test("points lost are counted, repairs and swapped items are not", function()
  gear[1].durability = 70
  gear[5].durability = 45
  look()
  t.eq(stat("durabilityLost"), 15, "10 + 5")
  gear[1].durability = 100 -- repaired
  look()
  t.eq(stat("durabilityLost"), 15, "going up counts nothing")
  gear[1] = { id = 101, durability = 10 } -- another item in the slot
  look()
  t.eq(stat("durabilityLost"), 15, "a swap counts nothing")
  gear[1].durability = 4
  look()
  t.eq(stat("durabilityLost"), 21, "the new item counts from now")
end)

t.test("an item that reaches 0 is broken, once", function()
  gear[5].durability = 0
  look()
  t.eq(stat("itemsBroken"), 1, "broken")
  t.eq(stat("durabilityLost"), 66, "its last 45 points")
  look()
  t.eq(stat("itemsBroken"), 1, "still one")
end)

t.test("empty slots, items without durability and hidden values are ignored", function()
  gear[5] = nil
  gear[7] = { id = 300 } -- no durability
  look()
  local SECRET = {}
  issecretvalue = function(v) return v == SECRET end
  gear[1] = { id = 101, durability = SECRET }
  look()
  issecretvalue = nil
  gear[1] = { id = 101, durability = 2 }
  look()
  t.eq(stat("itemsBroken"), 1, "unchanged")
  t.eq(stat("durabilityLost"), 68, "the loss behind the hidden value is counted afterwards")
end)

t.test("a login or gear change schedules a look, so a missed event doesn't lose the first loss", function()
  ns.ForgetDurability()
  gear = { [3] = { id = 400, durability = 30 } }
  wow.fire("PLAYER_ENTERING_WORLD", false, true) -- reload: the first look only remembers
  C_Timer.RunPending()
  gear[3].durability = 25
  wow.fire("PLAYER_EQUIPMENT_CHANGED", 3, false)
  C_Timer.RunPending()
  t.eq(stat("durabilityLost"), 73, "counted without UPDATE_INVENTORY_DURABILITY")
end)

t.test("a recipient that starts with a hyphen shows as saved, without an error", function()
  t.eq(ns.MailRecipientName("Prixzy > -x"), "Prixzy > -x", "as saved")
end)

t.test("a mail to a stranger waits for the confirm dialog, however long it's open", function()
  local before = stat("mailsSent")
  wow.fire("SECURE_TRANSFER_CONFIRM_SEND_MAIL") -- fires inside SendMail, so before its hook
  send("Stranger", { money = 900 })
  at(30)
  pay(-930)
  t.eq(stat("mailsSent"), before + 1, "event before the hook")
  at(200)
  send("Stranger", { money = 800 })
  wow.fire("SECURE_TRANSFER_CONFIRM_SEND_MAIL")
  at(30)
  pay(-830)
  t.eq(stat("mailsSent"), before + 2, "event after the hook")
  at(200)
  send("Stranger", { money = 750 })
  at(1)
  wow.fire("SECURE_TRANSFER_CONFIRM_SEND_MAIL")
  at(30)
  pay(-780)
  t.eq(stat("mailsSent"), before + 3, "event a moment later")
  at(200)
  send("Friend", { money = 700 })
  at(30)
  pay(-730)
  t.eq(stat("mailsSent"), before + 3, "without a dialog the wait stays short")
  at(200)
end)

t.test("a failure after a cancelled confirm dialog belongs to the newest mail", function()
  local before = stat("mailsSent")
  send("Stranger", { money = 600 })
  wow.fire("SECURE_TRANSFER_CONFIRM_SEND_MAIL") -- cancelled: no event known for that
  at(20)
  send("Mistyped", { money = 650 })
  wow.fire("MAIL_FAILED")
  pay(-680) -- bought something for the same amount
  t.eq(stat("mailsSent"), before, "none")
  at(200)
end)

t.test("a mail that failed without an event isn't counted by the next one's success", function()
  local before = stat("mailsSent")
  send("Mistyped", { money = 100 })
  at(2)
  send("Friend", { money = 100 })
  wow.fire("MAIL_SEND_SUCCESS")
  pay(-130)
  t.eq(stat("mailsSent"), before + 1, "one")
  t.eq(recipients()["Prixzy Ashveil > Mistyped"], nil, "not to the mistyped name")
  at(10)
end)

t.test("a cancelled confirm dialog: a purchase of the same amount isn't that mail", function()
  local before, vendors = stat("mailsSent"), stat("goldAtVendors")
  send("Stranger", { items = 1 })
  wow.fire("SECURE_TRANSFER_CONFIRM_SEND_MAIL")
  at(40)
  wow.fire("MERCHANT_SHOW")
  pay(-30)
  t.eq(stat("mailsSent"), before, "no mail")
  t.eq(stat("goldAtVendors"), vendors + 30, "the vendor's")
  wow.fire("MERCHANT_CLOSED")
  at(10)
  send("Stranger", { items = 1 })
  wow.fire("SECURE_TRANSFER_CONFIRM_SEND_MAIL")
  at(10)
  send("Friend", { items = 1 })
  pay(-30)
  at(20)
  pay(-30) -- something else
  t.eq(stat("mailsSent"), before + 1, "only the one to the friend")
  at(200)
end)

t.test("a mail on its way isn't dropped when the next one needs confirming", function()
  local before = stat("mailsSent")
  send("Friend", { money = 5 })
  at(1)
  wow.fire("SECURE_TRANSFER_CONFIRM_SEND_MAIL") -- the next mail's, before its hook
  send("Stranger", { money = 9 })
  pay(-35)
  at(30)
  pay(-39)
  t.eq(stat("mailsSent"), before + 2, "both")
  at(200)
end)

t.done()
