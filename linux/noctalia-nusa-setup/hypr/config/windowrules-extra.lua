-- Reglas de ventanas flotantes híbridas (portadas desde omarchy-hyde-blue para Hyprland 0.57 Lua)

hl.window_rule({
    name   = "nusa-floating-terminal",
    match  = { class = "^(floating-term)$" },
    float  = true,
    center = true,
    size   = { 950, 600 },
})

hl.window_rule({
    name   = "nusa-floating-file-managers",
    match  = { class = "^(org\\.gnome\\.Nautilus|nautilus|thunar)$" },
    float  = true,
    center = true,
    size   = { 1000, 650 },
})

hl.window_rule({
    name   = "nusa-floating-dialogs",
    match  = { class = "^(pavucontrol|org\\.pulseaudio\\.pavucontrol|blueman-manager|nm-connection-editor|org\\.gnome\\.Calculator|qalculate-gtk)$" },
    float  = true,
    center = true,
    size   = { 750, 520 },
})

hl.window_rule({
    name   = "nusa-floating-media-viewers",
    match  = { class = "^(imv|eog|org\\.gnome\\.Loupe|mpv|vlc)$" },
    float  = true,
    center = true,
    size   = { 960, 600 },
})

-- Animación nativa de compositor para Nusa Notch (60 FPS GPU, 0% CPU en reposo)
hl.layer_rule({
    name      = "nusa-notch-expanded-motion",
    match     = { namespace = "^noctalia-plugin:programadorisgod/nusa-notch:notch_expanded$" },
    no_anim   = false,
    animation = "slide top",
})
