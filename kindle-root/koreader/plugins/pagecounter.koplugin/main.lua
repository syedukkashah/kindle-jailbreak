--[[
Corner page counter: a tiny "Ch 3 · 45/312" label in the bottom-right corner of every page.
It is drawn as part of the page (a ReaderView view module), so it costs no extra e-ink refresh.

Chapter label, first match wins:
  1. Table of contents entry for the current page:
     - a number in the title ("Chapter 12", "Ch. 4", "XII", "Chapter Three", "7. The Storm") -> "Ch 12"
     - front/back matter and unnumbered parts (Prologue, Contents, ...) -> the title itself, shortened
     - any other title -> its position among same-level chapters, front/back matter skipped
  2. Comics/manga without a TOC: ComicInfo.xml inside the CBZ (Rakuyomi writes one per chapter):
     "Chapter 12" -> "Ch 12", <Number> > 0 -> "Ch N", otherwise the title shortened ("Prologue 16").
  3. Nothing: just "45/312".
Toggle: Tools > Corner page counter.
]]

local WidgetContainer = require("ui/widget/container/widgetcontainer")
local FrameContainer = require("ui/widget/container/framecontainer")
local TextWidget = require("ui/widget/textwidget")
local Blitbuffer = require("ffi/blitbuffer")
local Device = require("device")
local Font = require("ui/font")
local Size = require("ui/size")
local UIManager = require("ui/uimanager")
local logger = require("logger")
local _ = require("gettext")
local Screen = Device.screen

local SETTING = "pagecounter_enabled"
local FONT_FACE, FONT_SIZE = "ffont", 12
local MAX_TITLE_CHARS = 18

-- ---------- chapter number parsing ----------

local ROMAN = { i = 1, v = 5, x = 10, l = 50, c = 100, d = 500, m = 1000 }
local function roman_to_int(s)
    s = s:lower()
    if s == "" or s:find("[^ivxlcdm]") then return nil end
    local total, prev = 0, 0
    for i = #s, 1, -1 do
        local v = ROMAN[s:sub(i, i)]
        if v < prev then total = total - v else total = total + v; prev = v end
    end
    return total > 0 and total < 400 and total or nil
end

local ONES = { one = 1, two = 2, three = 3, four = 4, five = 5, six = 6, seven = 7, eight = 8, nine = 9, ten = 10,
    eleven = 11, twelve = 12, thirteen = 13, fourteen = 14, fifteen = 15, sixteen = 16, seventeen = 17,
    eighteen = 18, nineteen = 19 }
local TENS = { twenty = 20, thirty = 30, forty = 40, fifty = 50, sixty = 60, seventy = 70, eighty = 80, ninety = 90 }
local function word_to_int(s)
    s = s:lower()
    if ONES[s] then return ONES[s] end
    local t, o = s:match("^(%a+)[%-%s]?(%a*)$")
    if t and TENS[t] then
        if o == "" then return TENS[t] end
        if ONES[o] and ONES[o] < 10 then return TENS[t] + ONES[o] end
    end
    return nil
end

local function fmt_num(n)
    n = tonumber(n)
    if not n then return nil end
    if n == math.floor(n) then return string.format("%d", n) end
    return (string.format("%.1f", n))
end

-- Returns the chapter number as a string, or nil.
local function number_from_title(title)
    local t = title:lower():gsub("^%s+", "")
    local rest = t:match("^chapter%s*(.+)") or t:match("^chap%.?%s*(.+)") or t:match("^ch%.?%s*(%d.*)")
    if rest then
        local num = rest:match("^(%d+%.?%d*)")
        if num then return fmt_num(num:gsub("%.$", "")) end
        local word = rest:match("^([%a%-]+)")
        if word then
            local n = roman_to_int(word) or word_to_int(word)
            if n then return tostring(n) end
            local w1 = rest:match("^(%a+)")
            n = w1 and (word_to_int(w1) or roman_to_int(w1))
            if n then return tostring(n) end
        end
        return nil
    end
    -- Bare numbers: "12", "12. Title", "12 - Title", "XII", "XII. Title"
    local num = t:match("^(%d+)$") or t:match("^(%d+)[%.:%)]%s") or t:match("^(%d+)%s+[%-–—]%s")
    if num then return fmt_num(num) end
    local rom = t:match("^([ivxlcdm]+)$") or t:match("^([ivxlcdm]+)[%.:]%s")
    if rom then local n = roman_to_int(rom); if n then return tostring(n) end end
    return nil
end

