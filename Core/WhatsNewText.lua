-- Core/WhatsNewText.lua
-- Written by tools/make_whatsnew.py from NEWS.md. Never edit it by hand:
-- change NEWS.md and run the tool. UI/WhatsNew.lua shows it.

local _, ns = ...

ns.WHATS_NEW = {
    { version = "1.79.0", lines = {
        "Glass is the new default look: smoked glass with a thin gold rim. If you already had a look, a card asks once if you want to try it. You can switch any time with Window Style in Settings.",
        "In the glass look, money shows as coin pictures.",
    } },
    { version = "1.78.0", lines = {
        "On Profit's My Crafts, a bar under the list slides the columns sideways when they don't all fit. Shift and the mouse wheel move it too.",
    } },
    { version = "1.77.0", lines = {
        "On the auction house drawer's Sell, Buy and Lists rows, click an item's icon to open its Price History.",
    } },
}
