--[[
Hide KOReader menu items without deleting anything.

Writes koreader/settings/{filemanager,reader}_menu_order.lua: KOReader's own user override
files (read by frontend/ui/menusorter.lua, never rewritten by KOReader). Each hidden id is
removed from its submenu and listed under "KOMenu:disabled", so it doesn't come back as an
orphan. Only the submenus that change are written.

Run on the Kindle (KOReader can stay open; restart it afterwards):
  cat tools/menu-hide.lua | ssh kindle-ko 'cd /mnt/us/koreader && ./luajit - id1 id2 ...'
With no ids it uses DEFAULT_HIDE. To undo: delete the two *_menu_order.lua files and restart.
]]

local DEFAULT_HIDE = {
    "cloud_storage", "cloudstorage",   -- Cloud storage (Dropbox, FTP, WebDAV)
    "wallabag",                        -- Wallabag read-it-later
    "news_downloader",                 -- RSS news downloader
    "calibre",                         -- Calibre wireless connection
    "find_book_in_calibre_catalog",    -- Search > Calibre catalog
    "qrclipboard",                     -- QR from clipboard
    "developer_options",               -- More tools > Developer options
}

local hide = {}
local ids = { ... }
if #ids == 0 then ids = DEFAULT_HIDE end
for _, id in ipairs(ids) do hide[id] = true end

-- The order files only need Device:hasExitOptions()
package.preload["device"] = function() return { hasExitOptions = function() return true end } end

local function serialize(name, list)
    local out = { string.format("    [%q] = {", name) }
    for _, id in ipairs(list) do out[#out + 1] = string.format("        %q,", id) end
    out[#out + 1] = "    },"
    return table.concat(out, "\n")
end

for _, prefix in ipairs({ "filemanager", "reader" }) do
    local order = dofile("frontend/ui/elements/" .. prefix .. "_menu_order.lua")
    local keys = {}
    for key in pairs(order) do keys[#keys + 1] = key end
    table.sort(keys)
    local chunks, disabled = {}, {}
    for _, key in ipairs(keys) do
        local list, kept, changed = order[key], {}, false
        for _, id in ipairs(list) do
            if hide[id] then changed = true; disabled[#disabled + 1] = id else kept[#kept + 1] = id end
        end
        if changed then chunks[#chunks + 1] = serialize(key, kept) end
    end
    -- hidden ids that aren't in any list (plugins attached by sorting_hint) still get disabled
    local seen = {}
    for _, id in ipairs(disabled) do seen[id] = true end
    for _, id in ipairs(ids) do if not seen[id] then disabled[#disabled + 1] = id end end
    chunks[#chunks + 1] = serialize("KOMenu:disabled", disabled)
    local path = "settings/" .. prefix .. "_menu_order.lua"
    local f = assert(io.open(path, "w"))
    f:write("-- Written by tools/menu-hide.lua. Delete this file to restore the default menu.\nreturn {\n",
        table.concat(chunks, "\n"), "\n}\n")
    f:close()
    assert(dofile(path), "bad output: " .. path)
    print(path .. ": hid " .. #disabled .. " ids")
end
