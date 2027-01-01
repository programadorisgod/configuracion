-- Reglas de ventanas flotantes híbridas para CachyOS + Hyprland 0.57 Lua

hl.window_rule({
    name   = "floating-terminal",
    match  = { class = "^(floating-term)$" },
    float  = true,
    center = true,
    size   = { 950, 600 },
})

hl.window_rule({
    name   = "floating-file-managers",
    match  = { class = "^(org\\.gnome\\.Nautilus|nautilus|thunar)$" },
    float  = true,
    center = true,
    size   = { 1000, 650 },
})

hl.window_rule({
    name   = "floating-dialogs",
    match  = { class = "^(pavucontrol|org\\.pulseaudio\\.pavucontrol|blueman-manager|nm-connection-editor|org\\.gnome\\.Calculator|qalculate-gtk)$" },
    float  = true,
    center = true,
    size   = { 750, 520 },
})

hl.window_rule({
    name   = "floating-media-viewers",
    match  = { class = "^(imv|eog|org\\.gnome\\.Loupe|mpv|vlc)$" },
    float  = true,
    center = true,
    size   = { 960, 600 },
})

hl.window_rule({
    name   = "floating-hypr-displays",
    match  = { class = "^(hypr-displays)$" },
    float  = true,
    center = true,
    opaque = true,
    size   = { 860, 560 },
})

-- Animación nativa GPU para Nux (60 FPS, 0% CPU en reposo)
hl.layer_rule({
    name      = "nux-expanded-motion",
    match     = { namespace = "^noctalia-plugin:programadorisgod/nux:notch_expanded$" },
    no_anim   = false,
    animation = "slide top",
})

hl.layer_rule({
    name      = "nux-alert-motion",
    match     = { namespace = "^noctalia-plugin:programadorisgod/nux:notch_alert$" },
    no_anim   = false,
    animation = "slide top",
})
