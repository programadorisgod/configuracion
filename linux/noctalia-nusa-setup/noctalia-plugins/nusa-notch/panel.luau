--!nonstrict
-- Panel desplegable estilo "Nusa Notch" (attached al borde superior bajo el widget notch).
-- Pestañas: Hoy | Agua | Foco | Clip | Ask (Cactus Needle 3 → Gemini)

local activeTab = "today"
local clipQuery = ""
local clipItems = {}
local aiOutput = "Escribe un comando (ej. 'toma 250ml de agua', 'pomodoro 25 min', '100usd to cop=') o pregunta abierta."
local aiSource = ""

local waterMl = 0
local waterGoal = 2000
local waterStreak = 0
local pomoRunning = false
local pomoRem = 25 * 60
local pomoSessions = 0
local weather = nil
local todos = {}

local function sendService(ev, payload)
  noctalia.runAsync({
    "noctalia", "msg", "plugin",
    "programadorisgod/nusa-notch:nusa-service",
    "all", ev, tostring(payload or ""),
  })
end

local function fmtTime(sec)
  local s = math.max(0, math.floor(tonumber(sec) or 0))
  return string.format("%02d:%02d", math.floor(s / 60), s % 60)
end

local function refreshClip(query)
  local argv = { (noctalia.getenv("HOME") or "") .. "/.local/bin/nusa-clip", "list", "--limit", "15" }
  local q = noctalia.string.trim(query or "")
  if q ~= "" then
    table.insert(argv, "--query")
    table.insert(argv, q)
  end
  noctalia.runAsync(argv, function(res)
    if res.exitCode == 0 then
      local parsed = noctalia.json.decode(res.stdout)
      if parsed and parsed.ok and type(parsed.items) == "table" then
        clipItems = parsed.items
      end
    end
    render()
  end)
end

local function evalQuick(input)
  local q = noctalia.string.trim(input or "")
  if q == "" then
    return nil
  end
  local amountStr, fromCur, toCur = q:match("^([%d%.]+)%s*([a-zA-Z]+)%s+to%s+([a-zA-Z]+)%s*=?$")
  if amountStr then
    local raw = noctalia.state.get("fx_json")
    local fx = raw and noctalia.json.decode(raw)
    if fx and fx.rates and fx.rates[fromCur:upper()] and fx.rates[toCur:upper()] then
      local amt = tonumber(amountStr)
      local res = (amt / fx.rates[fromCur:upper()]) * fx.rates[toCur:upper()]
      return string.format("%.2f %s = %.2f %s", amt, fromCur:upper(), res, toCur:upper()), "fx-cache"
    end
  end
  local clean = q:gsub("=%s*$", "")
  if clean:match("^[%d%s%+%-%*/%(%)%.%^]+$") then
    local fn = load("return " .. clean)
    if fn then
      local ok, val = pcall(fn)
      if ok and type(val) == "number" and val == val then
        return "= " .. tostring(val), "quick-math"
      end
    end
  end
  return nil
end

local function syncState()
  waterMl = tonumber(noctalia.state.get("water_ml")) or 0
  waterGoal = tonumber(noctalia.state.get("water_goal")) or 2000
  waterStreak = tonumber(noctalia.state.get("water_streak")) or 0
  pomoRunning = noctalia.state.get("pomo_running") == true
  pomoRem = tonumber(noctalia.state.get("pomo_remaining")) or (25 * 60)
  pomoSessions = tonumber(noctalia.state.get("pomo_sessions")) or 0
  local wRaw = noctalia.state.get("weather_json")
  weather = (wRaw and noctalia.json.decode(wRaw)) or nil
  local tRaw = noctalia.state.get("todos_json")
  local parsedTodos = tRaw and noctalia.json.decode(tRaw)
  todos = type(parsedTodos) == "table" and parsedTodos or {}
end

local function tabButton(id, label, glyph)
  local active = activeTab == id
  return ui.button({
    text = label,
    glyph = glyph,
    glyphSize = 12,
    variant = active and "primary" or "ghost",
    onClick = function()
      activeTab = id
      if id == "clip" then
        refreshClip(clipQuery)
      end
      render()
    end,
  })
