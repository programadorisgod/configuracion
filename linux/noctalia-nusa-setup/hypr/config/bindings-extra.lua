-- Extras portados selectivamente desde programadorisgod/omarchy-hyde-blue y accesos de Nusa Notch
-- Sin pisar los atajos actuales de CachyOS Noctalia (SUPER+Q cerrar, SUPER+Space launcher, SUPER+V clipboard, SUPER+T editor)

hl.bind("SUPER + ALT + Return", hl.dsp.exec_cmd("uwsm app -- " .. TERMINAL .. " --class floating-term"))
hl.bind("SUPER + O",            hl.dsp.window.pin())
hl.bind("SUPER + SHIFT + P",    hl.dsp.exec_cmd(os.getenv("HOME") .. "/.local/bin/toggle-perf-mode.sh toggle"))

-- Nusa Notch (abre/fija el [[layer]] hover-expandable centrado arriba)
hl.bind("SUPER + N",            hl.dsp.exec_cmd("noctalia msg plugin programadorisgod/nusa-notch:nusa-service all notch-toggle ''"))
hl.bind("SUPER + ALT + T",      hl.dsp.exec_cmd("noctalia msg plugin programadorisgod/nusa-notch:nusa-service all ocr ''"))

-- Captura de región garantizada (además de Print)
hl.bind("SUPER + ALT + S",      hl.dsp.exec_cmd("noctalia msg screenshot-region"))
hl.bind("code:107",             hl.dsp.exec_cmd("noctalia msg screenshot-region"))
