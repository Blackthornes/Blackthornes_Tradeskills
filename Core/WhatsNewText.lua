-- Core/WhatsNewText.lua
-- Written by tools/make_whatsnew.py from NEWS.md. Never edit it by hand:
-- change NEWS.md and run the tool. UI/WhatsNew.lua shows it.

local _, ns = ...

ns.WHATS_NEW = {
    { version = "1.83.0", lines = {
        "The window for reaching your gold goal has an off switch. It is Goal Reached Window, on the Panels page in Settings.",
        "Disenchants on Screen, on the Chat page, turns off the notes that show when you disenchant.",
        "Buy Button at Vendors and Take Materials Button, on the Mail & Vendors page, hide those two buttons.",
        "All four are on to start.",
    } },
    { version = "1.82.0", lines = {
        "Gear for Alts: Gear Blackthornes Butler is keeping until an alt is close to its level stays out of the Sell list, List All and List Next.",
        "Common Gear: With Butler's new Sell Common Gear Drops on, white gear Butler will sell to a vendor stays out of them too.",
    } },
    { version = "1.81.0", lines = {
        "Keep on This Character: On the Sell list, what the character has in the bank counts toward the number, so fewer copies are held back. Keep Counts the Bank on the Queue page in Settings starts on. Turn it off to keep the whole number in your bags.",
    } },
}
