--[[
Photo frame for KOReader (Kindle Paperwhite 3 setup).

While the Kindle is charging and nobody has touched it for a couple of minutes, show the pictures in a
folder full-screen, one every N minutes (full e-ink refresh each time). Tap, press power or unplug to exit.
Default folder is the linkss sleep-screen folder that slideshow/prepare.py fills.

Menu: Tools > Photo frame. Also a Dispatcher action ("Start photo frame") you can bind to a gesture.
]]

local Blitbuffer = require("ffi/blitbuffer")
local CenterContainer = require("ui/widget/container/centercontainer")
local Device = require("device")
local Dispatcher = require("dispatcher")
local FrameContainer = require("ui/widget/container/framecontainer")
local GestureRange = require("ui/gesturerange")
local ImageWidget = require("ui/widget/imagewidget")
local InfoMessage = require("ui/widget/infomessage")
local InputContainer = require("ui/widget/container/inputcontainer")
local PluginShare = require("pluginshare")
local UIManager = require("ui/uimanager")
local WidgetContainer = require("ui/widget/container/widgetcontainer")
local lfs = require("libs/libkoreader-lfs")
local logger = require("logger")
local T = require("ffi/util").template
local _ = require("gettext")
local Screen = Device.screen

local DEFAULTS = {
    folder = "/mnt/us/linkss/screensavers",
    interval_min = 10,  -- minutes per picture
    idle_min = 2,       -- minutes without input (while charging) before auto start
    auto = true,        -- start automatically when charging and idle
    shuffle = true,
}
local IMAGE_EXT = { png = true, jpg = true, jpeg = true, bmp = true, gif = true, webp = true }

-- Module-level so it survives the file manager <-> reader switch (each creates a new plugin instance).
local state = { frame = nil, last_input = os.time() }

local function settings()
    local s = G_reader_settings:readSetting("photoframe") or {}
    for k, v in pairs(DEFAULTS) do
        if s[k] == nil then s[k] = v end
    end
    return s
end

local function save(key, value)
    local s = settings()
    s[key] = value
    G_reader_settings:saveSetting("photoframe", s)
end

local function is_charging()
    local ok, charging = pcall(function() return Device.powerd:isCharging() end)
    return ok and charging
end

-- Stop both KOReader's AutoSuspend and the Kindle's powerd from sleeping (same calls as the KeepAlive plugin).
local function keep_awake(on)
    PluginShare.pause_auto_suspend = on
    if Device:isKindle() then
        os.execute("lipc-set-prop com.lab126.powerd preventScreenSaver " .. (on and "1" or "0"))
    end
end

local function list_images(folder)
    local files = {}
    if lfs.attributes(folder, "mode") ~= "directory" then return files end
    for name in lfs.dir(folder) do
        local ext = name:match("%.([^.]+)$")
        if name:sub(1, 1) ~= "." and ext and IMAGE_EXT[ext:lower()] then
            table.insert(files, folder .. "/" .. name)
        end
    end
    table.sort(files)
    return files
end

local function shuffle(t)
    for i = #t, 2, -1 do
        local j = math.random(i)
        t[i], t[j] = t[j], t[i]
    end
end

-- ---------- full-screen frame ----------

local Frame = InputContainer:extend{
    name = "PhotoFrame",
    covers_fullscreen = true,
    files = nil,
    interval_s = 600,
    shuffle = true,
}

function Frame:init()
    self.dimen = Screen:getSize()
    self.ges_events.Tap = { GestureRange:new{ ges = "tap", range = self.dimen } }
    if Device:hasKeys() then
        self.key_events.Close = { { Device.input.group.Back } }
    end
    self.index = 0
    self.tick = function() self:advance(true) end
    self:advance(false)
end

function Frame:advance(repaint)
    if self.index % #self.files == 0 and self.shuffle then shuffle(self.files) end
    self.index = self.index % #self.files + 1
    if self[1] then self[1]:free() end
    self[1] = FrameContainer:new{
        background = Blitbuffer.COLOR_WHITE,
        bordersize = 0, padding = 0, margin = 0,
        CenterContainer:new{
            dimen = self.dimen,
            ImageWidget:new{
                file = self.files[self.index],
                width = self.dimen.w, height = self.dimen.h,
                scale_factor = 0,  -- best fit, keep aspect ratio
                file_do_cache = false,
            },
        },
    }
    if repaint then UIManager:setDirty(self, "full") end
    UIManager:scheduleIn(self.interval_s, self.tick)
end

function Frame:close()
    UIManager:close(self, "full")
end

function Frame:onTap() self:close() return true end
function Frame:onClose() self:close() return true end
function Frame:onSuspend() self:close() end
function Frame:onNotCharging()
    if self.stop_on_unplug then self:close() end
end

function Frame:onCloseWidget()
    UIManager:unschedule(self.tick)
    if self[1] then self[1]:free() self[1] = nil end
    keep_awake(false)
    state.frame = nil
    state.last_input = os.time()
    logger.dbg("PhotoFrame: closed")
    if self.on_close then self.on_close() end
end

-- ---------- plugin ----------

local PhotoFrame = WidgetContainer:extend{
    name = "photoframe",
    is_doc_only = false,
}

