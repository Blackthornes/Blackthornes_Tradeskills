-- Core/WhatsNewText.lua
-- Written by tools/make_whatsnew.py from NEWS.md. Never edit it by hand:
-- change NEWS.md and run the tool. UI/WhatsNew.lua shows it.

local _, ns = ...

ns.WHATS_NEW = {
    { version = "1.90.0", lines = {
        "Cooldowns: The Characters tab has a Cooldowns page. It lists the craft cooldowns of all your characters and the time left on each. Ready ones come first.",
        "Dedicated Study: This perk is on the Cooldowns page too, for each character who has it. Chat tells you when it is ready.",
        "Crafting Tools: When your queue's materials come out of the bank, the tools those crafts need come too, like a Blacksmith Hammer or a runed rod. A tool stays in the bank when you already have one that does the job.",
    } },
    { version = "1.89.0", lines = {
        "Disenchant Value: This line on item tooltips is purple.",
    } },
    { version = "1.88.0", lines = {
        "Count Master Chef: A new switch for cooks. Turn it off and prices and profit leave out the extra food the Master Chef perk gives. It starts on. It's in Settings, on the Pricing page.",
    } },
}
