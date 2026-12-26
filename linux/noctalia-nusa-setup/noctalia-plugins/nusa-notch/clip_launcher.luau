--!nonstrict
-- Proveedor de launcher /clip conectado al daemon ultra-ligero en Rust (nusa-clip)

function onQuery(query)
  local q = noctalia.string.trim(query or "")
  local argv = { (noctalia.getenv("HOME") or "") .. "/.local/bin/nusa-clip", "list", "--limit", "25" }
  if q ~= "" then
    table.insert(argv, "--query")
    table.insert(argv, q)
  end
  noctalia.runAsync(argv, function(res)
    if res.exitCode ~= 0 then
      launcher.setResults(query, {
        { id = "", title = "nusa-clip no disponible", subtitle = "Verifica systemctl --user status nusa-clipd", glyph = "alert-triangle" },
      })
      return
    end
    local parsed = noctalia.json.decode(res.stdout)
    local rows = {}
    if parsed and parsed.ok and type(parsed.items) == "table" then
      for _, it in parsed.items do
        local prefix = it.pinned and "[PIN] " or ""
        table.insert(rows, {
          id = tostring(it.id),
          title = prefix .. tostring(it.preview or ""),
          subtitle = tostring(it.kind or "text") .. " · " .. tostring(it.byte_len or 0) .. " B — Enter para copiar",
          glyph = it.kind == "image" and "photo" or (it.pinned and "pin" or "clipboard-text"),
        })
      end
    end
    if #rows == 0 then
      rows[1] = { id = "", title = "Sin coincidencias", subtitle = "Historial de nusa-clip", glyph = "mood-empty" }
    end
    launcher.setResults(query, rows)
  end)
end

function onActivate(id)
  if id == "" then
    return
  end
  local clipBin = (noctalia.getenv("HOME") or "") .. "/.local/bin/nusa-clip"
  noctalia.runAsync({ clipBin, "copy", id }, function(res)
    if res.exitCode == 0 then
      noctalia.notify("nusa-clip", "Copiado al portapapeles.")
    else
      noctalia.notifyError("nusa-clip", "No se pudo copiar el elemento #" .. id)
    end
  end)
end