function PhotoFrame:init()
    self.idle_task = function() self:checkIdle() end
    self:onDispatcherRegisterActions()
    self.ui.menu:registerToMainMenu(self)
    UIManager.event_hook:registerWidget("InputEvent", self)
    if settings().auto and is_charging() then self:scheduleIdle(settings().idle_min * 60) end
end

function PhotoFrame:onDispatcherRegisterActions()
    Dispatcher:registerAction("photoframe_start",
        { category = "none", event = "StartPhotoFrame", title = _("Start photo frame"), general = true })
end

function PhotoFrame:start(manual)
    if state.frame then return end
    local s = settings()
    local files = list_images(s.folder)
    if #files == 0 then
        if manual then
            UIManager:show(InfoMessage:new{ text = T(_("No pictures found in\n%1"), s.folder) })
        end
        return
    end
    local charging = is_charging()
    keep_awake(true)
    state.frame = Frame:new{
        files = files,
        interval_s = math.max(1, s.interval_min) * 60,
        shuffle = s.shuffle,
        stop_on_unplug = charging,  -- started on battery by hand: unplugging is irrelevant
        -- Still on the charger after a tap-out: come back after the next idle period.
        on_close = function()
            if settings().auto and is_charging() then self:scheduleIdle(settings().idle_min * 60) end
        end,
    }
    UIManager:show(state.frame, "full")
    logger.dbg("PhotoFrame: started with", #files, "pictures")
end

function PhotoFrame:onStartPhotoFrame()
    self:start(true)
    return true
end

function PhotoFrame:scheduleIdle(seconds)
    UIManager:unschedule(self.idle_task)
    UIManager:scheduleIn(math.max(5, seconds), self.idle_task)
end

function PhotoFrame:checkIdle()
    local s = settings()
    if state.frame or not s.auto or not is_charging() then return end
    local idle_s = s.idle_min * 60
    local waited = os.time() - state.last_input
    if waited >= idle_s then
        self:start(false)
    else
        self:scheduleIdle(idle_s - waited + 1)
    end
end

function PhotoFrame:onInputEvent()
    state.last_input = os.time()
end

function PhotoFrame:onCharging()
    state.last_input = os.time()  -- plugging in counts as interaction
    if settings().auto then self:scheduleIdle(settings().idle_min * 60) end
end

function PhotoFrame:onNotCharging()
    UIManager:unschedule(self.idle_task)
end

function PhotoFrame:onResume()
    state.last_input = os.time()
    if settings().auto and is_charging() then self:scheduleIdle(settings().idle_min * 60) end
end

function PhotoFrame:onSuspend()
    UIManager:unschedule(self.idle_task)
end

function PhotoFrame:onCloseWidget()
    UIManager:unschedule(self.idle_task)
end

-- ---------- menu ----------

local function spin(title, key, min, max, unit, touchmenu)
    local SpinWidget = require("ui/widget/spinwidget")
    UIManager:show(SpinWidget:new{
        title_text = title,
        value = settings()[key], value_min = min, value_max = max, value_step = 1, value_hold_step = 5,
        unit = unit,
        ok_text = _("Set"),
        callback = function(w)
            save(key, w.value)
            if touchmenu then touchmenu:updateItems() end
        end,
    })
end

function PhotoFrame:addToMainMenu(menu_items)
    menu_items.photoframe = {
        text = _("Photo frame"),
        sorting_hint = "tools",
        sub_item_table = {
            {
                text = _("Start photo frame"),
                callback = function(touchmenu)
                    if touchmenu then touchmenu:closeMenu() end
                    self:start(true)
                end,
            },
            {
                text = _("Start automatically when charging"),
                checked_func = function() return settings().auto end,
                callback = function()
                    save("auto", not settings().auto)
                    if settings().auto and is_charging() then
                        self:scheduleIdle(settings().idle_min * 60)
                    else
                        UIManager:unschedule(self.idle_task)
                    end
                end,
            },
            {
                text_func = function() return T(_("Change picture every: %1 min"), settings().interval_min) end,
                keep_menu_open = true,
                callback = function(touchmenu)
                    spin(_("Minutes per picture"), "interval_min", 1, 240, _("min"), touchmenu)
                end,
            },
            {
                text_func = function() return T(_("Start after idle: %1 min"), settings().idle_min) end,
                keep_menu_open = true,
                callback = function(touchmenu)
                    spin(_("Idle minutes before starting"), "idle_min", 1, 60, _("min"), touchmenu)
                end,
            },
            {
                text = _("Shuffle"),
                checked_func = function() return settings().shuffle end,
                callback = function() save("shuffle", not settings().shuffle) end,
            },
            {
                text_func = function() return T(_("Folder: %1"), settings().folder) end,
                keep_menu_open = true,
                callback = function(touchmenu)
                    local PathChooser = require("ui/widget/pathchooser")
                    UIManager:show(PathChooser:new{
                        select_directory = true, select_file = false,
                        path = settings().folder,
                        onConfirm = function(path)
                            save("folder", path)
                            if touchmenu then touchmenu:updateItems() end
                        end,
                    })
                end,
            },
        },
    }
end

return PhotoFrame
