--[[
Rakuyomi tweaks (Rakuyomi v1.43.9 + ZenOS v4.3.2). Each part checks the APIs it needs and does nothing
if they are missing, so a Rakuyomi or ZenOS update can't break KOReader.

1. Chapter guard: Rakuyomi opens (and downloads) the previous chapter as soon as you turn back from page 1.
   MangaReader:onBeginningOfBook now asks first. Rakuyomi calls it as `self:onBeginningOfBook()` on the
   MangaReader singleton, so replacing the method on that table is enough.
2. Manga tab resume: ZenOS's Manga tab calls __ZEN_UI_RAKUYOMI.openLibraryView{forceLibraryView = true}.
   When that comes from outside Rakuyomi, open the chapter list of the most recently read Rakuyomi chapter
   instead, scrolled to that chapter (RakuyomiShared:openChapterListingFromFile). Its back arrow leads to
   the Rakuyomi library. Tapping the tab while already inside Rakuyomi still goes to the library.
   Toggle: Tools > Manga tab opens last chapter list.
3. Storage: the Rakuyomi library title reads "Library · 2.7G free".
]]

local WidgetContainer = require("ui/widget/container/widgetcontainer")
local ConfirmBox = require("ui/widget/confirmbox")
local UIManager = require("ui/uimanager")
local lfs = require("libs/libkoreader-lfs")
local logger = require("logger")
local T = require("ffi/util").template
local _ = require("gettext")

local RESUME_SETTING = "rakuyomitweaks_tab_resume"

-- ---------- 1. chapter guard ----------

local function install_guard()
    local MR = package.loaded["MangaReader"]
    if type(MR) ~= "table" or type(MR.onBeginningOfBook) ~= "function" or MR._rakuyomitweaks then return end
    local orig = MR.onBeginningOfBook
    MR.onBeginningOfBook = function(self, ...)
        if not (self.is_showing and self.on_beginning_of_book_callback) then
            return orig(self, ...)
        end
        UIManager:show(ConfirmBox:new{
            text = _("This is the first page of the chapter.\n\nOpen the previous chapter?"),
            ok_text = _("Previous chapter"),
            cancel_text = _("Stay here"),
            ok_callback = function() orig(self) end,
        })
        return true   -- handled: stay on page 1 until confirmed
    end
    MR._rakuyomitweaks = true
    logger.info("rakuyomitweaks: chapter guard installed")
end

-- ---------- 2. Manga tab resume ----------

local function inside_rakuyomi()
    for _i, w in ipairs(UIManager._window_stack or {}) do
        local name = w.widget and w.widget.name
        if name == "library_view" or name == "chapter_listing" then return true end
    end
    return false
end

local function last_chapter_file(integration)
    local ok, ReadHistory = pcall(require, "readhistory")
    if not ok or type(ReadHistory.hist) ~= "table" then return nil end
    for _i, entry in ipairs(ReadHistory.hist) do   -- newest first
        local file = entry.file
        if type(file) == "string" and file:lower():sub(-4) == ".cbz"
                and lfs.attributes(file, "mode") == "file" then
            local is_chapter
            if type(integration.isChapterFile) == "function" then
                local ok2, res = pcall(integration.isChapterFile, file)
                is_chapter = ok2 and res
            else
                is_chapter = file:find("/rakuyomi/downloads/", 1, true) ~= nil
            end
            if is_chapter then return file end
        end
    end
    return nil
end

local function install_tab_resume()
    local integration = rawget(_G, "__ZEN_UI_RAKUYOMI")
    if type(integration) ~= "table" or type(integration.openLibraryView) ~= "function"
            or integration._rakuyomitweaks then return end
    local orig = integration.openLibraryView
    integration.openLibraryView = function(options, ...)
        if type(options) == "table" and options.forceLibraryView
                and G_reader_settings:nilOrTrue(RESUME_SETTING) and not inside_rakuyomi() then
            local ok, opened = pcall(function()
                local file = last_chapter_file(integration)
                local Shared = file and (package.loaded["RakuyomiShared"] or select(2, pcall(require, "RakuyomiShared")))
                if not (Shared and type(Shared.openChapterListingFromFile) == "function") then return false end
                return Shared:openChapterListingFromFile(file, true) == true
            end)
            if ok and opened then return true end
            if not ok then logger.warn("rakuyomitweaks: resume failed:", opened) end
        end
        return orig(options, ...)
    end
    integration._rakuyomitweaks = true
    logger.info("rakuyomitweaks: manga tab resume installed")
end

-- ---------- 3. free storage in the library title ----------

local function free_text()
    local pipe = io.popen("df -k /mnt/us 2>/dev/null")
    if not pipe then return nil end
    local out = pipe:read("*a") or ""
    pipe:close()
    local avail = tonumber(out:match("%d+%s+%d+%s+(%d+)%s+%d+%%%s+%S+%s*$"))
    if not avail then return nil end
    local gib = avail / (1024 * 1024)
    return gib >= 1 and string.format("%.1fG", gib) or string.format("%dM", math.floor(avail / 1024 + 0.5))
end

local function install_library_title()
    local LV = package.loaded["LibraryView"]
    if type(LV) ~= "table" or type(LV.init) ~= "function" or LV._rakuyomitweaks then return end
    local orig = LV.init
    LV.init = function(self, ...)
        if not self.current_playlist then
            local free = free_text()
            if free then self.title = T(_("Library · %1 free"), free) end
        end
        return orig(self, ...)
    end
    LV._rakuyomitweaks = true
    logger.info("rakuyomitweaks: library title installed")
end

-- ---------- plugin ----------

local function install_all()
    pcall(install_guard)
    pcall(install_tab_resume)
    pcall(install_library_title)
end

local RakuyomiTweaks = WidgetContainer:extend{ name = "rakuyomitweaks", is_doc_only = false }

function RakuyomiTweaks:init()
    install_all()
    UIManager:nextTick(install_all)   -- ZenOS publishes __ZEN_UI_RAKUYOMI during its own init
    if self.ui and self.ui.menu then self.ui.menu:registerToMainMenu(self) end
end

function RakuyomiTweaks:addToMainMenu(menu_items)
    menu_items.rakuyomitweaks = {
        text = _("Manga tab opens last chapter list"),
        sorting_hint = "tools",
        checked_func = function() return G_reader_settings:nilOrTrue(RESUME_SETTING) end,
        callback = function() G_reader_settings:flipNilOrTrue(RESUME_SETTING) end,
    }
end

return RakuyomiTweaks
