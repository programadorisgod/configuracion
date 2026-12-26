--!nonstrict
-- Capa [[layer]] inmutable y compacta (~129x34) siempre centrada en el borde superior.
-- Al no cambiar jamás de tamaño, Hyprland nunca la desalinea ni recorta su buffer.

local notifText = ""
local notifLeftMs = 0

local function trunc(s, maxLen)
  local str = tostring(s or ""):gsub("[\r\n]+", " ")
  if #str <= maxLen then return str end
  return str:sub(1, math.max(1, maxLen - 1)) .. "…"
end

local function fmtLiters(ml)
  local v = tonumber(ml) or 0
  if v % 100 == 0 then
    return string.format("%.1f", v / 1000)
  end
  return string.format("%.2f", v / 1000)
end

local DAYS_SHORT = { "dom", "lun", "mar", "mié", "jue", "vie", "sáb" }

local function fmtPillClock()
  local t = os.date("*t")
  local wd = DAYS_SHORT[t.wday] or "hoy"
  return string.format("%s %d · %02d:%02d", wd, t.day, t.hour, t.min)
end

local function fmtTime(sec)
  local s = math.max(0, math.floor(tonumber(sec) or 0))
  return string.format("%02d:%02d", math.floor(s / 60), s % 60)
end

local function sendService(ev, payload)
  noctalia.runAsync({
    "noctalia", "msg", "plugin",
    "programadorisgod/nusa-notch:nusa-service",
    "all", ev, tostring(payload or ""),
  })
end

local hoverGlow = false

local function getShellFill()
  return (noctalia.state.get("cfg_notch_glass") == true) and "#0b0f18df" or "#060608fa"
end

function onFrameTick(deltaMs)
  if notifLeftMs <= 0 then
    layer.setNeedsFrameTick(false)
    return
  end
  notifLeftMs -= (tonumber(deltaMs) or 16)
  if notifLeftMs <= 0 then
    notifText = ""
    notifLeftMs = 0
    layer.setNeedsFrameTick(false)
    render()
  end
end

function render()
  local waterMl = tonumber(noctalia.state.get("water_ml")) or 0
  local pomoRunning = noctalia.state.get("pomo_running") == true
  local pomoRem = tonumber(noctalia.state.get("pomo_remaining")) or (25 * 60)
  local mRaw = noctalia.state.get("media_json")
  local media = (mRaw and noctalia.json.decode(mRaw)) or {}
  local water = { refill_needed = noctalia.state.get("water_refill_needed") == true }
  local useMascot = noctalia.state.get("cfg_mascot") == true

  local statusText
  if notifText ~= "" then
    statusText = trunc(notifText, 24)
  elseif pomoRunning then
    statusText = fmtTime(pomoRem)
  elseif media.playing and media.title and media.title ~= "" then
    statusText = trunc(media.title, 18)
  elseif water.refill_needed then
    statusText = "Termo vacío"
  else
    statusText = string.format("%sL · %s", fmtLiters(waterMl), fmtPillClock())
  end

  local iconNode = useMascot
    and ui.label({ text = "••", fontSize = 11, fontWeight = "bold", color = "#38bdf8" })
    or ui.glyph({
      name = pomoRunning and "clock" or (media.playing and "music" or "droplet"),
      size = 12,
      color = pomoRunning and "#f87171" or "#28b6f6",
    })

  layer.render(ui.row({
    key = "pill-fixed",
    height = 28,
    paddingH = 14,
    gap = 7,
    radius = 14,
    fill = getShellFill(),
    border = hoverGlow and "#28b6f6cc" or "#28b6f666",
    borderWidth = 1,
    align = "center",
    onHover = function(state)
      if state == "true" and noctalia.state.get("cfg_hover_expand") ~= false then
        hoverGlow = true
        render()
        sendService("notch-open", "hover")
      else
        hoverGlow = false
        render()
      end
    end,
    onClick = function()
      sendService("notch-open", "pin")
    end,
  }, {
    iconNode,
    ui.label({ text = statusText, fontSize = 11, fontWeight = "bold", color = "#f8fafc" }),
  }))
end

noctalia.state.watch("water_ml", function() render() end)
noctalia.state.watch("pomo_remaining", function() render() end)
noctalia.state.watch("media_json", function() render() end)
noctalia.state.watch("cfg_notch_glass", function() render() end)
noctalia.state.watch("cfg_mascot", function() render() end)

noctalia.state.watch("notch_cmd_seq", function()
  local cmd = tostring(noctalia.state.get("notch_cmd") or "")
  if cmd:sub(1, 7) == "notify:" then
    notifText = cmd:sub(8)
    notifLeftMs = 3500
    layer.setNeedsFrameTick(true)
    render()
  end
end)

render()
