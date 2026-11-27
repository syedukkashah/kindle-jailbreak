--[[
Storage bar for KOReader + ZenOS (Kindle Paperwhite 3 setup).
Registers a "Storage bar" item with ZenOS's library status bar API, e.g. "Storage ██░░░░░░░░ 9% · 2.7G free".
Enable it in ZenOS > Library > Status bar > Storage bar. Also listed under Tools > Storage.
]]

local WidgetContainer = require("ui/widget/container/widgetcontainer")
local UIManager = require("ui/uimanager")
local lfs = require("libs/libkoreader-lfs")
local logger = require("logger")
local T = require("ffi/util").template
local _ = require("gettext")

local USERSTORE = "/mnt/us"
local BAR_CELLS = 10

-- ---------- storage bar ----------

local function human(kib)
    local gib = kib / (1024 * 1024)
    if gib >= 1 then return string.format("%.1fG", gib) end
    return string.format("%dM", math.floor(kib / 1024 + 0.5))
end

local storage_cache, storage_at = nil, 0
local function storage_text()
    if storage_cache and os.time() - storage_at < 60 then return storage_cache end
    local pipe = io.popen("df -k " .. USERSTORE .. " 2>/dev/null")
    if not pipe then return nil end
    local out = pipe:read("*a") or ""
    pipe:close()
    -- Last line: <fs> <1K-blocks> <used> <available> <use%> <mount>  (busybox may wrap a long fs name)
    local total, used, avail = out:match("(%d+)%s+(%d+)%s+(%d+)%s+%d+%%%s+%S+%s*$")
    total, used, avail = tonumber(total), tonumber(used), tonumber(avail)
    if not (total and used and avail) or total == 0 then return nil end
    local frac = used / total
    local filled = math.max(used > 0 and 1 or 0, math.floor(frac * BAR_CELLS + 0.5))
    local bar = string.rep("█", filled) .. string.rep("░", BAR_CELLS - filled)
    storage_cache = T(_("Storage %1 %2% · %3 free"), bar, math.floor(frac * 100 + 0.5), human(avail))
    storage_at = os.time()
    return storage_cache
end

local registered = false
local function register_storage_item(attempt)
    if registered then return end
    local register = rawget(_G, "__ZENOS_REGISTER_STATUS_ITEM") or rawget(_G, "__ZEN_UI_REGISTER_STATUS_ITEM")
    if type(register) == "function" then
        -- fetch returns icon[, label][, color]; a nil icon still renders the label.
        registered = register("storage", function() return nil, storage_text() or _("Storage ?") end,
            { label = _("Storage bar"), side = "right" }) and true or false
        logger.info("librarytools: storage item registered:", registered)
    elseif (attempt or 1) < 10 then
        UIManager:scheduleIn(1, function() register_storage_item((attempt or 1) + 1) end)
    end
end

-- ---------- plugin ----------

local StorageBar = WidgetContainer:extend{
    name = "storagebar",
    is_doc_only = false,
}

-- One-off cleanup of the short-lived library/{Books,Manga} layout (2026-11-27): put the home folder back to
-- ZenOS's default and remove the folders if they are still empty. No-op once done.
local function undo_library_layout()
    if G_reader_settings:readSetting("home_dir") == USERSTORE .. "/library" then
        G_reader_settings:saveSetting("home_dir", "/mnt/base-us/books")
        logger.info("storagebar: home_dir restored to /mnt/base-us/books")
    end
    for _i, d in ipairs({ "/library/Books", "/library/Manga", "/library" }) do
        if lfs.attributes(USERSTORE .. d, "mode") == "directory" then lfs.rmdir(USERSTORE .. d) end -- fails if not empty
    end
end

function StorageBar:init()
    self.ui.menu:registerToMainMenu(self)
    register_storage_item()
    if self.ui.document == nil then pcall(undo_library_layout) end
end

function StorageBar:addToMainMenu(menu_items)
    menu_items.storagebar = {
        text_func = function() return storage_text() or _("Storage: unknown") end,
        sorting_hint = "tools",
        keep_menu_open = true,
        callback = function() storage_cache = nil end,
    }
end

return StorageBar
