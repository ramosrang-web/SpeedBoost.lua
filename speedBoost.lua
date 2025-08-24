--// SpeedBoost.lua - independente do Chilli
--// Funciona junto: carregue primeiro o Chilli, depois este script.
--// Recursos:
--//  - Modos: Normal, Run, Turbo
--//  - SHIFT alterna Normal <-> Run
--//  - CTRL ativa Turbo enquanto pressionado
--//  - Persiste após respawn
--//  - Enforcer opcional para jogos que resetam WalkSpeed
--//  - Sem interferir em outros scripts (usa guard compartilhado)

do
    -- Evita múltiplas instâncias
    if shared._SpeedBoostGuard and shared._SpeedBoostGuard.active then
        -- Se já estiver rodando, tente desligar e reinstalar
        pcall(function()
            shared._SpeedBoostGuard.destroy()
        end)
    end

    local Players = game:GetService("Players")
    local UIS     = game:GetService("UserInputService")
    local RunS    = game:GetService("RunService")
    local StarterGui = game:GetService("StarterGui")

    local LocalPlayer = Players.LocalPlayer

    --========================
    -- Configurações
    --========================
    local Config = {
        Speeds = {
            Normal = 16,   -- velocidade padrão do Roblox
            Run    = 28,   -- “corrida”
            Turbo  = 40    -- “turbo” enquanto CTRL estiver pressionado
        },
        Keybinds = {
            ToggleRun = Enum.KeyCode.LeftShift, -- alterna Normal <-> Run
            TurboHold = Enum.KeyCode.LeftControl -- segura para Turbo
        },
        Notifications = true,   -- mensagens no canto
        Enforce = {
            enabled = true,     -- manter a velocidade caso o jogo tente mudar
            interval = 0.25     -- checagem a cada X segundos
        }
    }

    --========================
    -- Estado
    --========================
    local state = {
        mode = "Normal",     -- "Normal" | "Run"
        turbo = false,       -- true enquanto CTRL segurado
        humanoid = nil,
        enforceConn = nil,
        charConns = {},
        inputConns = {},
        hbConn = nil
    }

    --========================
    -- Utilidades
    --========================
    local function notify(title, text, dur)
        if not Config.Notifications then return end
        pcall(function()
            StarterGui:SetCore("SendNotification", {
                Title = title or "SpeedBoost",
                Text = text or "",
                Duration = dur or 2
            })
        end)
    end

    local function cleanupConnections(list)
        for i,conn in ipairs(list) do
            if typeof(conn) == "RBXScriptConnection" then
                pcall(function() conn:Disconnect() end)
            end
            list[i] = nil
        end
    end

    local function currentTargetSpeed()
        if state.turbo then
            return Config.Speeds.Turbo
        end
        if state.mode == "Run" then
            return Config.Speeds.Run
        end
        return Config.Speeds.Normal
    end

    local function setHumanoidSpeed(h, spd)
        if not h or not h.Parent then return end
        -- Alguns jogos usam CustomPhysicalProperties; nós só ajustamos WalkSpeed
        -- Também respeitamos se houver um humanoid não padrão (ex: R15/R6 tanto faz)
        pcall(function()
            h.WalkSpeed = spd
        end)
    end

    local function applySpeed()
        if not state.humanoid then return end
        setHumanoidSpeed(state.humanoid, currentTargetSpeed())
    end

    local function startEnforcer()
        if not Config.Enforce.enabled then return end
        if state.enforceConn then return end

        -- Timer simples a cada interval para reimpor WalkSpeed
        local lastCheck = 0
        state.enforceConn = RunS.Heartbeat:Connect(function(dt)
            lastCheck += dt
            if lastCheck >= Config.Enforce.interval then
                lastCheck = 0
                if state.humanoid and state.humanoid.Parent then
                    local target = currentTargetSpeed()
                    if math.abs((state.humanoid.WalkSpeed or 0) - target) > 0.1 then
                        setHumanoidSpeed(state.humanoid, target)
                    end
                end
            end
        end)
    end

    local function stopEnforcer()
        if state.enforceConn then
            pcall(function() state.enforceConn:Disconnect() end)
            state.enforceConn = nil
        end
    end

    local function bindInputs()
        cleanupConnections(state.inputConns)

        table.insert(state.inputConns, UIS.InputBegan:Connect(function(input, gp)
            if gp then return end
            if input.KeyCode == Config.Keybinds.ToggleRun then
                -- alterna entre Normal e Run
                state.mode = (state.mode == "Run") and "Normal" or "Run"
                applySpeed()
                notify("SpeedBoost", "Modo: "..state.mode, 1.2)
            elseif input.KeyCode == Config.Keybinds.TurboHold then
                if not state.turbo then
                    state.turbo = true
                    applySpeed()
                    notify("SpeedBoost", "Turbo ON", 0.8)
                end
            end
        end))

        table.insert(state.inputConns, UIS.InputEnded:Connect(function(input, gp)
            if gp then return end
            if input.KeyCode == Config.Keybinds.TurboHold then
                if state.turbo then
                    state.turbo = false
                    applySpeed()
                    notify("SpeedBoost", "Turbo OFF", 0.8)
                end
            end
        end))
    end

    local function attachToCharacter(char)
        -- limpar conexões antigas
        cleanupConnections(state.charConns)
        state.humanoid = nil

        if not char or not char.Parent then return end

        -- esperar humanoid
        local hum = char:FindFirstChildOfClass("Humanoid") or char:WaitForChild("Humanoid", 10)
        if not hum then
            notify("SpeedBoost", "Humanoid não encontrado.", 2)
            return
        end
        state.humanoid = hum

        -- Reaplicar quando o humanoid morrer / resetar
        table.insert(state.charConns, hum:GetPropertyChangedSignal("WalkSpeed"):Connect(function()
            -- opcionais: podemos deixar o enforcer cuidar
            -- aqui só observamos; nada a fazer
        end))

        -- Quando o humanoid morre, a velocidade resetará no próximo char
        table.insert(state.charConns, hum.Died:Connect(function()
            -- nada específico; CharacterAdded cuidará
        end))

        applySpeed()
        startEnforcer()
    end

    local function onCharacterAdded(char)
        -- Redefinir estado visual (não mexe em binds)
        -- Mantém o modo e turbo default
        state.turbo = false
        -- opcional: manter último modo ou resetar para Normal:
        -- state.mode = "Normal"

        attachToCharacter(char)
    end

    --========================
    -- Inicialização
    --========================
    bindInputs()

    if LocalPlayer.Character then
        attachToCharacter(LocalPlayer.Character)
    end

    table.insert(state.charConns, LocalPlayer.CharacterAdded:Connect(onCharacterAdded))

    notify("SpeedBoost", "Carregado! [SHIFT] alterna, [CTRL] turbo.", 3)

    --========================
    -- Guard para limpeza
    --========================
    shared._SpeedBoostGuard = {
        active = true,
        destroy = function()
            shared._SpeedBoostGuard.active = false
            stopEnforcer()
            cleanupConnections(state.inputConns)
            cleanupConnections(state.charConns)
            state.humanoid = nil
        end
    }
end
