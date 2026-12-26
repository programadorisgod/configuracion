--!nonstrict
-- Nusa Notch v3 ([[layer]] inmutable, opacidad 1.0 inicial, motion ease-out cubic).
-- Todas las pestañas con datos reales y persistencia vía service.luau (ui-prefs.json).

local activeTab = tostring(noctalia.state.get("notch_tab") or "media")
local pinned = noctalia.state.get("notch_pinned") == true
local settingsSub = "water" -- water | gcal | key | notch
local askMode = "ask" -- ask | translate
local todoFilter = "pending" -- pending | done

local nowInit = os.date("*t")
local calYear = nowInit.year
local calMonth = nowInit.month
local calSelDate = os.date("%Y-%m-%d")
local calDayPage = 1
local gcalDraft = ""
local gcalInputKey = 0
local gcalEvents = {}
local sysInfo = { cpu_c = 0, acpi_c = 0, gpu_c = 0, ram_used_mb = 0, ram_total_mb = 7840, load1 = "0.00" }

local todoPage = 1
local clipPage = 1
local shelfPage = 1
local askPage = 1
local todoInputKey = 0
local clipInputKey = 0
local keyInputKey = 0
local newTodoId = ""
local newTodoAlpha = 1.0
local todoAnimMs = 0

local shellAlpha = 1.0
local shellAnimMode = "idle"
local shellAnimMs = 0
local tabAlpha = 1.0
local tabAnimMs = 0

local clipQuery = ""
local clipItems = {}
local aiOutput = "Escribe un comando ('registra 500ml', '100usd to cop=') o pregunta abierta."
local aiSource = ""

local secretStatus = "Comprobando keyring…"
local secretDraft = ""
local secretMsg = ""

local waterMl = 0
local waterGoal = 2000
local waterStreak = 0
local bottleRem = 750
local bottleMax = 750
local sipsLeft = 3
local refillsToday = 0
local nextInSec = 1500
local refillEta = "--:--"
local waterAuto = true

local pomoRunning = false
local pomoRem = 25 * 60
local pomoTotal = 25 * 60
local pomoSessions = 0
local pomoMode = "focus"
local focusHist = { days = {}, sessions = {} }
local weather = nil
local media = { playing = false, title = "", artist = "", player = "", pos_s = 0, len_s = 0, vol = 0, muted = false }
local mediaLyric = ""
local battery = { present = false, pct = 100, status = "AC" }
local todos = {}
local shelf = {}

local WIDGET_ORDER = { "system", "water", "focus", "clock", "battery", "moon", "countdown", "prayer" }

local MONTHS_ES = { "Enero", "Febrero", "Marzo", "Abril", "Mayo", "Junio", "Julio", "Agosto", "Septiembre", "Octubre", "Noviembre", "Diciembre" }
local WDAYS_ES = { "Dom", "Lun", "Mar", "Mié", "Jue", "Vie", "Sáb" }
local WDAYS_HDR = { "L", "M", "X", "J", "V", "S", "D" }

local function getHome() return noctalia.getenv("HOME") or "" end
local function getRuntimeDir() return noctalia.getenv("XDG_RUNTIME_DIR") or "/tmp" end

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

local function setPref(k, v)
  sendService("pref-set", k .. "=" .. tostring(v))
end

local function getDims()
  local preset = tostring(noctalia.state.get("cfg_notch_size") or "medium")
  if preset == "small" then return 486, 186, 224
  elseif preset == "large" then return 596, 214, 279 end
  return 536, 198, 249
end

local function getShellFill()
  return (noctalia.state.get("cfg_notch_glass") == true) and "#0b0f18df" or "#060608fa"
end

