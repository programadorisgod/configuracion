--!nonstrict
-- Widget de barra superior con forma de pill/notch compacto de Nusa.

local waterMl = noctalia.state.get("water_ml") or 0
local waterGoal = noctalia.state.get("water_goal") or 2000
local pomoRunning = noctalia.state.get("pomo_running") or false
local pomoRem = noctalia.state.get("pomo_remaining") or (25 * 60)
local weatherTemp = ""

local function fmtTime(sec)
  local s = math.max(0, math.floor(tonumber(sec) or 0))
  return string.format("%02d:%02d", math.floor(s / 60), s % 60)
end

local function updateWeather(raw)
  local parsed = raw and noctalia.json.decode(raw)
  if parsed and parsed.temp_c ~= nil then
    weatherTemp = string.format("%.0f°", parsed.temp_c)
  end
end

local function render()
  local waterLabel = string.format("%.1fL", waterMl / 1000)
  local children = {
    ui.glyph({ name = "droplet", size = 13, color = waterMl >= waterGoal and "tertiary" or "primary" }),
    ui.label({ text = waterLabel, fontSize = 11, fontWeight = "bold", color = "on_surface" }),
  }

  if pomoRunning then
    table.insert(children, ui.row({ fill = "primary/0.22", radius = 8, paddingH = 6, gap = 4, align = "center" }, {
      ui.glyph({ name = "clock", size = 11, color = "primary" }),
      ui.label({ text = fmtTime(pomoRem), fontSize = 11, fontWeight = "bold", color = "primary" }),
    }))
  elseif weatherTemp ~= "" then
    table.insert(children, ui.label({ text = "· " .. weatherTemp, fontSize = 11, color = "on_surface_variant" }))
  end

  local container = barWidget.isVertical() and ui.column or ui.row
  barWidget.render(container({
    gap = 6,
    paddingH = 10,
    radius = 12,
    fill = "surface_variant/0.85",
    align = "center",
    onClick = function()
      noctalia.runAsync({ "noctalia", "msg", "plugin", "programadorisgod/nusa-notch:nusa-service", "all", "notch-toggle", "" })
    end,
    onHover = function(state)
      if state == "true" and noctalia.state.get("cfg_hover_expand") ~= false then
        noctalia.runAsync({ "noctalia", "msg", "plugin", "programadorisgod/nusa-notch:nusa-service", "all", "notch-show", "" })
      end
    end,
  }, children))
end

noctalia.state.watch("water_ml", function(v)
  waterMl = tonumber(v) or 0
  render()
end)

noctalia.state.watch("water_goal", function(v)
  waterGoal = tonumber(v) or 2000
  render()
end)

noctalia.state.watch("pomo_running", function(v)
  pomoRunning = v == true
  render()
end)

noctalia.state.watch("pomo_remaining", function(v)
  pomoRem = tonumber(v) or 0
  if pomoRunning then
    render()
  end
end)

noctalia.state.watch("weather_json", function(v)
  updateWeather(v)
  render()
end)

function update()
  noctalia.setUpdateInterval(5000)
  updateWeather(noctalia.state.get("weather_json"))
  render()
end
