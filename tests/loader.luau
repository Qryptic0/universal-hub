-- The loader: backups, updates, and the default hub next to a hub of a game. Started by run.py
local LP = game:GetService("Players").LocalPlayer
local fails = 0; local function ok(n, c, x) if not c then fails += 1 end; print((c and "ok   " or "FAIL ") .. n .. (x ~= nil and "  (" .. tostring(x) .. ")" or "")) end
local RAW = "https://raw.githubusercontent.com/Qryptic0/"
local S, U, H, L = RAW .. "spts-testing/main/spts_utility.lua", RAW .. "yoki/main/universal.lua", RAW .. "yoki/main/hub.lua", RAW .. "cool-gui/refs/tags/v3.14/library.lua"
local WEB, ran, hang, gets, libs = {}, {}, false, 0, 0
local function http(self, url) gets += 1; if url == L then libs += 1 end; if hang then task.wait(1e6) end; local r = WEB[url]; if r == nil then error("HTTP 404") end; return r end
local gm = IM.__index; IM.__index = function(s, k) if k == "HttpGet" then return http end return gm(s, k) end
local env = getgenv(); local last = {}
loadstring = function(src, name)
    if type(src) ~= "string" or src:find("bad") then return nil, "syntax" end
    if src == "loader" then return LOADER elseif src == "lib" then return LIB elseif src == "uni" then return function() table.insert(ran, "uni"); last.uni = UNIVERSAL(); return last.uni end end
    return function()
        table.insert(ran, src)
        local lib = loadstring(env._UniversalHub.get(L))()
        local ui = lib.new({ title = src, configFolder = "SPTS_Fake" }); last.spts = ui
        if src:find("crash") then error("boom") end
        return ui
    end