end

local function card(children)
  return ui.column({
    gap = 8,
    padding = 12,
    radius = 12,
    fill = "surface_variant/0.65",
  }, children)
end

local function renderToday()
  local tempStr = (weather and weather.temp_c ~= nil) and string.format("%.1f°C · %s", weather.temp_c, tostring(weather.symbol or "")) or "Cargando clima MET Norway…"
  local waterPct = math.min(100, math.floor((waterMl / math.max(1, waterGoal)) * 100))

  local todoRows = {}
  for i = 1, math.min(4, #todos) do
    local t = todos[i]
    table.insert(todoRows, ui.row({ gap = 8, align = "center" }, {
      ui.button({
        glyph = t.done and "check" or "circle",
        glyphSize = 12,
        variant = "ghost",
        onClick = function()
          sendService("todo-toggle", t.id)
        end,
      }),
      ui.label({
        text = tostring(t.text or ""),
        color = t.done and "on_surface_variant" or "on_surface",
        flexGrow = 1,
      }),
      ui.button({
        glyph = "trash",
        glyphSize = 11,
        variant = "ghost",
        onClick = function()
          sendService("todo-remove", t.id)
        end,
      }),
    }))
  end
  if #todoRows == 0 then
    table.insert(todoRows, ui.label({ text = "Sin tareas hoy. Añade una abajo.", color = "on_surface_variant", fontSize = 12 }))
  end

  return ui.column({ gap = 10 }, {
    ui.row({ gap = 10 }, {
      card({
        ui.row({ gap = 6, align = "center" }, {
          ui.glyph({ name = "cloud", size = 14, color = "primary" }),
          ui.label({ text = "Clima", fontWeight = "bold", fontSize = 12 }),
        }),
        ui.label({ text = tempStr, color = "on_surface", fontSize = 12 }),
        ui.button({
          text = "Smart OCR",
          glyph = "scan",
          glyphSize = 12,
          variant = "ghost",
          onClick = function() sendService("ocr", "") end,
        }),
      }),
      card({
        ui.row({ gap = 6, align = "center" }, {
          ui.glyph({ name = "droplet", size = 14, color = "primary" }),
          ui.label({ text = string.format("Agua %d%%", waterPct), fontWeight = "bold", fontSize = 12 }),
        }),
        ui.label({ text = string.format("%d / %d ml · Racha %d d", waterMl, waterGoal, waterStreak), fontSize = 12, color = "on_surface_variant" }),
        ui.row({ gap = 6 }, {
          ui.button({ text = "+250ml", variant = "primary", onClick = function() sendService("water-add", 250) end }),
          ui.button({ text = pomoRunning and fmtTime(pomoRem) or "Foco 25m", glyph = "clock", glyphSize = 12, onClick = function() sendService(pomoRunning and "pomo-pause" or "pomo-start", 25) end }),
        }),
      }),
    }),
    card({
      ui.row({ gap = 6, align = "center", justify = "space_between" }, {
        ui.label({ text = "Tareas rápidas", fontWeight = "bold", fontSize = 12 }),
        ui.row({ gap = 4 }, {
          ui.button({ glyph = "player-skip-back", glyphSize = 12, variant = "ghost", onClick = function() noctalia.runAsync("noctalia msg media previous") end }),
          ui.button({ glyph = "player-play", glyphSize = 12, variant = "ghost", onClick = function() noctalia.runAsync("noctalia msg media toggle") end }),
          ui.button({ glyph = "player-skip-forward", glyphSize = 12, variant = "ghost", onClick = function() noctalia.runAsync("noctalia msg media next") end }),
        }),
      }),
      ui.column({ gap = 4 }, todoRows),
      ui.input({
        key = "todo-new",
        placeholder = "Nueva tarea (Enter para añadir)…",
        onSubmit = function(val) sendService("todo-add", val) end,
      }),
    }),
  })
end

local function renderWater()
  local pct = math.min(100, math.floor((waterMl / math.max(1, waterGoal)) * 100))
  local barWidth = math.max(4, math.floor((pct / 100) * 440))
  return ui.column({ gap = 12 }, {
    card({
      ui.row({ justify = "space_between", align = "center" }, {
        ui.label({ text = string.format("%d / %d ml (%d%%)", waterMl, waterGoal, pct), fontSize = 18, fontWeight = "bold", color = "on_surface" }),
        ui.label({ text = "Racha: " .. waterStreak .. " d", fontSize = 12, color = "primary" }),
      }),
      ui.row({ width = 440, height = 10, radius = 5, fill = "outline/0.3" }, {
        ui.box({ width = barWidth, height = 10, radius = 5, fill = pct >= 100 and "tertiary" or "primary" }),
      }),
      ui.row({ gap = 8 }, {
        ui.button({ text = "+150 ml", onClick = function() sendService("water-add", 150) end }),
        ui.button({ text = "+250 ml", variant = "primary", onClick = function() sendService("water-add", 250) end }),
        ui.button({ text = "+500 ml", onClick = function() sendService("water-add", 500) end }),
        ui.button({ text = "Deshacer", glyph = "arrow-back-up", glyphSize = 12, variant = "ghost", onClick = function() sendService("water-undo", "") end }),
        ui.button({ text = "Reiniciar", variant = "ghost", onClick = function() sendService("water-reset", "") end }),
      }),
    }),
  })
end

local function renderFocus()
  return ui.column({ gap = 12 }, {
    card({
      ui.row({ justify = "space_between", align = "center" }, {
        ui.label({ text = fmtTime(pomoRem), fontSize = 36, fontWeight = "bold", color = "primary" }),
        ui.column({ gap = 2 }, {
          ui.label({ text = pomoRunning and "En curso…" or "En pausa", fontWeight = "bold" }),
          ui.label({ text = "Sesiones hoy: " .. pomoSessions, color = "on_surface_variant", fontSize = 12 }),
        }),
      }),
      ui.row({ gap = 8 }, {
        ui.button({ text = pomoRunning and "Pausar" or "Iniciar", variant = "primary", onClick = function() sendService(pomoRunning and "pomo-pause" or "pomo-start", "") end }),
        ui.button({ text = "Foco 25m", onClick = function() sendService("pomo-start", 25) end }),
        ui.button({ text = "Descanso 5m", onClick = function() sendService("pomo-break", 5) end }),
        ui.button({ text = "Largo 15m", onClick = function() sendService("pomo-break", 15) end }),
        ui.button({ text = "Reset", variant = "ghost", onClick = function() sendService("pomo-reset", 25) end }),
      }),
    }),
  })
end

local function renderClip()
  local rows = {}
  local clipBin = (noctalia.getenv("HOME") or "") .. "/.local/bin/nusa-clip"
  for _, it in clipItems do
    local idStr = tostring(it.id)
    table.insert(rows, ui.row({ key = "clip-" .. idStr, gap = 6, align = "center", padding = 6, radius = 8, fill = "surface_variant/0.55" }, {
      ui.glyph({ name = it.kind == "image" and "photo" or (it.pinned and "pin" or "clipboard-text"), size = 13, color = it.pinned and "tertiary" or "on_surface_variant" }),
      ui.label({ text = tostring(it.preview or ""), flexGrow = 1, fontSize = 12 }),
      ui.button({ glyph = "copy", glyphSize = 12, variant = "ghost", onClick = function()
        noctalia.runAsync({ clipBin, "copy", idStr }, function() noctalia.notify("nusa-clip", "Copiado #" .. idStr) end)
      end }),
      ui.button({ glyph = it.pinned and "pinned-off" or "pin", glyphSize = 12, variant = "ghost", onClick = function()
        noctalia.runAsync({ clipBin, it.pinned and "unpin" or "pin", idStr }, function() refreshClip(clipQuery) end)
      end }),
      ui.button({ glyph = "trash", glyphSize = 12, variant = "ghost", onClick = function()
        noctalia.runAsync({ clipBin, "delete", idStr }, function() refreshClip(clipQuery) end)
      end }),
    }))
  end
  if #rows == 0 then
    table.insert(rows, ui.label({ text = "Sin elementos aún. Copia algo para verlo aquí.", color = "on_surface_variant", fontSize = 12 }))
  end

  return ui.column({ gap = 8, flexGrow = 1 }, {
    ui.input({
      key = "clip-search",
      placeholder = "Buscar en historial Rust (nusa-clip)…",
      onChange = function(val)
        clipQuery = val
        refreshClip(val)
      end,
    }),
    ui.scroll({ flexGrow = 1, gap = 4 }, rows),
  })
end

local function renderAsk()
  return ui.column({ gap = 10, flexGrow = 1 }, {
    card({
      ui.label({ text = "Ask Nusa · Router Híbrido (Cactus Needle 3 → Gemini)", fontWeight = "bold", fontSize = 12 }),
      ui.input({
        key = "ask-input",
        placeholder = "Ej: '100usd to cop=', '2+2*8=', 'agrega 250ml', o pregunta…",
        onSubmit = function(val)
          local quick, src = evalQuick(val)
          if quick then
            aiOutput = quick
            aiSource = src
            noctalia.copyToClipboard(quick, "text/plain")
            render()
            return
          end
          aiOutput = "Procesando con nusa-ai-router…"
          aiSource = "router"
          render()
          local router = (noctalia.getenv("HOME") or "") .. "/.local/bin/nusa-ai-router"
          local thr = tostring(noctalia.state.get("cfg_ai_threshold") or "0.85")
          noctalia.runAsync({ "env", "NUSA_AI_THRESHOLD=" .. thr, router, "route", val }, function(res)
            if res.exitCode == 0 then
              local parsed = noctalia.json.decode(res.stdout)
              if parsed and parsed.reply then
                aiOutput = tostring(parsed.reply)
                aiSource = tostring(parsed.route or "local")
              else
                aiOutput = noctalia.string.trim(res.stdout)
                aiSource = "router"
              end
            else
              aiOutput = "nusa-ai-router no encontrado o sin configurar aún."
              aiSource = "info"
            end
            render()
          end)
        end,
      }),
      ui.scroll({ height = 170 }, {
        ui.label({ text = aiOutput, color = "on_surface", fontSize = 12 }),
      }),
      ui.row({ justify = "space_between", align = "center" }, {
        ui.label({
          text = aiSource ~= "" and ("Fuente: " .. aiSource)
            or ("Local primero · umbral " .. tostring(noctalia.state.get("cfg_ai_threshold") or "0.85") .. " · Gemini BYOK"),
          fontSize = 11,
          color = "on_surface_variant",
        }),
        ui.row({ gap = 4 }, {
          ui.button({ text = "Copiar", glyph = "copy", glyphSize = 12, variant = "ghost", onClick = function() noctalia.copyToClipboard(aiOutput, "text/plain") end }),
        }),
      }),
    }),
  })
end

function render()
  syncState()
  local body
  if activeTab == "water" then
    body = renderWater()
  elseif activeTab == "focus" then
    body = renderFocus()
  elseif activeTab == "clip" then
    body = renderClip()
  elseif activeTab == "ask" then
    body = renderAsk()
  else
    body = renderToday()
  end

  panel.render(ui.column({ flexGrow = 1, gap = 12 }, {
    ui.row({ gap = 4, align = "center", justify = "space_between" }, {
      ui.row({ gap = 4 }, {
        tabButton("today", "Hoy", "sparkles"),
        tabButton("water", "Agua", "droplet"),
        tabButton("focus", "Foco", "clock"),
        tabButton("clip", "Clip", "clipboard-list"),
        tabButton("ask", "Ask", "message-circle"),
      }),
      ui.button({ glyph = "close", glyphSize = 12, variant = "ghost", onClick = function() panel.close() end }),
    }),
    body,
  }))
end

noctalia.state.watch("water_ml", function() render() end)
noctalia.state.watch("pomo_remaining", function() if activeTab == "focus" or activeTab == "today" then render() end end)
noctalia.state.watch("todos_json", function() if activeTab == "today" then render() end end)
noctalia.state.watch("weather_json", function() if activeTab == "today" then render() end end)

function onOpen(_context)
  if activeTab == "clip" then
    refreshClip(clipQuery)
  end
  render()
end
