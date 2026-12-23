-- Core/WhatsNewText.lua
-- Written by tools/make_whatsnew.py from NEWS.md. Never edit it by hand:
-- change NEWS.md and run the tool. UI/WhatsNew.lua shows it.

local _, ns = ...

ns.WHATS_NEW = {
    { version = "1.82.0", lines = {
        "Gear for Alts: Gear Blackthornes Butler is keeping until an alt is close to its level stays out of the Sell list, List All and List Next.",
        "Common Gear: With Butler's new Sell Common Gear Drops on, white gear Butler will sell to a vendor stays out of them too.",
    } },
    { version = "1.81.0", lines = {
        "Keep on This Character: On the Sell list, what the character has in the bank counts toward the number, so fewer copies are held back. Keep Counts the Bank on the Queue page in Settings starts on. Turn it off to keep the whole number in your bags.",
    } },
    { version = "1.80.0", lines = {
        "Trades count as sales: Items you sell to another player in the trade window count in Profit by method. The Sales tab has a new Trades page. Trades with an odd price wait there for you to pick Count as Sale or Leave Out. Count Fair Trades for Me starts on.",
        "Take Materials: A button over the bank takes out what your queued crafts still need. With Blackthornes Butler on, its own bank button does this.",
        "Almost There: When there is room, My Crafts also lists crafts that lose only a little. Pick one to see what its costliest material must cost for it to pay.",
        "Speed: Tradeskills does less work at login. Each tab is built the first time you open it, and only your own language is loaded.",
        "Prefer TSM Prices: It uses TSM's price once your own scan is an hour old.",
    } },
}
