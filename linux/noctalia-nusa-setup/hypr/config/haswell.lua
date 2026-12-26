-- Perfil Haswell (Intel HD 4600) con toggle persistente
-- Estado guardado en ~/.local/state/nusa/perf-mode ("balanced" | "performance")

local function read_perf_mode()
    local state_home = os.getenv("XDG_STATE_HOME") or (os.getenv("HOME") .. "/.local/state")
    local f = io.open(state_home .. "/nusa/perf-mode", "r")
    if not f then
        return "balanced"
    end
    local mode = (f:read("*l") or "balanced"):gsub("%s+", "")
    f:close()
    if mode == "performance" then
        return "performance"
    end
    return "balanced"
end

-- Variables VA-API seguras también dentro de la sesión Hyprland
hl.env("LIBVA_DRIVER_NAME", "i965")
hl.env("VDPAU_DRIVER", "va_gl")
hl.env("MOZ_DRM_DEVICE", "/dev/dri/renderD128")

local mode = read_perf_mode()

if mode == "performance" then
    hl.config({
        decoration = {
            active_opacity = 1.0,
            inactive_opacity = 1.0,
            shadow = { enabled = false },
            blur = { enabled = false, special = false },
        },
        animations = { enabled = false },
        render = { direct_scanout = 1 },
    })
else
    -- Balanceado: conserva diseño/animaciones de Noctalia bajando blur.passes de 4 → 2 para HD 4600
    hl.config({
        decoration = {
            blur = {
                enabled = true,
                size = 5,
                passes = 2,
                special = false,
            },
        },
        render = { direct_scanout = 1 },
    })
end