local MATTER = {
    "cover", "title page", "half title", "copyright", "contents", "table of contents", "dedication", "epigraph",
    "acknowledgments", "acknowledgements", "acknowledgment", "acknowledgement", "about the author", "about the publisher", "also by", "praise for", "foreword", "preface",
    "introduction", "prologue", "epilogue", "interlude", "afterword", "author's note", "authors note", "note on",
    "notes", "glossary", "index", "appendix", "bibliography", "map", "cast of characters", "dramatis personae",
    "part ", "book ", "volume ", "frontmatter", "backmatter", "colophon", "newsletter", "excerpt", "sneak peek",
}
local function is_matter(title)
    local t = title:lower():gsub("^%s+", "")
    if t == "" or t == "title" or t == "part" then return true end
    for _i, m in ipairs(MATTER) do
        -- whole-word prefix match ("map" matches "Map of Westeros", not "Mapping")
        if t:sub(1, #m) == m and (m:sub(-1) == " " or not t:sub(#m + 1, #m + 1):match("%a")) then return true end
    end
    return false
end

local function shorten(s)
    s = (s or ""):gsub("%s+", " "):gsub("^ ", ""):gsub(" $", "")
    if #s <= MAX_TITLE_CHARS then return s end
    local util = require("util")
    local chars = util.splitToChars(s)
    if #chars <= MAX_TITLE_CHARS then return s end
    return table.concat(chars, "", 1, MAX_TITLE_CHARS - 1) .. "…"
end

local function xml_unescape(s)
    return (s:gsub("&lt;", "<"):gsub("&gt;", ">"):gsub("&quot;", '"'):gsub("&apos;", "'"):gsub("&amp;", "&"))
end

local function read_comicinfo(path)
    local ext = (path:match("%.([^.]+)$") or ""):lower()
    if ext ~= "cbz" and ext ~= "zip" and ext ~= "cbr" and ext ~= "cb7" then return nil end
    local Archiver = require("ffi/archiver")
    local reader = Archiver.Reader:new()
    if not reader:open(path) then return nil end
    local xml
    for entry in reader:iterate() do
        if entry.mode == "file" and entry.path:lower():match("^comicinfo%.xml$") then
            xml = reader:extractToMemory(entry.path)
            break
        end
    end
    reader:close()
    if not xml then return nil end
    local title = xml:match("<Title>(.-)</Title>")
    local number = xml:match("<Number>(.-)</Number>")
    return { title = title and xml_unescape(title) or nil, number = tonumber(number) }
end

-- ---------- the painted label ----------

local Label = {}
Label.__index = Label

function Label:new(plugin)
    return setmetatable({ plugin = plugin }, Label)
end

function Label:free()
    if self.widget then self.widget:free(); self.widget = nil end
    self.text = nil
end

function Label:paintTo(bb, x, y)
    local plugin = self.plugin
    if not G_reader_settings:nilOrTrue(SETTING) then return end
    local ok, text = pcall(plugin.getText, plugin)
    if not ok then
        if not plugin._warned then logger.warn("pagecounter:", text); plugin._warned = true end
        return
    end
    if not text then return end
    if text ~= self.text then
        if self.widget then self.widget:free() end
        self.text = text
        self.widget = FrameContainer:new{
            background = Blitbuffer.COLOR_WHITE,
            bordersize = 0,
            margin = 0,
            padding = 0,
            padding_left = Size.padding.small,
            padding_right = Size.padding.small,
            TextWidget:new{ text = text, face = Font:getFace(FONT_FACE, FONT_SIZE) },
        }
    end
    local sz = self.widget:getSize()
    local edge = Screen:scaleBySize(2)
    self.widget:paintTo(bb, x + Screen:getWidth() - sz.w - edge, y + Screen:getHeight() - sz.h - edge)
end

-- ---------- plugin ----------

local PageCounter = WidgetContainer:extend{
    name = "pagecounter",
    is_doc_only = true,
}

function PageCounter:init()
    if not self.ui or not self.ui.document then return end
    self.ui.menu:registerToMainMenu(self)
    self.label = Label:new(self)
    self.ui.view:registerViewModule("pagecounter", self.label)
    self._cache_page, self._cache_chapter = nil, nil
    local ok, info = pcall(read_comicinfo, self.ui.document.file or "")
    self.comicinfo = ok and info or nil
end

function PageCounter:currentPage()
    if self.ui.paging then
        return self.view.state.page
    end
    return self.ui.document:getCurrentPage()
end

function PageCounter:chapterFromToc(pageno)
    local toc = self.ui.toc
    if not toc then return nil end
    local idx = toc:getTocIndexByPage(pageno)
    if not idx or idx < 1 then return nil end
    local entries = toc.toc
    local entry = entries[idx]
    local title = toc:cleanUpTocTitle(entry.title or "")
    local n = number_from_title(title)
    if n then return "Ch " .. n end
    if is_matter(title) then return shorten(title) end
    local count = 0
    for i = 1, idx do
        local e = entries[i]
        if e.depth == entry.depth and not is_matter(toc:cleanUpTocTitle(e.title or "")) then
            count = count + 1
        end
    end
    return "Ch " .. count
end

function PageCounter:chapterFromComicInfo()
    local ci = self.comicinfo
    if not ci then return nil end
    local title = ci.title and ci.title:gsub("^%s+", ""):gsub("%s+$", "") or ""
    local n = title ~= "" and number_from_title(title)
    if n then return "Ch " .. n end
    if ci.number and ci.number > 0 then return "Ch " .. fmt_num(ci.number) end
    if title ~= "" then return shorten(title) end
    return nil
end

function PageCounter:getText()
    local pageno = self:currentPage()
    local total = self.ui.document:getPageCount()
    if not pageno or not total then return nil end
    if pageno ~= self._cache_page then
        self._cache_page = pageno
        self._cache_chapter = self:chapterFromToc(pageno) or self:chapterFromComicInfo()
    end
    local pages = string.format("%d/%d", pageno, total)
    if self._cache_chapter then
        return self._cache_chapter .. " · " .. pages
    end
    return pages
end

function PageCounter:onUpdateToc()
    self._cache_page = nil
end
PageCounter.onDocumentRerendered = PageCounter.onUpdateToc

function PageCounter:onCloseWidget()
    if self.label then self.label:free() end
end

function PageCounter:addToMainMenu(menu_items)
    menu_items.pagecounter = {
        text = _("Corner page counter"),
        sorting_hint = "tools",
        checked_func = function() return G_reader_settings:nilOrTrue(SETTING) end,
        callback = function()
            G_reader_settings:flipNilOrTrue(SETTING)
            UIManager:setDirty(self.ui.dialog or "all", "ui")
        end,
    }
end

PageCounter._test = { number_from_title = number_from_title, is_matter = is_matter }

return PageCounter
