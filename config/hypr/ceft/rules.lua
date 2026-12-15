-- Reglas de ventanas. Agregá las tuyas en local.lua setup() o acá si son para todas tus máquinas.
return function(S)
    -- Ignorar pedidos de maximizar de las apps
    hl.window_rule({
        name  = "suppress-maximize-events",
        match = { class = ".*" },
        suppress_event = "maximize",
    })

    -- Arreglo de arrastre en XWayland
    hl.window_rule({
        name  = "fix-xwayland-drags",
        match = { class = "^$", title = "^$", xwayland = true, float = true, fullscreen = false, pin = false },
        no_focus = true,
    })

    -- Pantalla completa (videos, juegos) = no está inactivo: hypridle no bloquea ni apaga la pantalla
    hl.window_rule({
        name  = "idle-inhibit-fullscreen",
        match = { class = ".*" },
        idle_inhibit = "fullscreen",
    })

    hl.window_rule({
        name  = "move-hyprland-run",
        match = { class = "hyprland-run" },
        move  = "20 monitor_h-120",
        float = true,
    })

    -- Vidrio de la barra de Quickshell: blur real en barra, popups y ventana de red.
    -- (el scrim a pantalla completa NO entra: quickshell-scrim / -netsettings-scrim)
    hl.layer_rule({
        name  = "quickshell-glass",
        match = { namespace = "^quickshell-(bar|popup|netsettings|desktop|launcher|overview|sidebar|notif|osd|dock|voice)$" },
        blur  = true,
        ignore_alpha = 0.2,
    })

    -- Administrador de tareas (Quickshell, taskmgr/TaskManager.qml): ventana flotante centrada
    hl.window_rule({
        name  = "ceft-taskmgr",
        match = { title = "^Administrador de tareas$" },
        float = true,
        size  = "1040 700",
        center = true,
    })

    -- Centro de control: ventana normal. El clic afuera cambia el foco y no la cierra.
    hl.window_rule({
        name  = "ceft-controlcenter",
        match = { title = "^Centro de control$" },
        float = true,
        size  = "1100 720",
        center = true,
    })

    -- Aviso de Chromium/Brave "X is sharing your screen". Hide pide minimizar
    -- y Hyprland no minimiza, así que la ventana se queda en el centro (y dentro
    -- de la captura). Va a un workspace especial silencioso: no se ve, no entra
    -- en la imagen compartida y el stream del monitor sigue.
    hl.window_rule({
        name  = "hide-share-indicator",
        match = { title = "is sharing" },
        float = true,
        no_focus = true,
        workspace = "special:share silent",
    })

    -- El título a veces llega después de mapear, y la regla de arriba no alcanza.
    -- Cada reload crea suscripciones nuevas: se sueltan las anteriores.
    local function parkShareIndicator(w)
        if not w or not w.mapped then return end
        local title = w.title or ""
        if not title:find("is sharing", 1, true) then return end
        local ws = w.workspace
        if ws and ws.special and ws.name == "special:share" then return end
        hl.dispatch(hl.dsp.window.move({ window = w, workspace = "special:share", silent = true }))
    end
    if _G.ceft_share_indicator_subs then
        for _, sub in ipairs(_G.ceft_share_indicator_subs) do
            pcall(function() sub:remove() end)
        end
    end
    _G.ceft_share_indicator_subs = {
        hl.on("window.open", parkShareIndicator),
        hl.on("window.title", parkShareIndicator),
    }
    for _, w in ipairs(hl.get_windows()) do parkShareIndicator(w) end

    -- Terminal desplegable (SUPER+D, scripts/dropterm): kitty "ceft-dropterm" en el workspace
    -- especial "dropterm", flotante, 70% x 45%, centrada arriba, con slide desde arriba.
    -- "silent": al crearse no roba el foco; el script la muestra después.
    hl.window_rule({
        name  = "ceft-dropterm",
        match = { class = "^ceft-dropterm$" },
        float = true,
        workspace = "special:dropterm silent",
        size  = "(monitor_w*0.7) (monitor_h*0.45)",
        move  = "(monitor_w*0.15) 56",
        animation = "slide top",
    })
end