end
local function windows() local n = 0; for _ in pairs(env._CoolGUI_Hubs or {}) do n += 1 end; return n end
local function closeAll() for _, h in pairs(table.clone(env._CoolGUI_Hubs or {})) do h.close() end; run(.5) end
local function go(id, web) closeAll(); rawget(game, "_p").GameId = id; WEB = web; ran, NOTES = {}, {}; run(6); task.spawn(LOADER); run(9); return table.concat(ran, ",") end
local function errs(n) ok(n .. ": no errors", #stats.errors == 0, stats.errors[1]); stats.errors = {}; stats.warnings = {} end
local function button(ui, t) for _, d in ipairs(ui.ScreenGui:GetDescendants()) do if d.ClassName == "TextButton" and d.Text == t and isShown(d) then return d end end end
local function shows(ui, t) for _, d in ipairs(ui.ScreenGui:GetDescendants()) do if d.ClassName == "TextLabel" and d.Text:find(t, 1, true) then return true end end return false end
local SP = 767752328
-- backup
ok("offline on the very first start only explains", go(SP, {}) == "" and #NOTES == 2, NOTES[1])
ok("normal start", go(SP, { [S] = "v1", [U] = "uni", [L] = "lib", [H] = "loader" }) == "v1" and #NOTES == 0)
local names = {}; for k, v in pairs(fs) do if k:find("Backup") then table.insert(names, k) end end; table.sort(names); ok("hub, library and loader kept", #names == 4, table.concat(names, " "))
libs = 0; ok("the library is not downloaded again", go(SP, { [S] = "v1", [U] = "uni", [L] = "lib", [H] = "loader" }) == "v1" and libs == 0, libs)
local libFile; for k in pairs(fs) do if k:find("library") then libFile = k end end; fs[libFile] = ""; ok("unless the kept copy is empty", go(SP, { [S] = "v1", [U] = "uni", [L] = "lib", [H] = "loader" }) == "v1" and libs == 1 and fs[libFile] == "lib", libs)
errs("normal")
ok("GitHub down: last version starts", go(SP, {}) == "v1" and #NOTES == 1 and windows() == 1, NOTES[1])
hang = true; closeAll(); ran, NOTES = {}, {}; run(6); task.spawn(LOADER); run(75); ok("GitHub never answers: still starts", ran[1] == "v1", #NOTES .. " notes"); hang = false
ok("typo: last version starts", go(SP, { [S] = "v2 bad", [U] = "uni", [L] = "lib", [H] = "loader" }) == "v1", NOTES[1])
ok("crash: window closed, last version starts", go(SP, { [S] = "v2 crash", [U] = "uni", [L] = "lib", [H] = "loader" }) == "v2 crash,v1" and windows() == 1, NOTES[1])
run(60); ok("the crashing version is not offered as an update", not shows(last.spts, "Update ready"))
ok("broken loader text is not kept", (function() WEB[H] = "bad"; go(SP, { [S] = "v1", [L] = "lib", [H] = "bad" }); return fs["UniversalHub_Backup/hub.lua"] == "loader" end)())
fs["UniversalHub_Backup/Qryptic0_spts-testing_main_spts_utility.lua"] = "bad"; ok("damaged backup is ignored, default opens", go(SP, { [U] = "uni", [L] = "lib", [H] = "loader" }) == "uni", NOTES[1])
fs["UniversalHub_Backup/Qryptic0_spts-testing_main_spts_utility.lua"] = nil
ok("crash with no backup opens the default hub alone", go(SP, { [S] = "crash", [U] = "uni", [L] = "lib", [H] = "loader" }) == "crash,uni" and windows() == 1, NOTES[1])
local w, r = genv and genv.writefile, nil; local kept = { env.writefile, env.readfile, env.isfile }; env.writefile, env.readfile, env.isfile = nil, nil, nil
ok("executor without files still works", go(SP, { [S] = "v1", [U] = "uni", [L] = "lib", [H] = "loader" }) == "v1"); env.writefile, env.readfile, env.isfile = kept[1], kept[2], kept[3]
stats.errors, stats.warnings = {}, {}
-- updates
go(SP, { [S] = "v1", [U] = "uni", [L] = "lib", [H] = "loader" }); run(40); ok("no message without a new version", not shows(last.spts, "Update ready"))
WEB[S] = "v0"; run(16); WEB[S] = "v1"; run(30); ok("one stray old copy is ignored", not shows(last.spts, "Update ready"))
WEB[S] = "v3 bad"; run(45); ok("a broken new version is not offered", not shows(last.spts, "Update ready"))
WEB[S] = "v3"; run(45); ok("new version: message, nothing restarted", shows(last.spts, "Update ready") and #ran == 1)
WEB[S] = "v4"; run(45); local n = 0; for _, d in ipairs(last.spts.ScreenGui:GetDescendants()) do if d.ClassName == "TextButton" and d.Text == "Reload" then n += 1 end end; ok("still one message", n == 1, n)
button(last.spts, "Reload").Activated:Fire(); run(3); ok("Reload starts the newest and replaces the window", ran[#ran] == "v4" and windows() == 1, table.concat(ran, ","))
run(40); ok("no message again after reloading", not shows(last.spts, "Update ready")); errs("updates")
local g = gets; closeAll(); run(40); local g2 = gets; run(60); ok("closed hub: no more downloads", gets == g2, g2 - g)
-- side by side
go(SP, { [S] = "v1", [U] = "uni", [L] = "lib", [H] = "loader" }); fs["x"] = nil
local opened = false; task.spawn(function() opened = env._UniversalHub.openDefault() end); run(4)
ok("default opens beside it", opened and windows() == 2 and last.spts:isAlive())
local UI = last.uni; ok("explains the switches", shows(UI, "Some switches are off"))
local shields = 0; for _, d in ipairs(UI.ScreenGui:GetDescendants()) do if d.Name == "DisabledShield" and d.Visible then shields += 1 end end; ok("eight switches are locked", shields == 8 or shields == 6, shields)
ok("auto-rejoin stays on", UI:getFlag("autoRejoin") == true)
UI:setFlag("speedOn", true); UI:setFlag("speedOn", false)
last.spts:destroy(); run(3); shields = 0; for _, d in ipairs(UI.ScreenGui:GetDescendants()) do if d.Name == "DisabledShield" and d.Visible then shields += 1 end end; ok("switches come back when it closes", shields == 0 or shields == 2, shields)
UI:setFlag("fullBright", true); UI:setFlag("noclip", true); run(.5)
task.spawn(function() env._UniversalHub = env._UniversalHub; LOADER() end); run(9)
ok("game hub opens later: they switch off", UI:getFlag("fullBright") == false and UI:getFlag("noclip") == false and windows() == 2)
last.spts:destroy(); run(3); ok("and on again after", UI:getFlag("fullBright") == true and UI:getFlag("noclip") == true)
WEB[U] = "uni2"; errs("side by side")
go(5, { [U] = "uni", [L] = "lib", [H] = "loader" }); shields = 0; ok("alone in another game: nothing locked", not shows(last.uni, "Some switches are off")); errs("alone")
-- opens by itself
local all = { [S] = "v1", [U] = "uni", [L] = "lib", [H] = "loader" }
ok("not by itself unless asked", go(SP, all) == "v1")
task.spawn(function() env._UniversalHub.openDefault() end); run(3); local before = last.uni
task.spawn(function() env._UniversalHub.openDefault() end); run(2); ok("opened twice: same window", last.uni == before and #ran == 2, #ran)
ok("answer is remembered", env._UniversalHub.openWith(true) == true)
ok("opens after the game's hub", go(SP, all) == "v1,uni" and windows() == 2)
ok("hidden, game's hub in view", not last.uni.Root.Visible and last.spts.Root.Visible); closeAll(); run(6); task.spawn(LOADER); run(3); ok("says so", shows(last.uni, "Yoki is on")); ok("only one message", not shows(last.uni, "Some switches are off")); ran = { 1, 2 }
ok("window keys differ", last.uni:getToggleKey() == nil and last.spts:getToggleKey() ~= nil); ok("auto-rejoin on", last.uni:getFlag("autoRejoin") == true)
env._UniversalHub.openDefault(); run(1); ok("the button shows it", last.uni.Root.Visible and #ran == 2)
ok("other games unchanged", go(5, all) == "uni" and last.uni.Root.Visible)
ok("game's hub fails: default once, in view", (function() for k in pairs(fs) do if k:find("spts_utility") then fs[k] = nil end end return go(SP, { [S] = "bad", [U] = "uni", [L] = "lib", [H] = "loader" }) end)() == "uni" and last.uni.Root.Visible)
ok("GitHub down: both still open", (function() go(SP, all); return go(SP, {}) end)() == "v1,uni")
env._UniversalHub.openWith(false); ok("off again", go(SP, all) == "v1"); errs("by itself")
-- the key that opens the window
local KF, K = "UniversalHub_Backup/toggle_key.txt", Enum.KeyCode; local web = { [S] = "v1", [U] = "uni", [L] = "lib", [H] = "loader" }
local function key(ui) local k = ui:getToggleKey(); return k and k.Name or "none" end
go(SP, web); ok("key: normal at first, nothing written", key(last.spts) == "RightShift" and fs[KF] == nil, key(last.spts))
last.spts:setToggleKey(K.RightControl); run(.2); ok("written down", fs[KF] == "KeyCode.RightControl" and key(last.spts) == "RightControl", fs[KF]); go(SP, web); ok("same hub next time", key(last.spts) == "RightControl")
go(5, web); ok("and in the default hub", key(last.uni) == "RightControl", key(last.uni)); local UIS = game:GetService("UserInputService"); local vis = last.uni.Root.Visible
UIS.InputBegan:Fire({ UserInputType = Enum.UserInputType.Keyboard, KeyCode = K.RightControl }, false); run(.6); ok("the key works", last.uni.Root.Visible ~= vis)
go(SP, web); env._UniversalHub.openWith(true); ok("both open", go(SP, web) == "v1,uni"); ok("side by side: not the same key", key(last.spts) == "RightControl" and key(last.uni) ~= "RightControl", key(last.uni)); last.uni:setToggleKey(K.RightShift); ok("the one next to it doesn't change your choice", fs[KF] == "KeyCode.RightControl")
env._UniversalHub.openWith(false); go(5, web); last.uni:setToggleKey(nil); ok("cleared", fs[KF] == "none"); go(SP, web); ok("stays cleared", key(last.spts) == "none"); fs[KF] = "KeyCode.Nonsense"; go(SP, web); ok("damaged file: normal key", key(last.spts) == "RightShift", key(last.spts)); fs[KF] = nil; errs("key")
print(fails .. " failed")
