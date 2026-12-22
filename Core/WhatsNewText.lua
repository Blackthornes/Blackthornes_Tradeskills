-- Core/WhatsNewText.lua
-- Written by tools/make_whatsnew.py from NEWS.md. Never edit it by hand:
-- change NEWS.md and run the tool. UI/WhatsNew.lua shows it.

local _, ns = ...

ns.WHATS_NEW = {
    { version = "1.81.0", lines = {
        "Keep on This Character: What the character has in the bank counts toward the number, so fewer copies stay in your bags. The Sell list follows this too. Keep Counts the Bank on the Queue page in Settings starts on. Turn it off to keep the whole number in your bags.",
    } },
    { version = "1.80.0", lines = {
        "Trades count as sales: Items you sell to another player in the trade window count in Profit by method. The Sales tab has a new Trades page. Trades with an odd price wait there for you to pick Count as Sale or Leave Out. Count Fair Trades for Me starts on.",
        "Take Materials: A button over the bank takes out what your queued crafts still need. With Blackthornes Butler on, its own bank button does this.",
        "Almost There: When there is room, My Crafts also lists crafts that lose only a little. Pick one to see what its costliest material must cost for it to pay.",
        "Speed: Tradeskills does less work at login. Each tab is built the first time you open it, and only your own language is loaded.",
        "Prefer TSM Prices: It uses TSM's price once your own scan is an hour old.",
    } },
    { version = "1.79.0", lines = {
        "Glass is the new default look: smoked glass with a thin gold rim. If you already had a look, a card asks once if you want to try it. You can switch any time with Window Style in Settings.",
        "In the glass look, money shows as coin pictures.",
    } },
}
