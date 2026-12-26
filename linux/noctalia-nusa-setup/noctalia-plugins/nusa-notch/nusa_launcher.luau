--!nonstrict
-- Proveedor de launcher /nusa: comandos rápidos locales (agua, pomodoro, math/divisas) o router AI (Needle 3 → Gemini)

local function sendService(ev, payload)
  noctalia.runAsync({ "noctalia", "msg", "plugin", "programadorisgod/nusa-notch:nusa-service", "all", ev, tostring(payload or "") })
end

local function evalSimpleMath(expr)
  local clean = expr:gsub("=%s*$", "")
  if not clean:match("^[%d%s%+%-%*/%(%)%.%^]+$") then
    return nil
  end
  local fn = load("return " .. clean)
  if not fn then
    return nil
  end
  local ok, val = pcall(fn)
  if ok and type(val) == "number" and val == val then
    return tostring(val)
  end
  return nil
end

local function evalCurrency(expr)
  local amountStr, fromCur, toCur = expr:match("^([%d%.]+)%s*([a-zA-Z]+)%s+to%s+([a-zA-Z]+)%s*=?$")
  if not amountStr then
    return nil
  end
  local raw = noctalia.state.get("fx_json")
  local fx = raw and noctalia.json.decode(raw)
  if not fx or not fx.rates then
    return nil
  end
  local fromRate = fx.rates[fromCur:upper()]
  local toRate = fx.rates[toCur:upper()]
  local amt = tonumber(amountStr)
  if not amt or not fromRate or not toRate then
    return nil
  end
  local result = (amt / fromRate) * toRate
  return string.format("%.2f %s = %.2f %s", amt, fromCur:upper(), result, toCur:upper())
end

function onQuery(query)
  local q = noctalia.string.trim(query or "")
  local rows = {}

  if q == "" then
    rows = {
      { id = "water:250", title = "+250 ml agua", subtitle = "Registrar vaso de agua en Nusa Notch", glyph = "droplet" },
      { id = "pomo:25", title = "Iniciar Pomodoro (25 min)", subtitle = "Arranca sesión de foco en el notch", glyph = "clock" },
      { id = "ocr:", title = "Smart OCR", subtitle = "Capturar texto de pantalla offline (grim+slurp+tesseract)", glyph = "scan" },
      { id = "open:", title = "Abrir Nusa Notch", subtitle = "Desplegar panel completo", glyph = "layout-navbar" },
    }
    launcher.setResults(query, rows)
    return
  end

  local fxRes = evalCurrency(q)
  if fxRes then
    table.insert(rows, { id = "copy:" .. fxRes, title = fxRes, subtitle = "Enter para copiar resultado", glyph = "currency-dollar" })
  end

  local mathRes = evalSimpleMath(q)
  if mathRes then
    table.insert(rows, { id = "copy:" .. mathRes, title = "= " .. mathRes, subtitle = "Cálculo instantáneo — Enter para copiar", glyph = "calculator" })
  end

  local ml = q:lower():match("(%d+)%s*ml")
  if ml then
    table.insert(rows, { id = "water:" .. ml, title = "Registrar +" .. ml .. " ml de agua", subtitle = "Water tracker local", glyph = "droplet" })
  end

  table.insert(rows, { id = "ai:" .. q, title = "Ask Nusa: " .. q, subtitle = "Router híbrido: Cactus Needle 3 → Gemini BYOK", glyph = "sparkles" })
  launcher.setResults(query, rows)
end

function onActivate(id)
  local kind, val = id:match("^(%w+):(.*)$")
  if kind == "water" then
    sendService("water-add", val)
  elseif kind == "pomo" then
    sendService("pomo-start", val)
  elseif kind == "ocr" then
    sendService("ocr", "")
  elseif kind == "open" then
    noctalia.togglePanel("programadorisgod/nusa-notch:island")
  elseif kind == "copy" then
    noctalia.copyToClipboard(val, "text/plain")
    noctalia.notify("Nusa", "Copiado: " .. val)
  elseif kind == "ai" then
    local router = (noctalia.getenv("HOME") or "") .. "/.local/bin/nusa-ai-router"
    noctalia.runAsync({ router, "route", val }, function(res)
      if res.exitCode == 0 then
        noctalia.notify("Ask Nusa", noctalia.string.trim(res.stdout))
      else
        noctalia.notifyError("Ask Nusa", "Router IA aún no configurado (~/.local/bin/nusa-ai-router).")
      end
    end)
  end
end
