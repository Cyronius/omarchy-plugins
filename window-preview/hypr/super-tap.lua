-- Toggle cyrus.window-preview on a lone Super tap, read from raw key events (2026-12-04).

-- Drop handlers from an earlier load so a reload never toggles twice.
for _, sub in ipairs(_G.__super_tap_subs or {}) do sub:remove() end
local subs = {}
_G.__super_tap_subs = subs

local SUPER = { [133] = true, [134] = true } -- xkb keycodes of Super_L, Super_R
local TAP_MS = 400
local SLOP_PX = 4

local held = 0
local dirty = false -- something else happened while Super was down
local pressed_at = 0
local start_x, start_y = nil, nil
local down = {} -- keycode -> true; every key event arrives twice here

local function cursor()
  local p = hl.get_cursor_pos()
  if p then return p.x, p.y end
end

local function moved()
  local x, y = cursor()
  if not (x and start_x) then return false end
  return math.abs(x - start_x) > SLOP_PX or math.abs(y - start_y) > SLOP_PX
end

-- Where the preview is showing: "here" (focused monitor), "elsewhere", or nil.
local function preview_state()
  local monitor = hl.get_active_monitor()
  local state = nil
  for _, layer in ipairs(hl.get_layers() or {}) do
    if layer.namespace == "cyrus-window-preview" and layer.mapped then
      if monitor and layer.monitor and layer.monitor.name == monitor.name then return "here" end
      state = "elsewhere"
    end
  end
  return state
end

local function preview_open()
  return preview_state() == "here"
end

-- Close it here, or open it here, moving it over if it is showing on another monitor.
local function toggle()
  local monitor = hl.get_active_monitor()
  if preview_state() == "here" or not monitor then
    hl.exec_cmd("omarchy-shell shell toggle cyrus.window-preview")
  else
    hl.exec_cmd("omarchy-shell shell call cyrus.window-preview reopen " .. monitor.name)
  end
end

subs[#subs + 1] = hl.on("input.keyboard.key", function(code, time_ms, state)
  if SUPER[code] then
    if state == 1 then
      if down[code] then return end
      down[code] = true
      if held == 0 then
        dirty = false
        pressed_at = time_ms
        start_x, start_y = cursor()
      else
        dirty = true
      end
      held = held + 1
    elseif state == 0 then
      if not down[code] then return end
      down[code] = nil
      held = math.max(0, held - 1)
      if held == 0 and not dirty and time_ms - pressed_at <= TAP_MS and not moved() then
        toggle()
      end
    end
  elseif state == 1 and held > 0 then
    dirty = true
  end
end)

local function interrupt()
  if held > 0 then dirty = true end
end
subs[#subs + 1] = hl.on("workspace.active", interrupt)
subs[#subs + 1] = hl.on("window.active", interrupt)

-- With the preview open on the focused monitor, Super+1-9 picks its numbered window instead.
for slot = 1, 9 do
  local workspace = o.workspaces.focus(slot)
  local function pick()
    if preview_open() then
      hl.exec_cmd("omarchy-shell shell call cyrus.window-preview jump " .. slot)
    else
      workspace()
    end
  end
  -- Lets the keybindings menu replay the bind as the plain workspace switch.
  o.bind_expressions[pick] = o.bind_expressions[workspace]
  o.rebind("SUPER + code:" .. (slot + 9), "Switch to workspace " .. slot .. ", or window " .. slot .. " in the preview", pick)
end
