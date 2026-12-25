-- The status line and progress bar on the auction house bar.
--
-- Asked 2026-09-27: a progress bar that shows a scan is running.
-- The bar reads Scanner:GetScanStatus a few times
-- a second, so what it shows has to come from the scanner's real state at
-- every step: waiting its turn, asking for the quick scan, each page of a
-- sweep, and nothing once the scan is over. A finished scan hands the UI its
-- count so the bar can celebrate it; a cancelled one hands it nothing.

local rig = dofile(lfs_cwd .. "/tools/rig_scan.lua")
local ns, sendNext, ui, Scanner, addPage = rig.ns, rig.sendNext, rig.ui, rig.Scanner, rig.addPage
ns.Print, ns.PrintRaw, ns.Debug = function() end, function() end, function() end
ns.UI = {
    SetScanProgress = function(_, f) ui.progress = f end,
    OnScanComplete = function(_, result)
        ui.completes = ui.completes + 1 ui.progress = nil ui.result = result
    end,
}

local check = Suite.Check

print("\nscan status on the auction house bar")

check("no status while nothing is scanning", Scanner:GetScanStatus() == nil)

Scanner:StartBrowseScan()
local s = Scanner:GetScanStatus()
check("a sweep waiting its turn says so", s and s.text:find("Waiting") and s.fraction == nil)

sendNext()
s = Scanner:GetScanStatus()
check("the first page is being asked for", s and s.text == "Scanning page 1" and s.fraction == 0)

for page = 1, 3 do
    addPage(page)
    Scanner:OnBrowseResults()
    sendNext()
end
s = Scanner:GetScanStatus()
check("after three pages it names the real count", s and s.text == "Scanning page 4 (3 read)")
check("and the bar has moved", s.fraction > 0 and s.fraction < 1)

addPage(4)
rig.full = true
Scanner:OnBrowseResults()
check("a finished sweep leaves no status", Scanner:GetScanStatus() == nil)
check("and hands the UI how many prices it recorded", ui.result and ui.result.items == 200)

-- The quick scan: queued, then sent and waiting for the server to answer.
rig.queue, ui.result = {}, nil
ns.db.lastReplicateRequest = nil
Scanner:StartFullScan()
s = Scanner:GetScanStatus()
check("a queued quick scan is waiting to start", s and s.text:find("Waiting") and s.fraction == nil)

sendNext()
s = Scanner:GetScanStatus()
check("a sent quick scan is asking, with nothing to measure yet",
    s and s.text:find("quick scan") and s.fraction == nil)

-- Reading the snapshot reports the worker's own progress.
Scanner.isReading = true
Scanner.worker = { IsRunning = function() return true end, GetProgress = function() return 0.42 end }
s = Scanner:GetScanStatus()
check("reading the quick scan shows the real share read",
    s and s.fraction == 0.42 and s.text == "Reading listings 42%")

-- Cancelling passes no result, so there is nothing to celebrate.
Scanner.worker = nil
Scanner.isReading = false
ui.result = "untouched"
Scanner:CancelScan()
check("a cancelled scan leaves no status", Scanner:GetScanStatus() == nil)
check("and gives the UI no result to celebrate", ui.result == nil)