local function nextWidget(cur)
  for i, id in WIDGET_ORDER do
    if id == cur then
      local nxt = WIDGET_ORDER[(i % #WIDGET_ORDER) + 1]
      if nxt == "prayer" and noctalia.state.get("cfg_prayer_enabled") ~= true then
        return WIDGET_ORDER[((i + 1) % #WIDGET_ORDER) + 1]
      end
      return nxt
    end
  end
  return "system"
end

local function syncState()
  waterMl = tonumber(noctalia.state.get("water_ml")) or 0
  waterGoal = tonumber(noctalia.state.get("water_goal")) or 2000
  waterStreak = tonumber(noctalia.state.get("water_streak")) or 0
  bottleRem = tonumber(noctalia.state.get("water_bottle_rem")) or 0
  bottleMax = math.max(200, tonumber(noctalia.state.get("water_bottle_max")) or 750)
  sipsLeft = tonumber(noctalia.state.get("water_sips_left")) or 0
  refillsToday = tonumber(noctalia.state.get("water_refills_today")) or 0
  nextInSec = tonumber(noctalia.state.get("water_next_in_sec")) or 0
  refillEta = tostring(noctalia.state.get("water_refill_eta") or "--:--")
  waterAuto = noctalia.state.get("cfg_water_auto") ~= false

  pomoRunning = noctalia.state.get("pomo_running") == true
  pomoMode = tostring(noctalia.state.get("pomo_mode") or "focus")
  pomoRem = tonumber(noctalia.state.get("pomo_remaining")) or (25 * 60)
  pomoTotal = math.max(60, tonumber(noctalia.state.get("pomo_total")) or (25 * 60))
  pomoSessions = tonumber(noctalia.state.get("pomo_sessions")) or 0

  local fh = noctalia.state.get("focus_hist_json")
  local pfh = fh and noctalia.json.decode(fh)
  if type(pfh) == "table" then focusHist = pfh end
  local wRaw = noctalia.state.get("weather_json")
  weather = (wRaw and noctalia.json.decode(wRaw)) or nil
  local mRaw = noctalia.state.get("media_json")
  local pm = mRaw and noctalia.json.decode(mRaw)
  if type(pm) == "table" then media = pm end
  mediaLyric = tostring(noctalia.state.get("media_lyric") or "")
  local bRaw = noctalia.state.get("battery_json")
  local pb = bRaw and noctalia.json.decode(bRaw)
  if type(pb) == "table" then battery = pb end
  local tRaw = noctalia.state.get("todos_json")
  local pt = tRaw and noctalia.json.decode(tRaw)
  todos = type(pt) == "table" and pt or {}
  local sRaw = noctalia.state.get("shelf_json")
  local ps = sRaw and noctalia.json.decode(sRaw)
  shelf = type(ps) == "table" and ps or {}
  local gcRaw = noctalia.state.get("gcal_events_json")
  local pgc = gcRaw and noctalia.json.decode(gcRaw)
  gcalEvents = type(pgc) == "table" and pgc or {}
  local sysRaw = noctalia.state.get("sys_json")
  local psys = sysRaw and noctalia.json.decode(sysRaw)
  if type(psys) == "table" then sysInfo = psys end
end

local function saveGcalUrl()
  local clean = noctalia.string.trim(gcalDraft or "")
  if clean == "" then return end
  local tmp = getRuntimeDir() .. "/.nusa-gcal-" .. tostring(os.time()) .. "-" .. tostring(math.random(10000, 99999))
  local ok = noctalia.writeFile(tmp, clean)
  gcalDraft = ""
  gcalInputKey += 1
  if ok then
    noctalia.state.set("gcal_status", "Guardando cifrada…")
    sendService("gcal-save-file", tmp)
  end
  render()
end

local function refreshClip(query)
  local argv = { getHome() .. "/.local/bin/nusa-clip", "list", "--limit", "20" }
  local q = noctalia.string.trim(query or "")
  if q ~= "" then table.insert(argv, "--query"); table.insert(argv, q) end
  noctalia.runAsync(argv, function(res)
    if res.exitCode == 0 then
      local parsed = noctalia.json.decode(res.stdout)
      if parsed and parsed.ok and type(parsed.items) == "table" then
        clipItems = parsed.items
        clipPage = 1
      end
    end
    render()
  end)
end

local function refreshSecretStatus()
  noctalia.runAsync({ getHome() .. "/.local/bin/nusa-ai-router", "secret", "status" }, function(res)
    local parsed = noctalia.json.decode(res.stdout or "")
    if parsed and parsed.ok and parsed.configured then
      secretStatus = "Keyring OK · " .. tostring(parsed.masked or "••••")
    elseif parsed and parsed.ok then
      secretStatus = "Sin clave · Secret Service listo"
    else
      secretStatus = trunc((parsed and parsed.error) or "Secret Service no disponible", 48)
    end
    render()
  end)
end

local function saveSecretKey()
  local clean = noctalia.string.trim(secretDraft or "")
  if clean == "" then secretMsg = "Pega tu clave primero."; render(); return end
  local tmp = getRuntimeDir() .. "/.nusa-gem-" .. tostring(os.time()) .. "-" .. tostring(math.random(10000, 99999))
  local ok, err = noctalia.writeFile(tmp, clean)
  secretDraft = ""
  keyInputKey += 1
  if not ok then secretMsg = "Error: " .. tostring(err or ""); render(); return end
  secretMsg = "Guardando cifrada…"
  render()
  noctalia.runAsync({ getHome() .. "/.local/bin/nusa-ai-router", "secret", "set", "--file", tmp }, function(res)
    local parsed = noctalia.json.decode(res.stdout or "")
    if parsed and parsed.ok then
      secretMsg = "Guardada: " .. tostring(parsed.masked or "••••")
      refreshSecretStatus()
    else
      secretMsg = trunc((parsed and parsed.error) or "Error guardando clave", 46)
      render()
    end
  end)
end

local function testSecretKey()
  secretMsg = "Probando Gemini…"
  render()
  noctalia.runAsync({ getHome() .. "/.local/bin/nusa-ai-router", "secret", "test" }, function(res)
    local parsed = noctalia.json.decode(res.stdout or "")
    secretMsg = (parsed and parsed.ok) and ("OK · 200 en " .. tostring(parsed.latency_ms or 0) .. " ms") or ("Error: " .. trunc((parsed and parsed.error) or "inválida", 40))
    render()
  end)
end

local function deleteSecretKey()
  noctalia.runAsync({ getHome() .. "/.local/bin/nusa-ai-router", "secret", "delete" }, function(res)
    local parsed = noctalia.json.decode(res.stdout or "")
    secretMsg = (parsed and parsed.ok) and "Clave eliminada." or "No se pudo eliminar."
    refreshSecretStatus()
  end)
end

local function evalQuick(input)
  local q = noctalia.string.trim(input or "")
  if q == "" then return nil end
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
      if ok and type(val) == "number" and val == val then return "= " .. tostring(val), "quick-math" end
    end
  end
  return nil
end

-- ── Cálculos locales para Widgets ────────────────────────────────────────────
local function moonInfo()
  local synodic = 29.53058867 * 86400
  local phase = ((os.time() - 947182440) % synodic) / synodic
  local lit = math.floor(((1 - math.cos(phase * 2 * math.pi)) / 2) * 100 + 0.5)
  local name = "New Moon"
  if phase < 0.06 or phase >= 0.94 then name = "New Moon"
  elseif phase < 0.22 then name = "Waxing Crescent"
  elseif phase < 0.28 then name = "First Quarter"
  elseif phase < 0.44 then name = "Waxing Gibbous"
  elseif phase < 0.56 then name = "Full Moon"
  elseif phase < 0.72 then name = "Waning Gibbous"
  elseif phase < 0.78 then name = "Last Quarter"
  else name = "Waning Crescent" end
  return name, lit, math.floor((((0.5 - phase) % 1) * 29.53) + 0.5)
end

local function prayerApprox()
  local mins = (tonumber(os.date("%H")) or 12) * 60 + (tonumber(os.date("%M")) or 0)
  local sched = { { "Fajr", 305 }, { "Dhuhr", 730 }, { "Asr", 925 }, { "Maghrib", 1085 }, { "Isha", 1160 } }
  for _, p in sched do
    if mins < p[2] then
      local d = p[2] - mins
      return p[1], string.format("%02d:%02d", math.floor(p[2] / 60), p[2] % 60), string.format("en %dh %dm", math.floor(d / 60), d % 60)
    end
  end
  local d = (1440 - mins) + 305
  return "Fajr", "05:05", string.format("en %dh %dm", math.floor(d / 60), d % 60)
end

local function newYearCountdown()
  local y = (tonumber(os.date("%Y")) or 2026) + 1
  local target = os.time({ year = y, month = 1, day = 1, hour = 0, min = 0, sec = 0 })
  local days = math.max(0, math.ceil((target - os.time()) / 86400))
  return days, math.max(0, math.min(1, (365 - days) / 365)), tostring(y)
end

local function worldTime(offsetHours)
  local utc = os.date("!*t")
  return string.format("%02d:%02d", (utc.hour + offsetHours) % 24, utc.min)
end

-- ── Motion 60 FPS (ease-out cubic, 0% CPU en reposo) ─────────────────────────
local function easeOutCubic(t)
  local inv = 1 - math.max(0, math.min(1, t))
  return 1 - inv * inv * inv
end

local function kickFrameTick() layer.setNeedsFrameTick(true) end

local function triggerTabAnim()
  tabAlpha = 0.35
  tabAnimMs = 1
  kickFrameTick()
end

function onFrameTick(deltaMs)
  local dt = math.min(50, tonumber(deltaMs) or 16)
  local active = false
  if shellAnimMode == "out" then
    shellAnimMs += dt
    local p = shellAnimMs / 115
    if p >= 1 then shellAlpha = 0.0; shellAnimMode = "idle"
    else shellAlpha = 1.0 - (p * p); active = true end
  elseif shellAnimMode == "in" then
    shellAnimMs += dt
    local p = shellAnimMs / 120
    if p >= 1 then shellAlpha = 1.0; shellAnimMode = "idle"
    else shellAlpha = 0.35 + 0.65 * easeOutCubic(p); active = true end
  end
  if tabAnimMs > 0 then
    tabAnimMs += dt
    local p = tabAnimMs / 140
    if p >= 1 then tabAlpha = 1.0; tabAnimMs = 0
    else tabAlpha = 0.35 + 0.65 * easeOutCubic(p); active = true end
  end
  if todoAnimMs > 0 then
    todoAnimMs += dt
    local p = todoAnimMs / 160
    if p >= 1 then newTodoAlpha = 1.0; todoAnimMs = 0; newTodoId = ""
    else newTodoAlpha = 0.35 + 0.65 * easeOutCubic(p); active = true end
  end
  render()
  if not active then layer.setNeedsFrameTick(false) end
end

local function tabBtn(id, glyph, tip)
  local active = activeTab == id
  return ui.row({
    radius = 8,
    fill = active and "#1f2937" or "#00000000",
    paddingH = 6,
    paddingV = 4,
    align = "center",
    tooltip = tip,
    onClick = function()
      if activeTab ~= id then
        activeTab = id
        noctalia.state.set("notch_tab", id)
        triggerTabAnim()
        if id == "shelf" then refreshClip(clipQuery)
        elseif id == "settings" then refreshSecretStatus() end
      end
      render()
    end,
  }, {
    ui.glyph({ name = glyph, size = 14, color = active and "#f8fafc" or "#6b7280" }),
  })
end

local function darkCard(w, h, children, onClickFn)
  return ui.column({
    width = w,
    height = h,
    padding = 10,
    gap = 6,
    radius = 14,
    fill = "#12151cff",
    border = "#ffffff18",
    borderWidth = 1,
    onClick = onClickFn,
  }, children)
end

-- ── Widgets interactivos (datos reales, cero barras ficticias) ───────────────
local function renderWidgetCard(kind, cardW, slotKey)
  local cardH = 126
  local header = ui.row({ justify = "space_between", align = "center" }, {
    ui.label({ text = kind:upper(), fontSize = 9, fontWeight = "bold", color = "#6b7280" }),
    ui.button({
      glyph = "arrows-exchange",
      glyphSize = 10,
      variant = "ghost",
      tooltip = "Cambiar widget",
      onClick = function()
        local nxt = nextWidget(kind)
        setPref(slotKey == "a" and "widget_slot_a" or "widget_slot_b", nxt)
      end,
    }),
  })

  if kind == "system" then
    local usedG = (tonumber(sysInfo.ram_used_mb) or 0) / 1024
    local totG = math.max(1, (tonumber(sysInfo.ram_total_mb) or 7840) / 1024)
    local ramPct = math.max(0, math.min(1, usedG / totG))
    local cpuC = tonumber(sysInfo.cpu_c) or 0
    local cpuPct = tonumber(sysInfo.cpu_pct) or 0
    local acpiC = tonumber(sysInfo.acpi_c) or 0
    local gpuC = tonumber(sysInfo.gpu_c) or 0
    local secTemp = gpuC > 0 and ("GPU " .. tostring(gpuC) .. "°") or ("ACPI " .. tostring(acpiC) .. "°")
    local cpuBar = math.max(0.04, math.min(1, cpuPct / 100))
    local dUsed = tonumber(sysInfo.disk_used_g) or 0
    local dTot = math.max(1, tonumber(sysInfo.disk_total_g) or 1)
    local dPct = tonumber(sysInfo.disk_pct) or math.floor((dUsed / dTot) * 100)
    local dBar = math.max(0.04, math.min(1, dPct / 100))
    local netIface = tostring(sysInfo.net_iface or "offline")
    local rxK = tonumber(sysInfo.net_rx_kbs) or 0
    local txK = tonumber(sysInfo.net_tx_kbs) or 0
    local function fmtRate(k)
      if k >= 1024 then return string.format("%.1fM", k / 1024) end
      return string.format("%dK", k)
    end
    return ui.column({
      width = cardW,
      height = cardH,
      paddingH = 10,
      paddingV = 7,
      gap = 4,
      radius = 14,
      fill = "#12151cff",
      border = "#ffffff18",
      borderWidth = 1,
      justify = "space_between",
      onClick = function() noctalia.runAsync({ "kitty", "-e", "btop" }) end,
    }, {
      ui.row({ height = 14, justify = "space_between", align = "center" }, {
        ui.row({ gap = 6, align = "center" }, {
          ui.label({ text = "SYSTEM", fontSize = 9, fontWeight = "bold", color = "#6b7280" }),
          ui.label({ text = secTemp .. " · load " .. tostring(sysInfo.load1 or "0.0"), fontSize = 8, color = "#64748b" }),
        }),
        ui.button({
          glyph = "arrows-exchange",
          glyphSize = 10,
          controlSize = "sm",
          variant = "ghost",
          tooltip = "Cambiar widget",
          onClick = function()
            local nxt = nextWidget(kind)
            setPref(slotKey == "a" and "widget_slot_a" or "widget_slot_b", nxt)
          end,
        }),
      }),
      ui.column({ gap = 2 }, {
        ui.row({ justify = "space_between", align = "center" }, {
          ui.label({ text = string.format("CPU %d°C", cpuC), fontSize = 9, fontWeight = "bold", color = cpuC >= 78 and "#f87171" or "#f8fafc" }),
          ui.label({ text = tostring(cpuPct) .. "%", fontSize = 8, color = "#94a3b8" }),
        }),
        ui.progress({ progress = cpuBar, height = 3, radius = 2, fill = cpuC >= 78 and "#f87171" or "#38bdf8", track = "#ffffff1c" }),
      }),
      ui.column({ gap = 2 }, {
        ui.row({ justify = "space_between", align = "center" }, {
          ui.label({ text = string.format("RAM %.1f/%.1fG", usedG, totG), fontSize = 9, fontWeight = "bold", color = "#e2e8f0" }),
          ui.label({ text = tostring(math.floor(ramPct * 100)) .. "%", fontSize = 8, color = "#94a3b8" }),
        }),
        ui.progress({ progress = ramPct, height = 3, radius = 2, fill = ramPct > 0.85 and "#f59e0b" or "#a78bfa", track = "#ffffff1c" }),
      }),
      ui.column({ gap = 2 }, {
        ui.row({ justify = "space_between", align = "center" }, {
          ui.label({ text = string.format("Disco %d/%dG", dUsed, dTot), fontSize = 9, fontWeight = "bold", color = "#e2e8f0" }),
          ui.label({ text = tostring(dPct) .. "%", fontSize = 8, color = "#94a3b8" }),
        }),
        ui.progress({ progress = dBar, height = 3, radius = 2, fill = dPct > 85 and "#f87171" or "#22c55e", track = "#ffffff1c" }),
      }),
      ui.row({ height = 14, justify = "space_between", align = "center" }, {
        ui.row({ gap = 4, align = "center" }, {
          ui.glyph({ name = "network", size = 10, color = netIface == "offline" and "#f87171" or "#38bdf8" }),
          ui.label({ text = trunc(netIface, 10), fontSize = 9, color = "#cbd5e1" }),
        }),
        ui.label({ text = "↓" .. fmtRate(rxK) .. "  ↑" .. fmtRate(txK), fontSize = 9, fontWeight = "bold", color = "#7dd3fc" }),
      }),
    })
  elseif kind == "water" then
    local ratio = math.max(0, math.min(1, waterMl / math.max(1, waterGoal)))
    local bRatio = math.max(0, math.min(1, bottleRem / bottleMax))
    local litDots = math.floor(ratio * 8 + 0.5)
    local dots = {}
    for i = 1, 8 do table.insert(dots, ui.box({ width = 14, height = 7, radius = 3, fill = i <= litDots and "#28b6f6" or "#263042" })) end
    return darkCard(cardW, cardH, {
      header,
      ui.row({ gap = 10, align = "center" }, {
        ui.column({ width = 32, height = 56, radius = 8, fill = "#162235", border = sipsLeft == 0 and "#f59e0b" or "#28b6f666", borderWidth = 1, justify = "end", padding = 2 }, {
          ui.box({ width = 26, height = math.max(4, math.floor(bRatio * 48)), radius = 5, fill = sipsLeft == 0 and "#f59e0b" or "#28b6f6" }),
        }),
        ui.column({ gap = 4, flexGrow = 1 }, {
          ui.label({ text = fmtLiters(waterMl) .. " L", fontSize = 20, fontWeight = "bold", color = "#f8fafc" }),
          ui.label({ text = string.format("Termo %d/%d · en %dm", bottleRem, bottleMax, math.max(0, math.floor(nextInSec / 60))), fontSize = 9, color = "#94a3b8" }),
          ui.row({ gap = 3 }, dots),
        }),
      }),
    }, function() activeTab = "water"; triggerTabAnim(); render() end)
  elseif kind == "focus" then
    local daysMap = focusHist.days or {}
    local today = os.date("%Y-%m-%d")
    local minsToday = tonumber(daysMap[today]) or 0
    local sessToday = tonumber((focusHist.sessions or {})[today]) or pomoSessions
    local bars = {}
    local maxM = 30
    local rawVals = {}
    for d = 6, 0, -1 do
      local k = os.date("%Y-%m-%d", os.time() - d * 86400)
      local v = tonumber(daysMap[k]) or 0
      table.insert(rawVals, v)
      if v > maxM then maxM = v end
    end
    for i = 1, 7 do
      local v = rawVals[i]
      local bh = v > 0 and math.max(6, math.floor((v / maxM) * 44)) or 4
      table.insert(bars, ui.box({ width = 8, height = bh, radius = 3, fill = (i == 7 and v > 0) and "#a78bfa" or (v > 0 and "#5b4f8c" or "#262a36") }))
    end
    return darkCard(cardW, cardH, {
      header,
      ui.row({ justify = "space_between", align = "end", flexGrow = 1 }, {
        ui.column({ gap = 2 }, {
          ui.label({ text = string.format("%dh %dm", math.floor(minsToday / 60), minsToday % 60), fontSize = 18, fontWeight = "bold", color = "#f8fafc" }),
          ui.label({ text = tostring(sessToday) .. " ses. · últimos 7 d", fontSize = 9, color = "#94a3b8" }),
        }),
        ui.row({ gap = 4, align = "end", height = 46 }, bars),
      }),
    }, function() activeTab = "focus"; triggerTabAnim(); render() end)
  elseif kind == "clock" then
    return darkCard(cardW, cardH, {
      header,
      ui.column({ gap = 8, justify = "center", flexGrow = 1 }, {
        ui.row({ justify = "space_between", align = "center" }, {
          ui.column({ gap = 1 }, { ui.label({ text = "Londres", fontSize = 11, fontWeight = "bold", color = "#f8fafc" }), ui.label({ text = "UTC+0", fontSize = 9, color = "#64748b" }) }),
          ui.label({ text = worldTime(0), fontSize = 18, fontWeight = "bold", color = "#e2e8f0" }),
        }),
        ui.row({ justify = "space_between", align = "center" }, {
          ui.column({ gap = 1 }, { ui.label({ text = "Tokio", fontSize = 11, fontWeight = "bold", color = "#f8fafc" }), ui.label({ text = "UTC+9", fontSize = 9, color = "#64748b" }) }),
          ui.label({ text = worldTime(9), fontSize = 18, fontWeight = "bold", color = "#e2e8f0" }),
        }),
      }),
    })
  elseif kind == "battery" then
    local pct = tonumber(battery.pct) or 100
    local isAc = battery.present ~= true
    return darkCard(cardW, cardH, {
      header,
      ui.row({ gap = 12, align = "center", flexGrow = 1 }, {
        ui.row({ width = 54, height = 54, radius = 27, fill = "#0c1f14", border = "#22c55e", borderWidth = 4, align = "center", justify = "center" }, {
          ui.glyph({ name = isAc and "plug" or "bolt", size = 18, color = "#4ade80" }),
        }),
        ui.column({ gap = 2 }, {
          ui.label({ text = isAc and "AC" or (tostring(pct) .. "%"), fontSize = 20, fontWeight = "bold", color = "#f8fafc" }),
          ui.label({ text = isAc and "Escritorio conectado" or tostring(battery.status or ""), fontSize = 10, color = "#4ade80" }),
        }),
      }),
    })
  elseif kind == "moon" then
    local mName, mLit, mDays = moonInfo()
    return darkCard(cardW, cardH, {
      header,
      ui.row({ gap = 12, align = "center", flexGrow = 1 }, {
        ui.box({ width = 46, height = 46, radius = 23, fill = "#efe9d8", border = "#64748b44", borderWidth = 1 }),
        ui.column({ gap = 2 }, {
          ui.label({ text = mName, fontSize = 12, fontWeight = "bold", color = "#f8fafc" }),
          ui.label({ text = tostring(mLit) .. "% iluminada", fontSize = 10, color = "#cbd5e1" }),
          ui.label({ text = "Luna llena en " .. tostring(mDays) .. " d", fontSize = 9, color = "#64748b" }),
        }),
      }),
    })
  elseif kind == "countdown" then
    local days, pct, yr = newYearCountdown()
    return darkCard(cardW, cardH, {
      header,
      ui.row({ gap = 10, align = "center", flexGrow = 1 }, {
        ui.row({ width = 52, height = 46, radius = 10, fill = "#1e1b2e", align = "center", justify = "center" }, {
          ui.label({ text = tostring(days), fontSize = 20, fontWeight = "bold", color = "#c4b5fd" }),
        }),
        ui.column({ gap = 1 }, {
          ui.label({ text = "días", fontSize = 12, fontWeight = "bold", color = "#f8fafc" }),
          ui.label({ text = "para " .. yr, fontSize = 10, color = "#94a3b8" }),
        }),
      }),
      ui.progress({ progress = pct, height = 5, radius = 3, fill = "#a78bfa", track = "#ffffff1e" }),
    })
  else
    local pName, pTime, pIn = prayerApprox()
    return darkCard(cardW, cardH, {
      header,
      ui.column({ gap = 2, flexGrow = 1, justify = "center" }, {
        ui.label({ text = pName, fontSize = 18, fontWeight = "bold", color = "#f8fafc" }),
        ui.label({ text = pTime, fontSize = 12, color = "#e2e8f0" }),
        ui.label({ text = pIn, fontSize = 10, color = "#38bdf8" }),
      }),
      ui.progress({ progress = 0.62, height = 4, radius = 2, fill = "#38bdf8", track = "#ffffff1e" }),
    })
  end
end

-- ── Vistas principales (revisadas y sin datos ficticios) ─────────────────────
local function renderMedia(w)
  local hasTrack = media.title and media.title ~= ""
  local posS = tonumber(media.pos_s) or 0
  local lenS = tonumber(media.len_s) or 0
  local prog = lenS > 0 and math.max(0, math.min(1, posS / lenS)) or 0
  local volStr = (media.muted and "Mute" or (tostring(tonumber(media.vol) or 0) .. "%"))
  local tempStr = (weather and weather.temp_c ~= nil) and string.format("%.0f°C", weather.temp_c) or "--°"
  local subLine = mediaLyric ~= "" and trunc(mediaLyric, 52)
    or (lenS > 0 and (fmtTime(posS) .. " / " .. fmtTime(lenS)) or ("Clima: " .. tempStr .. " · Vol " .. volStr))

  return ui.column({ gap = 10, flexGrow = 1, justify = "space_between" }, {
    ui.row({ gap = 12, align = "center" }, {
      ui.row({ width = 54, height = 54, radius = 14, fill = "#141c2b", border = media.playing and "#38bdf866" or "#ffffff1c", borderWidth = 1, align = "center", justify = "center" }, {
        ui.glyph({ name = media.playing and "disc" or "music", size = 24, color = media.playing and "#38bdf8" or "#64748b" }),
      }),
      ui.column({ gap = 3, flexGrow = 1 }, {
        ui.label({ text = hasTrack and trunc(media.title, 34) or "Sin reproducción", fontWeight = "bold", fontSize = 14, color = "#f8fafc" }),
        ui.label({ text = hasTrack and trunc(media.artist ~= "" and media.artist or media.player, 30) or ("MPRIS en espera · " .. tempStr), fontSize = 11, color = "#94a3b8" }),
        ui.label({ text = subLine, fontSize = 10, color = mediaLyric ~= "" and "#7dd3fc" or "#64748b" }),
      }),
      ui.button({ glyph = "scan", glyphSize = 13, variant = "ghost", tooltip = "Smart OCR", onClick = function() sendService("ocr", "") end }),
    }),
    ui.progress({ progress = prog, height = 4, radius = 2, fill = "#38bdf8", track = "#ffffff1a" }),
    ui.row({ justify = "space_between", align = "center", width = w - 24 }, {
      ui.row({ gap = 4, align = "center" }, {
        ui.button({ glyph = "volume-2", glyphSize = 13, variant = "ghost", onClick = function() noctalia.runAsync("wpctl set-volume @DEFAULT_AUDIO_SINK@ 5%-") end }),
        ui.label({ text = volStr, fontSize = 10, color = "#94a3b8" }),
        ui.button({ glyph = "volume", glyphSize = 13, variant = "ghost", onClick = function() noctalia.runAsync("wpctl set-volume @DEFAULT_AUDIO_SINK@ 5%+") end }),
      }),
      ui.row({ gap = 6, align = "center" }, {
        ui.button({ glyph = "player-skip-back", glyphSize = 14, variant = "ghost", onClick = function() noctalia.runAsync("noctalia msg media previous") end }),
        ui.button({ glyph = media.playing and "player-pause" or "player-play", glyphSize = 15, variant = "primary", onClick = function() noctalia.runAsync("noctalia msg media toggle") end }),
        ui.button({ glyph = "player-skip-forward", glyphSize = 14, variant = "ghost", onClick = function() noctalia.runAsync("noctalia msg media next") end }),
      }),
      ui.row({ gap = 4, align = "center" }, {
        ui.button({ glyph = "droplet", glyphSize = 12, text = fmtLiters(waterMl) .. "L", variant = "ghost", onClick = function() sendService("water-add", tostring(noctalia.state.get("cfg_water_sip") or 250)) end }),
        ui.button({ glyph = "photo", glyphSize = 12, variant = "ghost", tooltip = "Siguiente wallpaper", onClick = function() noctalia.runAsync("noctalia msg wallpaper-next") end }),
      }),
    }),
  })
end

local function renderFocus(w)
  local innerW = w - 24
  local prog = math.max(0, math.min(1, 1 - (pomoRem / pomoTotal)))
  local fMin = tonumber(noctalia.state.get("cfg_focus_min")) or 25
  local sMin = tonumber(noctalia.state.get("cfg_short_min")) or 5
  local lMin = tonumber(noctalia.state.get("cfg_long_min")) or 15
  local isBreak = pomoMode ~= "focus"
  local accent = isBreak and "#22c55e" or "#f87171"
  return ui.row({ width = innerW, height = 126, paddingH = 18, gap = 22, align = "center", justify = "center" }, {
    ui.column({ width = 94, height = 94, radius = 47, fill = isBreak and "#0f1e15" or "#1a1116", border = pomoRunning and accent or "#ffffff2a", borderWidth = 4, align = "center", justify = "center", gap = 2 }, {
      ui.glyph({ name = isBreak and "coffee" or "flame", size = 19, color = accent }),
      ui.label({ text = isBreak and "Desc." or (pomoRunning and "Foco" or "Pausa"), fontSize = 10, color = "#e2e8f0" }),
    }),
    ui.column({ gap = 9, width = innerW - 152 }, {
      ui.row({ justify = "space_between", align = "center" }, {
        ui.label({ text = fmtTime(pomoRem), fontSize = 30, fontWeight = "bold", color = "#f8fafc" }),
        ui.label({ text = "Hoy: " .. tostring(pomoSessions) .. " ses.", fontSize = 11, color = "#94a3b8" }),
      }),
      ui.progress({ progress = prog, height = 5, radius = 3, fill = accent, track = "#ffffff1a" }),
      ui.row({ gap = 6, align = "center", justify = "space_between" }, {
        ui.row({ gap = 5, align = "center" }, {
          ui.button({ text = pomoRunning and "Pausar" or "Iniciar", variant = "primary", onClick = function() sendService(pomoRunning and "pomo-pause" or "pomo-start", "") end }),
          ui.button({ text = tostring(fMin) .. "m", controlSize = "sm", variant = "ghost", onClick = function() sendService("pomo-start", fMin) end }),
          ui.button({ text = tostring(sMin) .. "m", controlSize = "sm", variant = "ghost", onClick = function() sendService("pomo-break", sMin) end }),
          ui.button({ text = tostring(lMin) .. "m", controlSize = "sm", variant = "ghost", onClick = function() sendService("pomo-break", lMin) end }),
        }),
        ui.button({ glyph = "refresh", glyphSize = 12, variant = "ghost", tooltip = "Reset", onClick = function() sendService("pomo-reset", fMin) end }),
      }),
    }),
  })
end

local function renderWater(w)
  local innerW = w - 24
  local sip = tonumber(noctalia.state.get("cfg_water_sip")) or 250
  local ratio = math.max(0, math.min(1, waterMl / math.max(1, waterGoal)))
  local pct = math.floor(ratio * 100)
  local bRatio = math.max(0, math.min(1, bottleRem / bottleMax))
  local litDots = math.floor(ratio * 8 + 0.5)
  local dots = {}
  for i = 1, 8 do table.insert(dots, ui.box({ width = 22, height = 7, radius = 3, fill = i <= litDots and "#28b6f6" or "#222c3c" })) end
  local refillTxt = sipsLeft == 0 and "Termo vacío · ¡rellena!" or string.format("Termo %d/%d · %d toma%s · ETA %s", bottleRem, bottleMax, sipsLeft, sipsLeft == 1 and "" or "s", refillEta)

  return ui.row({ width = innerW, height = 126, paddingH = 16, gap = 22, align = "center", justify = "center" }, {
    ui.column({ gap = 7, width = innerW - 148 }, {
      ui.row({ justify = "space_between", align = "center" }, {
        ui.row({ gap = 5, align = "center" }, {
          ui.label({ text = fmtLiters(waterMl), fontSize = 24, fontWeight = "bold", color = "#f8fafc" }),
          ui.label({ text = string.format("/ %.1f L", waterGoal / 1000), fontSize = 11, color = "#94a3b8" }),
        }),
        ui.label({ text = waterAuto and string.format("Próx: %dm %02ds", math.floor(nextInSec / 60), nextInSec % 60) or "Auto OFF", fontSize = 10, color = waterAuto and "#38bdf8" or "#64748b" }),
      }),
      ui.label({ text = refillTxt, fontSize = 10, color = sipsLeft == 0 and "#fbbf24" or "#94a3b8" }),
      ui.row({ gap = 4, justify = "space_between" }, dots),
      ui.row({ gap = 6, align = "center" }, {
        ui.button({ text = "Beber +" .. sip, variant = "primary", onClick = function() sendService("water-add", sip) end }),
        ui.button({ text = "Rellenar", glyph = "droplet-plus", glyphSize = 11, variant = "ghost", onClick = function() sendService("water-refill", "") end }),
        ui.button({ glyph = waterAuto and "bell" or "bell-off", glyphSize = 12, variant = "ghost", tooltip = waterAuto and "Pausar avisos" or "Activar avisos", onClick = function() sendService("water-toggle-auto", "") end }),
        ui.button({ glyph = "arrow-back-up", glyphSize = 12, variant = "ghost", tooltip = "Deshacer", onClick = function() sendService("water-undo", "") end }),
      }),
    }),
    ui.column({ width = 88, height = 88, radius = 44, fill = "#0c1826", border = sipsLeft == 0 and "#f59e0b" or (pct >= 100 and "#00e5ff" or "#28b6f6"), borderWidth = 4, align = "center", justify = "center", gap = 1 }, {
      ui.label({ text = pct .. "%", fontSize = 18, fontWeight = "bold", color = "#e2f1ff" }),
      ui.label({ text = math.floor(bRatio * 100) .. "% termo", fontSize = 9, color = sipsLeft == 0 and "#fbbf24" or "#7dd3fc" }),
    }),
  })
end

local function renderTodo(cardW)
  local doneCount = 0
  local filtered = {}
  for _, t in todos do
    if t.done then doneCount += 1 end
    if (todoFilter == "pending" and not t.done) or (todoFilter == "done" and t.done) then
      table.insert(filtered, t)
    end
  end
  local perPage = 3
  local maxPage = math.max(1, math.ceil(#filtered / perPage))
  if todoPage > maxPage then todoPage = maxPage end
  local startIdx = (todoPage - 1) * perPage + 1
  local rows = {}
  for i = startIdx, math.min(#filtered, startIdx + perPage - 1) do
    local t = filtered[i]
    local isNew = (t.id == newTodoId and todoAnimMs > 0)
    table.insert(rows, ui.row({
      key = "td-" .. tostring(t.id),
      gap = 6,
      align = "center",
      height = 24,
      opacity = isNew and newTodoAlpha or 1.0,
      fill = isNew and "#28b6f61a" or "#00000000",
      radius = 8,
      paddingH = 4,
    }, {
      ui.button({ glyph = t.done and "check" or "circle", glyphSize = 12, variant = "ghost", onClick = function() sendService("todo-toggle", t.id) end }),
      ui.label({ text = trunc(t.text, 26), fontSize = 11, color = t.done and "#64748b" or "#f1f5f9", flexGrow = 1 }),
      ui.button({ glyph = "trash", glyphSize = 11, variant = "ghost", onClick = function() sendService("todo-remove", t.id) end }),
    }))
  end
  if #rows == 0 then
    table.insert(rows, ui.label({ text = todoFilter == "pending" and "Sin tareas pendientes" or "Sin tareas hechas", fontSize = 11, color = "#64748b" }))
  end

  return ui.row({ gap = 10, flexGrow = 1 }, {
    darkCard(168, 126, {
      ui.row({ justify = "space_between", align = "center" }, {
        ui.label({ text = string.format("%d/%d", doneCount, #todos), fontSize = 22, fontWeight = "bold", color = "#f8fafc" }),
        ui.button({ glyph = "trash", glyphSize = 11, variant = "ghost", tooltip = "Limpiar hechas", onClick = function() sendService("todo-clear-done", "") end }),
      }),
      ui.row({ gap = 4 }, {
        ui.button({ text = "Pend.", variant = todoFilter == "pending" and "primary" or "ghost", onClick = function() todoFilter = "pending"; todoPage = 1; render() end }),
        ui.button({ text = "Hechas", variant = todoFilter == "done" and "primary" or "ghost", onClick = function() todoFilter = "done"; todoPage = 1; render() end }),
      }),
      ui.input({
        key = "v3-todo-in-" .. tostring(todoInputKey),
        placeholder = "Nueva tarea…",
        onSubmit = function(val)
          if noctalia.string.trim(val or "") ~= "" then
            todoInputKey += 1; todoFilter = "pending"; todoPage = 1
            sendService("todo-add", val); render()
          end
        end,
      }),
    }),
    darkCard(cardW + (cardW - 168), 126, {
      ui.column({ gap = 2, flexGrow = 1 }, rows),
      ui.row({ justify = "space_between", align = "center" }, {
        ui.label({ text = string.format("Pág %d/%d", todoPage, maxPage), fontSize = 9, color = "#64748b" }),
        ui.row({ gap = 2 }, {
          ui.button({ glyph = "chevron-left", glyphSize = 11, variant = "ghost", onClick = function() if todoPage > 1 then todoPage -= 1; render() end end }),
          ui.button({ glyph = "chevron-right", glyphSize = 11, variant = "ghost", onClick = function() if todoPage < maxPage then todoPage += 1; render() end end }),
        }),
      }),
    }),
  })
end

local function daysInMonth(y, m)
  local nextM = m + 1
  local nextY = y
  if nextM > 12 then nextM = 1; nextY = y + 1 end
  local t = os.time({ year = nextY, month = nextM, day = 1, hour = 12 }) - 86400
  return tonumber(os.date("%d", t)) or 30
end

local function renderCalendar(w)
  local innerW = w - 24
  local leftW = math.floor(innerW * 0.50) - 4
  local rightW = innerW - leftW - 8
  local todayStr = os.date("%Y-%m-%d")

  -- Mapas rápidos de puntos (Todo azul, Google Calendar violeta)
  local todoMap = {}
  for _, t in todos do
    local d = tostring(t.due_date or "")
    if d == "" and not t.done then d = todayStr end
    if d ~= "" and not t.done then
      todoMap[d] = (todoMap[d] or 0) + 1
    end
  end
  local evtMap = {}
  for _, ev in gcalEvents do
    local d = tostring(ev.date or "")
    if d ~= "" then evtMap[d] = (evtMap[d] or 0) + 1 end
  end

  local firstWday = tonumber(os.date("%w", os.time({ year = calYear, month = calMonth, day = 1, hour = 12 }))) or 0
  local monOffset = (firstWday + 6) % 7
  local dim = daysInMonth(calYear, calMonth)

  local hdrCells = {}
  for i = 1, 7 do
    table.insert(hdrCells, ui.row({ width = 30, height = 10, justify = "center", align = "center" }, {
      ui.label({ text = WDAYS_HDR[i], fontSize = 8, color = "#64748b" }),
    }))
  end

  local weekRows = {}
  local curDay = 1 - monOffset
  for _wk = 1, 6 do
    local cells = {}
    local rowHasDay = false
    for _col = 1, 7 do
      if curDay >= 1 and curDay <= dim then
        rowHasDay = true
        local dNum = curDay
        local key = string.format("%04d-%02d-%02d", calYear, calMonth, dNum)
        local isSel = (key == calSelDate)
        local isToday = (key == todayStr)
        local hasT = (todoMap[key] or 0) > 0
        local hasE = (evtMap[key] or 0) > 0
        local bg = isSel and "#28b6f6" or "#00000000"
        local bdr = (not isSel and isToday) and "#38bdf8" or "#00000000"
        local fg = isSel and "#060608" or (isToday and "#38bdf8" or "#cbd5e1")
        local dotKids = {}
        if hasT then table.insert(dotKids, ui.box({ width = 3, height = 3, radius = 2, fill = isSel and "#060608" or "#38bdf8" })) end
        if hasE then table.insert(dotKids, ui.box({ width = 3, height = 3, radius = 2, fill = isSel and "#1e1b4b" or "#a78bfa" })) end
        local cellKids = {
          ui.label({ text = tostring(dNum), fontSize = 9, fontWeight = (isSel or isToday) and "bold" or "normal", color = fg }),
        }
        if #dotKids > 0 then
          table.insert(cellKids, ui.row({ gap = 1, align = "center" }, dotKids))
        end
        table.insert(cells, ui.row({
          width = 30,
          height = 13,
          radius = 4,
          fill = bg,
          border = bdr,
          borderWidth = (not isSel and isToday) and 1 or 0,
          justify = "center",
          align = "center",
          gap = 2,
          onClick = function() calSelDate = key; calDayPage = 1; render() end,
        }, cellKids))
      else
        table.insert(cells, ui.box({ width = 30, height = 13 }))
      end
      curDay += 1
    end
    if rowHasDay then
      table.insert(weekRows, ui.row({ justify = "space_between", align = "center" }, cells))
    end
  end

  -- Detalle del día seleccionado
  local sy, sm, sd = calSelDate:match("^(%d%d%d%d)%-(%d%d)%-(%d%d)$")
  local selTitle = calSelDate
  if sy then
    local sdt = os.date("*t", os.time({ year = tonumber(sy), month = tonumber(sm), day = tonumber(sd), hour = 12 }))
    selTitle = string.format("%s %d %s", WDAYS_ES[sdt.wday] or "", tonumber(sd), MONTHS_ES[tonumber(sm)]:sub(1, 3):lower())
  end

  local dayItems = {}
  for _, ev in gcalEvents do
    if ev.date == calSelDate then
      table.insert(dayItems, { kind = "evt", time = tostring(ev.time or ""), text = tostring(ev.summary or "Evento") })
    end
  end
  for _, t in todos do
    local d = tostring(t.due_date or "")
    if d == "" and not t.done then d = todayStr end
    if d == calSelDate then
      table.insert(dayItems, { kind = "todo", done = t.done, text = tostring(t.text or "") })
    end
  end

  local perPage = 3
  local maxP = math.max(1, math.ceil(#dayItems / perPage))
  if calDayPage > maxP then calDayPage = maxP end
  local sIdx = (calDayPage - 1) * perPage + 1
  local itemRows = {}
  for i = sIdx, math.min(#dayItems, sIdx + perPage - 1) do
    local it = dayItems[i]
    if it.kind == "evt" then
      table.insert(itemRows, ui.row({ height = 20, paddingH = 5, gap = 5, radius = 6, fill = "#a78bfa22", border = "#a78bfa44", borderWidth = 1, align = "center" }, {
        ui.label({ text = it.time == "Todo el día" and "Día" or trunc(it.time, 5), fontSize = 9, fontWeight = "bold", color = "#c4b5fd" }),
        ui.label({ text = trunc(it.text, 24), fontSize = 10, color = "#ede9fe", flexGrow = 1 }),
      }))
    else
      table.insert(itemRows, ui.row({ height = 20, paddingH = 5, gap = 5, radius = 6, fill = "#28b6f618", border = "#28b6f644", borderWidth = 1, align = "center" }, {
        ui.box({ width = 5, height = 5, radius = 3, fill = it.done and "#22c55e" or "#38bdf8" }),
        ui.label({ text = trunc(it.text, 26), fontSize = 10, color = it.done and "#64748b" or "#e0f2fe", flexGrow = 1 }),
      }))
    end
  end
  if #itemRows == 0 then
    table.insert(itemRows, ui.label({ text = "Sin tareas ni eventos", fontSize = 10, color = "#64748b" }))
  end

  local gcalOn = noctalia.state.get("cfg_gcal_enabled") == true
  local gcalCfg = noctalia.state.get("gcal_configured") == true

  return ui.row({ gap = 8, flexGrow = 1 }, {
    ui.column({ width = leftW, height = 126, paddingH = 8, paddingV = 6, gap = 2, radius = 14, fill = "#12151cff", border = "#ffffff18", borderWidth = 1 }, {
      ui.row({ height = 18, justify = "space_between", align = "center" }, {
        ui.button({ glyph = "chevron-left", glyphSize = 10, controlSize = "sm", variant = "ghost", onClick = function()
          calMonth -= 1
          if calMonth < 1 then calMonth = 12; calYear -= 1 end
          render()
        end }),
        ui.label({ text = (MONTHS_ES[calMonth] or "") .. " " .. tostring(calYear), fontSize = 10, fontWeight = "bold", color = "#f8fafc" }),
        ui.button({ glyph = "chevron-right", glyphSize = 10, controlSize = "sm", variant = "ghost", onClick = function()
          calMonth += 1
          if calMonth > 12 then calMonth = 1; calYear += 1 end
          render()
        end }),
      }),
      ui.box({ width = 1, height = 2 }),
      ui.row({ justify = "space_between", align = "center" }, hdrCells),
      ui.column({ gap = 1, flexGrow = 1, justify = "center" }, weekRows),
    }),
    ui.column({ width = rightW, height = 126, paddingH = 9, paddingV = 7, gap = 4, radius = 14, fill = "#12151cff", border = "#ffffff18", borderWidth = 1 }, {
      ui.row({ height = 20, justify = "space_between", align = "center" }, {
        ui.label({ text = selTitle, fontSize = 11, fontWeight = "bold", color = "#f8fafc" }),
        ui.row({ gap = 2, align = "center" }, {
          ui.button({ text = "Hoy", controlSize = "sm", variant = "ghost", onClick = function()
            local t = os.date("*t")
            calYear = t.year; calMonth = t.month; calSelDate = todayStr; calDayPage = 1; render()
          end }),
          gcalOn and gcalCfg and ui.button({ glyph = "refresh", glyphSize = 10, controlSize = "sm", variant = "ghost", tooltip = "Sincronizar Google Calendar", onClick = function() sendService("gcal-sync", "") end })
            or ui.button({ glyph = "calendar-plus", glyphSize = 10, controlSize = "sm", variant = "ghost", tooltip = "Configurar Google Calendar .ics", onClick = function() activeTab = "settings"; settingsSub = "gcal"; sendService("gcal-status", ""); triggerTabAnim(); render() end }),
        }),
      }),
      ui.column({ gap = 3, flexGrow = 1 }, itemRows),
      ui.row({ height = 14, justify = "space_between", align = "center" }, {
        ui.row({ gap = 6, align = "center" }, {
          ui.row({ gap = 3, align = "center" }, {
            ui.box({ width = 5, height = 5, radius = 3, fill = "#38bdf8" }),
            ui.label({ text = "Todo", fontSize = 8, color = "#94a3b8" }),
          }),
          ui.row({ gap = 3, align = "center" }, {
            ui.box({ width = 5, height = 5, radius = 3, fill = "#a78bfa" }),
            ui.label({ text = gcalCfg and "GCal" or "GCal off", fontSize = 8, color = "#94a3b8" }),
          }),
        }),
        maxP > 1 and ui.row({ gap = 2, align = "center" }, {
          ui.button({ glyph = "chevron-left", glyphSize = 9, controlSize = "sm", variant = "ghost", onClick = function() if calDayPage > 1 then calDayPage -= 1; render() end end }),
          ui.label({ text = calDayPage .. "/" .. maxP, fontSize = 8, color = "#64748b" }),
          ui.button({ glyph = "chevron-right", glyphSize = 9, controlSize = "sm", variant = "ghost", onClick = function() if calDayPage < maxP then calDayPage += 1; render() end end }),
        }) or ui.label({ text = trunc(tostring(noctalia.state.get("gcal_last_sync") or ""), 8), fontSize = 8, color = "#64748b" }),
      }),
    }),
  })
end

local function renderWidgets(cardW)
  local slotA = tostring(noctalia.state.get("cfg_widget_a") or "system")
  local slotB = tostring(noctalia.state.get("cfg_widget_b") or "water")
  if slotA == "week" then slotA = "system" end
  if slotB == "week" then slotB = "system" end
  return ui.row({ gap = 10, flexGrow = 1 }, {
    renderWidgetCard(slotA, cardW, "a"),
    renderWidgetCard(slotB, cardW, "b"),
  })
end

local function renderShelfAndClip(cardW)
  local perPage = 2
  local sMax = math.max(1, math.ceil(#shelf / perPage))
  if shelfPage > sMax then shelfPage = sMax end
  local sStart = (shelfPage - 1) * perPage + 1
  local sRows = {}
  for i = sStart, math.min(#shelf, sStart + perPage - 1) do
    local it = shelf[i]
    table.insert(sRows, ui.row({ key = "sh-" .. tostring(it.id), gap = 4, align = "center", height = 22 }, {
      ui.glyph({ name = "file", size = 11, color = "#38bdf8" }),
      ui.label({ text = trunc(it.name, 16) .. " · " .. tostring(it.size or ""), fontSize = 10, color = "#e2e8f0", flexGrow = 1 }),
      ui.button({ glyph = "external-link", glyphSize = 10, variant = "ghost", onClick = function() sendService("shelf-open", it.path) end }),
      ui.button({ glyph = "x", glyphSize = 10, variant = "ghost", onClick = function() sendService("shelf-remove", it.id) end }),
    }))
  end
  if #sRows == 0 then
    table.insert(sRows, ui.label({ text = "Copia una ruta y pulsa + Archivo", fontSize = 10, color = "#64748b" }))
  end

  local clipBin = getHome() .. "/.local/bin/nusa-clip"
  local cMax = math.max(1, math.ceil(#clipItems / perPage))
  if clipPage > cMax then clipPage = cMax end
  local cStart = (clipPage - 1) * perPage + 1
  local cRows = {}
  for i = cStart, math.min(#clipItems, cStart + perPage - 1) do
    local it = clipItems[i]
    local idStr = tostring(it.id)
    table.insert(cRows, ui.row({ key = "cp-" .. idStr, gap = 3, align = "center", height = 22 }, {
      ui.glyph({ name = it.kind == "image" and "photo" or (it.pinned and "pin" or "clipboard-text"), size = 11, color = it.pinned and "#00e5ff" or "#94a3b8" }),
      ui.label({ text = trunc(it.preview, 18), fontSize = 10, color = "#e2e8f0", flexGrow = 1 }),
      ui.button({ glyph = "copy", glyphSize = 10, variant = "ghost", onClick = function() noctalia.runAsync({ clipBin, "copy", idStr }) end }),
      ui.button({ glyph = it.pinned and "pinned-off" or "pin", glyphSize = 10, variant = "ghost", onClick = function() noctalia.runAsync({ clipBin, it.pinned and "unpin" or "pin", idStr }, function() refreshClip(clipQuery) end) end }),
      ui.button({ glyph = "trash", glyphSize = 10, variant = "ghost", onClick = function() noctalia.runAsync({ clipBin, "delete", idStr }, function() refreshClip(clipQuery) end) end }),
    }))
  end
  if #cRows == 0 then
    table.insert(cRows, ui.label({ text = "Sin coincidencias", fontSize = 10, color = "#64748b" }))
  end

  return ui.row({ gap = 10, flexGrow = 1 }, {
    darkCard(cardW, 126, {
      ui.row({ justify = "space_between", align = "center" }, {
        ui.label({ text = "SHELF", fontSize = 9, fontWeight = "bold", color = "#6b7280" }),
        ui.button({ text = "Archivo", glyph = "plus", glyphSize = 10, variant = "ghost", onClick = function() sendService("shelf-add-clip", "") end }),
      }),
      ui.column({ gap = 2, flexGrow = 1 }, sRows),
      ui.row({ justify = "space_between", align = "center" }, {
        ui.label({ text = string.format("Pág %d/%d", shelfPage, sMax), fontSize = 9, color = "#64748b" }),
        ui.row({ gap = 2 }, {
          ui.button({ glyph = "chevron-left", glyphSize = 10, variant = "ghost", onClick = function() if shelfPage > 1 then shelfPage -= 1; render() end end }),
          ui.button({ glyph = "chevron-right", glyphSize = 10, variant = "ghost", onClick = function() if shelfPage < sMax then shelfPage += 1; render() end end }),
        }),
      }),
    }),
    darkCard(cardW, 126, {
      ui.row({ gap = 4, align = "center" }, {
        ui.input({
          key = "v3-clip-q-" .. tostring(clipInputKey),
          placeholder = "Buscar clip…",
          flexGrow = 1,
          onChange = function(val) clipQuery = val; refreshClip(val) end,
        }),
        ui.button({ glyph = "trash", glyphSize = 10, variant = "ghost", tooltip = "Limpiar no fijados", onClick = function() sendService("clip-clear-unpinned", "") end }),
      }),
      ui.column({ gap = 2, flexGrow = 1 }, cRows),
      ui.row({ justify = "space_between", align = "center" }, {
        ui.label({ text = string.format("Pág %d/%d", clipPage, cMax), fontSize = 9, color = "#64748b" }),
        ui.row({ gap = 2 }, {
          ui.button({ glyph = "chevron-left", glyphSize = 10, variant = "ghost", onClick = function() if clipPage > 1 then clipPage -= 1; render() end end }),
          ui.button({ glyph = "chevron-right", glyphSize = 10, variant = "ghost", onClick = function() if clipPage < cMax then clipPage += 1; render() end end }),
        }),
      }),
    }),
  })
end

local function renderAsk()
  local chunkSize = 120
  local cleanOut = tostring(aiOutput or ""):gsub("[\r\n]+", " ")
  local maxPage = math.max(1, math.ceil(#cleanOut / chunkSize))
  if askPage > maxPage then askPage = maxPage end
  local slice = cleanOut:sub((askPage - 1) * chunkSize + 1, askPage * chunkSize)

  return ui.column({ gap = 6, flexGrow = 1 }, {
    ui.row({ gap = 5, align = "center" }, {
      ui.button({ text = "Ask", variant = askMode == "ask" and "primary" or "ghost", onClick = function() askMode = "ask"; render() end }),
      ui.button({ text = "Translate", variant = askMode == "translate" and "primary" or "ghost", onClick = function() askMode = "translate"; render() end }),
      ui.button({ text = "OCR", glyph = "scan", glyphSize = 11, variant = "ghost", onClick = function() sendService("ocr", "") end }),
      ui.label({ text = aiSource ~= "" and ("· " .. aiSource) or "· Needle 3", fontSize = 10, color = "#38bdf8", flexGrow = 1 }),
      ui.button({ glyph = "copy", glyphSize = 11, variant = "ghost", tooltip = "Copiar completo", onClick = function() noctalia.copyToClipboard(aiOutput, "text/plain") end }),
    }),
    ui.input({
      key = "v3-ask-in",
      placeholder = askMode == "translate" and "Texto a traducir (auto ES ↔ EN)…" or "Ej: 'registra 250ml', '100usd to cop=', o pregunta…",
      onSubmit = function(val)
        local quick, src = evalQuick(val)
        if quick then
          aiOutput = quick; aiSource = src; askPage = 1
          noctalia.copyToClipboard(quick, "text/plain"); render(); return
        end
        local prompt = askMode == "translate" and ("Translate cleanly (detect source language, Spanish <-> English): " .. val) or val
        aiOutput = "Consultando nusa-ai-router…"; aiSource = "router"; askPage = 1; render()
        local thr = tostring(noctalia.state.get("cfg_ai_threshold") or "0.85")
        noctalia.runAsync({ "env", "NUSA_AI_THRESHOLD=" .. thr, getHome() .. "/.local/bin/nusa-ai-router", "route", prompt }, function(res)
          local parsed = noctalia.json.decode(res.stdout or "")
          if parsed and parsed.reply then aiOutput = tostring(parsed.reply); aiSource = tostring(parsed.route or "local")
          else aiOutput = tostring(res.stdout or "Sin respuesta"); aiSource = "router" end
          askPage = 1; render()
        end)
      end,
    }),
    ui.row({ height = 54, padding = 8, gap = 6, radius = 10, fill = "#12151cff", border = "#ffffff12", borderWidth = 1, align = "center" }, {
      ui.label({ text = slice, fontSize = 11, color = "#e2e8f0", flexGrow = 1 }),
      maxPage > 1 and ui.row({ gap = 2 }, {
        ui.button({ glyph = "chevron-left", glyphSize = 10, variant = "ghost", onClick = function() if askPage > 1 then askPage -= 1; render() end end }),
        ui.label({ text = askPage .. "/" .. maxPage, fontSize = 9, color = "#64748b" }),
        ui.button({ glyph = "chevron-right", glyphSize = 10, variant = "ghost", onClick = function() if askPage < maxPage then askPage += 1; render() end end }),
      }) or ui.box({ width = 1, height = 1 }),
    }),
  })
end

local function renderSettings()
  local switcher = ui.row({ key = "cfg-switcher", gap = 4, align = "center" }, {
    ui.button({ key = "cfg-tab-water", text = "Agua", controlSize = "sm", variant = settingsSub == "water" and "primary" or "ghost", onClick = function() settingsSub = "water"; render() end }),
    ui.button({ key = "cfg-tab-gcal", text = "GCal", controlSize = "sm", variant = settingsSub == "gcal" and "primary" or "ghost", onClick = function() settingsSub = "gcal"; sendService("gcal-status", ""); render() end }),
    ui.button({ key = "cfg-tab-key", text = "API Key", controlSize = "sm", variant = settingsSub == "key" and "primary" or "ghost", onClick = function() settingsSub = "key"; refreshSecretStatus(); render() end }),
    ui.button({ key = "cfg-tab-notch", text = "Notch", controlSize = "sm", variant = settingsSub == "notch" and "primary" or "ghost", onClick = function() settingsSub = "notch"; render() end }),
  })

  if settingsSub == "water" then
    local curB = tonumber(noctalia.state.get("cfg_water_bottle")) or 750
    local curS = tonumber(noctalia.state.get("cfg_water_sip")) or 250
    local curI = tonumber(noctalia.state.get("cfg_water_interval")) or 25
    return ui.column({ key = "cfg-body-water", gap = 4, flexGrow = 1 }, {
      switcher,
      ui.row({ key = "cfg-w-bottle", gap = 4, align = "center", justify = "start" }, {
        ui.label({ key = "cfg-lbl-b", text = "Termo:", fontSize = 10, color = "#94a3b8" }),
        ui.button({ key = "cfg-b-500", text = "500", controlSize = "sm", variant = curB == 500 and "primary" or "ghost", onClick = function() setPref("water_bottle_ml", 500) end }),
        ui.button({ key = "cfg-b-750", text = "750", controlSize = "sm", variant = curB == 750 and "primary" or "ghost", onClick = function() setPref("water_bottle_ml", 750) end }),
        ui.button({ key = "cfg-b-1000", text = "1L", controlSize = "sm", variant = curB == 1000 and "primary" or "ghost", onClick = function() setPref("water_bottle_ml", 1000) end }),
        ui.button({ key = "cfg-b-1500", text = "1.5L", controlSize = "sm", variant = curB == 1500 and "primary" or "ghost", onClick = function() setPref("water_bottle_ml", 1500) end }),
      }),
      ui.row({ key = "cfg-w-sip", gap = 4, align = "center", justify = "start" }, {
        ui.label({ key = "cfg-lbl-s", text = "Toma: ", fontSize = 10, color = "#94a3b8" }),
        ui.button({ key = "cfg-s-150", text = "150", controlSize = "sm", variant = curS == 150 and "primary" or "ghost", onClick = function() setPref("water_sip_ml", 150) end }),
        ui.button({ key = "cfg-s-200", text = "200", controlSize = "sm", variant = curS == 200 and "primary" or "ghost", onClick = function() setPref("water_sip_ml", 200) end }),
        ui.button({ key = "cfg-s-250", text = "250", controlSize = "sm", variant = curS == 250 and "primary" or "ghost", onClick = function() setPref("water_sip_ml", 250) end }),
        ui.button({ key = "cfg-s-300", text = "300", controlSize = "sm", variant = curS == 300 and "primary" or "ghost", onClick = function() setPref("water_sip_ml", 300) end }),
      }),
      ui.row({ key = "cfg-w-int", gap = 4, align = "center", justify = "start" }, {
        ui.label({ key = "cfg-lbl-i", text = "Cada: ", fontSize = 10, color = "#94a3b8" }),
        ui.button({ key = "cfg-i-15", text = "15m", controlSize = "sm", variant = curI == 15 and "primary" or "ghost", onClick = function() setPref("water_interval_min", 15) end }),
        ui.button({ key = "cfg-i-25", text = "25m", controlSize = "sm", variant = curI == 25 and "primary" or "ghost", onClick = function() setPref("water_interval_min", 25) end }),
        ui.button({ key = "cfg-i-35", text = "35m", controlSize = "sm", variant = curI == 35 and "primary" or "ghost", onClick = function() setPref("water_interval_min", 35) end }),
        ui.button({ key = "cfg-i-test", text = "Probar", glyph = "bell", glyphSize = 11, controlSize = "sm", variant = "ghost", onClick = function() sendService("water-test-notify", "") end }),
      }),
    })
  elseif settingsSub == "gcal" then
    local gStatus = tostring(noctalia.state.get("gcal_status") or "Sin URL .ics configurada")
    local gOn = noctalia.state.get("cfg_gcal_enabled") == true
    return ui.column({ gap = 6, flexGrow = 1 }, {
      switcher,
      ui.label({ text = "Google Calendar (.ics en Secret Service) · " .. trunc(gStatus, 34), fontSize = 10, color = "#94a3b8" }),
      ui.input({
        key = "v3-gcal-ics-" .. tostring(gcalInputKey),
        password = true,
        placeholder = "Pega URL secreta .ics (https://calendar.google.com/…)",
        onChange = function(val) gcalDraft = val end,
        onSubmit = function(val) gcalDraft = val; saveGcalUrl() end,
      }),
      ui.row({ gap = 5, align = "center" }, {
        ui.button({ text = "Guardar", glyph = "lock", glyphSize = 10, controlSize = "sm", variant = "primary", onClick = saveGcalUrl }),
        ui.button({ text = "Sinc.", glyph = "refresh", glyphSize = 10, controlSize = "sm", variant = "ghost", onClick = function() sendService("gcal-sync", "") end }),
        ui.button({ text = gOn and "ON" or "OFF", controlSize = "sm", variant = gOn and "primary" or "ghost", onClick = function() setPref("enable_google_calendar", gOn and "false" or "true") end }),
        ui.button({ text = "Borrar", glyph = "trash", glyphSize = 10, controlSize = "sm", variant = "ghost", onClick = function() sendService("gcal-clear", "") end }),
      }),
    })
  elseif settingsSub == "notch" then
    local sz = tostring(noctalia.state.get("cfg_notch_size") or "medium")
    local glass = noctalia.state.get("cfg_notch_glass") == true
    local mascot = noctalia.state.get("cfg_mascot") == true
    return ui.column({ gap = 8, flexGrow = 1 }, {
      switcher,
      ui.row({ gap = 6, align = "center" }, {
        ui.label({ text = "Tamaño:", fontSize = 11, color = "#94a3b8" }),
        ui.button({ text = "S", variant = sz == "small" and "primary" or "ghost", onClick = function() setPref("notch_size", "small") end }),
        ui.button({ text = "M", variant = sz == "medium" and "primary" or "ghost", onClick = function() setPref("notch_size", "medium") end }),
        ui.button({ text = "L", variant = sz == "large" and "primary" or "ghost", onClick = function() setPref("notch_size", "large") end }),
      }),
      ui.row({ gap = 6, align = "center" }, {
        ui.button({ text = glass and "Glass: ON" or "Glass: OFF", variant = glass and "primary" or "ghost", onClick = function() setPref("notch_glass", glass and "false" or "true") end }),
        ui.button({ text = mascot and "Mascota: ON" or "Mascota: OFF", variant = mascot and "primary" or "ghost", onClick = function() setPref("enable_mascot", mascot and "false" or "true") end }),
        ui.button({ text = "Widgets", variant = "ghost", onClick = function() activeTab = "widgets"; triggerTabAnim(); render() end }),
      }),
    })
  end

  return ui.column({ gap = 6, flexGrow = 1 }, {
    switcher,
    ui.label({ text = secretStatus, fontSize = 10, color = "#94a3b8" }),
    ui.input({
      key = "v3-gemini-key-" .. tostring(keyInputKey),
      password = true,
      placeholder = "Pega tu GEMINI_API_KEY (oculta)…",
      onChange = function(val) secretDraft = val end,
      onSubmit = function(val) secretDraft = val; saveSecretKey() end,
    }),
    ui.row({ gap = 6, align = "center" }, {
      ui.button({ text = "Guardar", glyph = "lock", glyphSize = 11, variant = "primary", onClick = saveSecretKey }),
      ui.button({ text = "Probar", glyph = "check", glyphSize = 11, variant = "ghost", onClick = testSecretKey }),
      ui.button({ text = "Borrar", glyph = "trash", glyphSize = 11, variant = "ghost", onClick = deleteSecretKey }),
      ui.label({ text = trunc(secretMsg, 32), fontSize = 10, color = "#7dd3fc", flexGrow = 1 }),
    }),
  })
end

function render()
  syncState()
  local w, h, cardW = getDims()
  local body
  if activeTab == "calendar" then body = renderCalendar(w)
  elseif activeTab == "focus" then body = renderFocus(w)
  elseif activeTab == "water" then body = renderWater(w)
  elseif activeTab == "todo" then body = renderTodo(cardW)
  elseif activeTab == "widgets" then body = renderWidgets(cardW)
  elseif activeTab == "shelf" then body = renderShelfAndClip(cardW)
  elseif activeTab == "ask" then body = renderAsk()
  elseif activeTab == "settings" then body = renderSettings()
  else body = renderMedia(w) end

  layer.render(ui.column({
    key = "v3-card-expanded",
    width = w,
    height = h,
    padding = 12,
    gap = 8,
    radius = 20,
    opacity = shellAlpha,
    fill = getShellFill(),
    border = "#ffffff20",
    borderWidth = 1,
  }, {
    ui.row({ height = 28, justify = "space_between", align = "center", gap = 4 }, {
      ui.row({ gap = 2, align = "center" }, {
        tabBtn("media", "music", "Media & Letras"),
        tabBtn("calendar", "calendar", "Calendario mensual"),
        tabBtn("focus", "clock", "Pomodoro"),
        tabBtn("water", "droplet", "Agua & Termo"),
        tabBtn("todo", "checkbox", "Todo"),
        tabBtn("widgets", "layout-grid", "Widgets"),
        tabBtn("shelf", "folders", "Shelf & Clip"),
        tabBtn("ask", "sparkles", "Ask & Translate"),
        tabBtn("settings", "settings", "Ajustes"),
      }),
      ui.row({ gap = 5, align = "center" }, {
        ui.label({ text = os.date("%a %H:%M"), fontSize = 10, color = "#94a3b8" }),
        ui.button({ glyph = pinned and "pinned-off" or "pin", glyphSize = 12, variant = pinned and "primary" or "ghost", onClick = function() pinned = not pinned; noctalia.state.set("notch_pinned", pinned); render() end }),
        ui.button({ glyph = "chevron-up", glyphSize = 12, variant = "ghost", onClick = function() sendService("notch-close", "") end }),
      }),
    }),
    ui.column({ flexGrow = 1, opacity = tabAlpha }, { body }),
  }))
end

noctalia.state.watch("water_ml", function() render() end)
noctalia.state.watch("water_bottle_rem", function() if activeTab == "water" or activeTab == "widgets" then render() end end)
noctalia.state.watch("water_next_in_sec", function() if activeTab == "water" or activeTab == "widgets" then render() end end)
noctalia.state.watch("pomo_remaining", function() if activeTab == "focus" then render() end end)
noctalia.state.watch("todos_json", function() if activeTab == "todo" or activeTab == "calendar" or activeTab == "widgets" then render() end end)
noctalia.state.watch("gcal_events_json", function() if activeTab == "calendar" then render() end end)
noctalia.state.watch("gcal_status", function() if activeTab == "settings" or activeTab == "calendar" then render() end end)
noctalia.state.watch("gcal_configured", function() if activeTab == "settings" or activeTab == "calendar" then render() end end)
noctalia.state.watch("cfg_gcal_enabled", function() if activeTab == "settings" or activeTab == "calendar" then render() end end)
noctalia.state.watch("sys_json", function() if activeTab == "widgets" then render() end end)
noctalia.state.watch("shelf_json", function() if activeTab == "shelf" then render() end end)
noctalia.state.watch("media_json", function() if activeTab == "media" then render() end end)
noctalia.state.watch("media_lyric", function() if activeTab == "media" then render() end end)
noctalia.state.watch("weather_json", function() if activeTab == "media" then render() end end)
noctalia.state.watch("battery_json", function() if activeTab == "widgets" then render() end end)
noctalia.state.watch("cfg_notch_size", function() render() end)
noctalia.state.watch("cfg_notch_glass", function() render() end)
noctalia.state.watch("cfg_mascot", function() render() end)
noctalia.state.watch("cfg_widget_a", function() if activeTab == "widgets" then render() end end)
noctalia.state.watch("cfg_widget_b", function() if activeTab == "widgets" then render() end end)
noctalia.state.watch("cfg_water_bottle", function() if activeTab == "water" or activeTab == "settings" then render() end end)
noctalia.state.watch("cfg_water_sip", function() if activeTab == "water" or activeTab == "settings" then render() end end)
noctalia.state.watch("cfg_water_interval", function() if activeTab == "water" or activeTab == "settings" then render() end end)

noctalia.state.watch("last_todo_id", function(v)
  local id = tostring(v or "")
  if id ~= "" then
    newTodoId = id; newTodoAlpha = 0.35; todoAnimMs = 1; todoPage = 1; kickFrameTick()
  end
end)

noctalia.state.watch("notch_cmd_seq", function()
  local cmd = tostring(noctalia.state.get("notch_cmd") or "")
  if cmd == "closing" then shellAnimMode = "out"; shellAnimMs = 1; kickFrameTick()
  elseif cmd == "cancel-close" then shellAnimMode = "in"; shellAnimMs = 60; kickFrameTick()
  elseif cmd == "clip-refresh" then refreshClip(clipQuery)
  elseif cmd == "pin" then pinned = noctalia.state.get("notch_pinned") == true; render()
  elseif cmd:sub(1, 4) == "tab:" then
    activeTab = cmd:sub(5)
    pinned = noctalia.state.get("notch_pinned") == true
    triggerTabAnim()
    if activeTab == "shelf" then refreshClip(clipQuery)
    elseif activeTab == "settings" then refreshSecretStatus() end
    render()
  end
end)

if activeTab == "shelf" then refreshClip(clipQuery)
elseif activeTab == "settings" then refreshSecretStatus() end
render()
