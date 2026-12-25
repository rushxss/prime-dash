--[[
    PRIME DASH MACRO
    PREMIUM EDITION
    happy / Christmas
    Delta Android

    - Tema escuro premium
    - Detalhes laranja
    - Animacoes visuais
    - Indicador de estado
    - Painel arrastavel
    - Salvamento automatico
    - Sem efeitos sonoros
]]

-- SERVICES

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local HttpService = game:GetService("HttpService")
local TweenService = game:GetService("TweenService")

local LocalPlayer = Players.LocalPlayer

-- CONFIGURATION

local CONFIG = {
    SAVE_DIR = "PrimeDashMacros",
    DEFAULT_NAME = "macro1",

    DEADZONE = 0.05,
    CHANGE_EPSILON = 0.001,
    INPUT_SCALE = 65536,

    SAVE_VERSION = 3,
    PLAYBACK_PRIORITY = Enum.RenderPriority.Character.Value + 1,

    UI_WIDTH = 220,
    UI_HEIGHT = 205,

    COLORS = {
        background = Color3.fromRGB(15, 16, 21),
        panel = Color3.fromRGB(23, 24, 31),

        orange = Color3.fromRGB(255, 151, 48),
        orangeLight = Color3.fromRGB(255, 183, 91),

        red = Color3.fromRGB(255, 76, 76),
        green = Color3.fromRGB(67, 205, 125),

        text = Color3.fromRGB(245, 245, 248),
        muted = Color3.fromRGB(145, 148, 160),
    }
}

-- STATE

local State = {
    recording = false,
    playing = false,

    events = {},
    startTime = 0,
    lastMove = Vector3.zero,

    savedName = CONFIG.DEFAULT_NAME,
    jumpTotal = 0,

    connections = {},
    playbackConnection = nil,

    lastMessage = "Sistema pronto",
}

-- UTILITIES

local function now()
    return os.clock()
end

local function tween(object, duration, properties)
    local info = TweenInfo.new(
        duration,
        Enum.EasingStyle.Quint,
        Enum.EasingDirection.Out
    )

    local animation = TweenService:Create(
        object,
        info,
        properties
    )

    animation:Play()
    return animation
end

local function getControl()
    local env = getrenv and getrenv()._G or _G
    return env.__SG056Control
end

local function getActor()
    local control = getControl()
    local actor = control and control.actor

    if not actor or actor.eliminated
        or LocalPlayer:GetAttribute("SGInLobby") ~= false then
        return nil
    end

    return actor, control
end

local function getMoveVector(actor)
    local input = actor.lastInput

    if not input then
        return Vector3.zero
    end

    return Vector3.new(
        input.x,
        0,
        -input.y
    ) / CONFIG.INPUT_SCALE
end

local function getJumpTotal(actor)
    return actor.jumpCount + actor.dashCount
end

local function canUseMacro()
    local network = ReplicatedStorage:FindFirstChild(
        "Stumble056Network"
    )

    if network and network:GetAttribute("SG056Mode") == "SuperSlide" then
        State.lastMessage = "SuperSlide nao suportado"
        return false
    end

    if not getActor() then
        State.lastMessage = "Entre em uma partida primeiro"
        return false
    end

    return true
end

-- RECORDING SYSTEM

local function pushEvent(event)
    event.t = math.max(0, now() - State.startTime)
    table.insert(State.events, event)
end

local function addMoveEvent(vector)
    local magnitude = vector.Magnitude

    if magnitude <= CONFIG.DEADZONE then
        vector = Vector3.zero
    elseif magnitude > 1 then
        vector = vector.Unit
    end

    if (vector - State.lastMove).Magnitude
        < CONFIG.CHANGE_EPSILON then
        return
    end

    pushEvent({
        kind = "move",
        x = vector.X,
        y = 0,
        z = vector.Z,
        magnitude = vector.Magnitude,
    })

    State.lastMove = vector
end

local function disconnectConnection(name)
    local connection = State.connections[name]

    if connection then
        connection:Disconnect()
        State.connections[name] = nil
    end
end

-- FILE SYSTEM

local function ensureFolder()
    if not (isfolder and makefolder) then
        return false
    end

    if not isfolder(CONFIG.SAVE_DIR) then
        makefolder(CONFIG.SAVE_DIR)
    end

    return true
end

local function normalizeEvents(events)
    table.sort(events, function(a, b)
        return a.t < b.t
    end)

    local clean = {}

    for _, event in ipairs(events) do
        if type(event) == "table"
            and type(event.t) == "number"
            and event.t >= 0
            and (event.kind == "move" or event.kind == "jump") then

            if event.kind == "move"
                and type(event.x) == "number"
                and type(event.z) == "number" then

                table.insert(clean, {
                    t = event.t,
                    kind = "move",
                    x = math.clamp(event.x, -1, 1),
                    y = 0,
                    z = math.clamp(event.z, -1, 1),
                    magnitude = math.clamp(
                        tonumber(event.magnitude) or 0,
                        0,
                        1.5
                    ),
                })

            elseif event.kind == "jump" then
                table.insert(clean, {
                    t = event.t,
                    kind = "jump",
                    source = tostring(event.source or "unknown"),
                })
            end
        end
    end

    return clean
end

local function saveMacro(name)
    name = tostring(
        name or State.savedName or CONFIG.DEFAULT_NAME
    )

    name = name:gsub("[^%w_%-]", "_")

    if name == "" then
        name = CONFIG.DEFAULT_NAME
    end

    State.savedName = name

    if not (writefile and isfolder and makefolder) then
        State.lastMessage = "APIs de arquivo indisponiveis"
        return false
    end

    local folderOk, folderErr = pcall(ensureFolder)

    if not folderOk then
        State.lastMessage = "Erro criando pasta"
        warn("[PrimeDash] Folder error:", folderErr)
        return false
    end

    local payload = {
        version = CONFIG.SAVE_VERSION,
        game = "Prime Dash",
        events = normalizeEvents(State.events),
    }

    local path = CONFIG.SAVE_DIR .. "/" .. name .. ".json"

    local ok, err = pcall(function()
        writefile(
            path,
            HttpService:JSONEncode(payload)
        )
    end)

    if not ok then
        State.lastMessage = "Erro ao salvar"
        warn("[PrimeDash] Save failed:", err)
        return false
    end

    if isfile and not isfile(path) then
        State.lastMessage = "Arquivo nao confirmado"
        return false
    end

    State.lastMessage = "Gravacao salva automaticamente"

    print("[PrimeDash] Saved:", path)

    return true
end

-- PLAYBACK

local function stopPlayback()
    State.playing = false

    if State.playbackConnection then
        State.playbackConnection:Disconnect()
        State.playbackConnection = nil
    end

    pcall(function()
        RunService:UnbindFromRenderStep(
            "PrimeDashMacroPlayback"
        )
    end)

    local control = getControl()

    if control then
        control.override = nil
        control.overrideHeld = false
    end
end

local function playMacro()
    if State.recording or State.playing then
        return
    end

    State.events = normalizeEvents(State.events)

    if #State.events == 0 then
        State.lastMessage = "Nenhum evento gravado"
        return
    end

    if not canUseMacro() then
        return
    end

    State.playing = true

    local events = State.events
    local index = 1
    local started = now()

    local override = {
        x = 0,
        y = 0,
        jump = false,
    }

    local finishedAt = events[#events].t

    RunService:BindToRenderStep(
        "PrimeDashMacroPlayback",
        CONFIG.PLAYBACK_PRIORITY,

        function()
            if not State.playing then
                return
            end

            local actor, control = getActor()

            if not actor then
                stopPlayback()
                return
            end

            local elapsed = now() - started

            while index <= #events
                and events[index].t <= elapsed do

                local event = events[index]

                if event.kind == "move" then
                    override.x = math.round(
                        event.x * CONFIG.INPUT_SCALE
                    )

                    override.y = math.round(
                        -event.z * CONFIG.INPUT_SCALE
                    )

                elseif event.kind == "jump" then
                    override.jump = true
                end

                index += 1
            end

            control.override = override

            if elapsed >= finishedAt
                and index > #events
                and not override.jump then

                stopPlayback()

                State.lastMessage = "Reproducao concluida"
            end
        end
    )
end

-- RECORDING

local function stopRecording()
    if not State.recording then
        return
    end

    State.recording = false

    disconnectConnection("sample")

    if State.lastMove.Magnitude > 0 then
        pushEvent({
            kind = "move",
            x = 0,
            y = 0,
            z = 0,
            magnitude = 0,
        })

        State.lastMove = Vector3.zero
    end

    table.sort(State.events, function(a, b)
        return a.t < b.t
    end)

    print("[PrimeDash] Recording stopped:", #State.events)

    local ok = saveMacro(State.savedName)

    if not ok then
        State.lastMessage = "Falha ao salvar"
    end
end

local function startRecording()
    if State.playing then
        stopPlayback()
    end

    if not canUseMacro() then
        return
    end

    State.events = {}
    State.lastMove = Vector3.zero

    local actor = getActor()

    if not actor then
        return
    end

    State.jumpTotal = getJumpTotal(actor)
    State.startTime = now()

    State.recording = true
    State.lastMessage = "Gravando..."

    State.connections.sample = RunService.Heartbeat:Connect(function()
        local currentActor = getActor()

        if not currentActor then
            stopRecording()
            return
        end

        addMoveEvent(getMoveVector(currentActor))

        local total = getJumpTotal(currentActor)

        if total > State.jumpTotal then
            State.jumpTotal = total

            pushEvent({
                kind = "jump",
                source = "game",
            })
        end
    end)

    print("[PrimeDash] Recording started")
end

-- USER INTERFACE

local function buildUI()
    local playerGui = LocalPlayer:WaitForChild("PlayerGui")

    local old = playerGui:FindFirstChild("PrimeDashMacroUI")

    if old then
        old:Destroy()
    end

    local gui = Instance.new("ScreenGui")
    gui.Name = "PrimeDashMacroUI"
    gui.ResetOnSpawn = false
    gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
    gui.DisplayOrder = 50
    gui.Parent = playerGui

    -- PANEL

    local panel = Instance.new("Frame")
    panel.Name = "MainPanel"
    panel.Size = UDim2.fromOffset(
        CONFIG.UI_WIDTH,
        CONFIG.UI_HEIGHT
    )
    panel.Position = UDim2.new(0, 18, 0.32, 0)
    panel.BackgroundColor3 = CONFIG.COLORS.background
    panel.BorderSizePixel = 0
    panel.Active = true
    panel.ClipsDescendants = true
    panel.Parent = gui

    Instance.new("UICorner", panel).CornerRadius =
        UDim.new(0, 13)

    local panelStroke = Instance.new("UIStroke")
    panelStroke.Color = Color3.fromRGB(65, 66, 78)
    panelStroke.Thickness = 1
    panelStroke.Parent = panel

    -- ACCENT

    local accent = Instance.new("Frame")
    accent.Size = UDim2.new(1, 0, 0, 3)
    accent.BackgroundColor3 = CONFIG.COLORS.orange
    accent.BorderSizePixel = 0
    accent.Parent = panel

    -- HEADER

    local header = Instance.new("Frame")
    header.Size = UDim2.new(1, 0, 0, 65)
    header.Position = UDim2.fromOffset(0, 3)
    header.BackgroundColor3 = CONFIG.COLORS.panel
    header.BorderSizePixel = 0
    header.Active = true
    header.Parent = panel

    local title = Instance.new("TextLabel")
    title.Size = UDim2.new(1, -20, 0, 25)
    title.Position = UDim2.fromOffset(12, 9)
    title.BackgroundTransparency = 1
    title.Text = "PRIME DASH"
    title.TextColor3 = CONFIG.COLORS.text
    title.Font = Enum.Font.GothamBlack
    title.TextSize = 15
    title.TextXAlignment = Enum.TextXAlignment.Left
    title.Parent = header

    local subtitle = Instance.new("TextLabel")
    subtitle.Size = UDim2.new(1, -20, 0, 17)
    subtitle.Position = UDim2.fromOffset(12, 34)
    subtitle.BackgroundTransparency = 1
    subtitle.Text = "happy  /  Christmas"
    subtitle.TextColor3 = CONFIG.COLORS.muted
    subtitle.Font = Enum.Font.GothamMedium
    subtitle.TextSize = 9
    subtitle.TextXAlignment = Enum.TextXAlignment.Left
    subtitle.Parent = header

    -- STATUS

    local statusDot = Instance.new("Frame")
    statusDot.Size = UDim2.fromOffset(8, 8)
    statusDot.Position = UDim2.fromOffset(12, 80)
    statusDot.BackgroundColor3 = CONFIG.COLORS.green
    statusDot.BorderSizePixel = 0
    statusDot.Parent = panel

    Instance.new("UICorner", statusDot).CornerRadius =
        UDim.new(1, 0)

    local status = Instance.new("TextLabel")
    status.Size = UDim2.new(1, -40, 0, 20)
    status.Position = UDim2.fromOffset(25, 74)
    status.BackgroundTransparency = 1
    status.Text = "Sistema pronto"
    status.TextColor3 = CONFIG.COLORS.muted
    status.Font = Enum.Font.GothamMedium
    status.TextSize = 10
    status.TextXAlignment = Enum.TextXAlignment.Left
    status.TextTruncate = Enum.TextTruncate.AtEnd
    status.Parent = panel

    -- BUTTON CREATOR

    local function makeButton(text, y, color, height)
        local button = Instance.new("TextButton")

        button.Size = UDim2.new(1, -20, 0, height)
        button.Position = UDim2.fromOffset(10, y)
        button.BackgroundColor3 = color
        button.BorderSizePixel = 0
        button.Text = text
        button.TextColor3 = CONFIG.COLORS.text
        button.Font = Enum.Font.GothamBold
        button.TextSize = 12
        button.AutoButtonColor = false
        button.Parent = panel

        Instance.new("UICorner", button).CornerRadius =
            UDim.new(0, 7)

        local outline = Instance.new("UIStroke")
        outline.Color = color:Lerp(Color3.new(1, 1, 1), 0.13)
        outline.Transparency = 0.5
        outline.Thickness = 1
        outline.Parent = button

        local originalColor = color

        button.Activated:Connect(function()
            tween(button, 0.08, {
                BackgroundColor3 = originalColor:Lerp(
                    Color3.new(1, 1, 1),
                    0.18
                )
            })

            task.delay(0.1, function()
                if button.Parent then
                    tween(button, 0.18, {
                        BackgroundColor3 = originalColor
                    })
                end
            end)
        end)

        return button
    end

    -- HAPPY

    local recordButton = makeButton(
        "●     happy",
        110,
        Color3.fromRGB(155, 49, 55),
        37
    )

    -- CHRISTMAS

    local playButton = makeButton(
        "▶     Christmas",
        155,
        Color3.fromRGB(40, 112, 72),
        37
    )

    -- BUTTON ACTIONS

    recordButton.Activated:Connect(function()
        if State.recording then
            stopRecording()
        else
            startRecording()
        end
    end)

    playButton.Activated:Connect(function()
        if State.playing then
            stopPlayback()
            State.lastMessage = "Reproducao interrompida"
        else
            playMacro()
        end
    end)

    -- DRAG PANEL

    local dragging = false
    local dragStart
    local startPosition
    local dragInput

    header.InputBegan:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.Touch
            or input.UserInputType == Enum.UserInputType.MouseButton1 then

            dragging = true
            dragStart = input.Position
            startPosition = panel.Position

            input.Changed:Connect(function()
                if input.UserInputState == Enum.UserInputState.End then
                    dragging = false
                end
            end)
        end
    end)

    header.InputChanged:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.Touch
            or input.UserInputType == Enum.UserInputType.MouseMovement then

            dragInput = input
        end
    end)

    State.connections.drag =
        UserInputService.InputChanged:Connect(function(input)
            if dragging and input == dragInput then
                local delta = input.Position - dragStart

                panel.Position = UDim2.new(
                    startPosition.X.Scale,
                    startPosition.X.Offset + delta.X,
                    startPosition.Y.Scale,
                    startPosition.Y.Offset + delta.Y
                )
            end
        end)

    -- STATUS ANIMATION

    local pulseRunning = true

    task.spawn(function()
        while pulseRunning and gui.Parent do
            if State.recording then
                statusDot.BackgroundColor3 = CONFIG.COLORS.red
                status.Text = "happy ATIVO - GRAVANDO"
                status.TextColor3 = CONFIG.COLORS.red

                recordButton.Text = "■     PARAR happy"
                recordButton.BackgroundColor3 =
                    Color3.fromRGB(190, 48, 55)

                tween(statusDot, 0.45, {
                    BackgroundTransparency = 0.55
                })

                task.wait(0.45)

                tween(statusDot, 0.45, {
                    BackgroundTransparency = 0
                })

                task.wait(0.45)

            elseif State.playing then
                statusDot.BackgroundColor3 = CONFIG.COLORS.orange
                status.Text = "Christmas..."
                status.TextColor3 = CONFIG.COLORS.orangeLight

                recordButton.Text = "●     happy"
                recordButton.BackgroundColor3 =
                    Color3.fromRGB(155, 49, 55)

                playButton.Text = "■     PARAR"
                playButton.BackgroundColor3 =
                    Color3.fromRGB(155, 90, 40)

                task.wait(0.15)

            else
                statusDot.BackgroundColor3 = CONFIG.COLORS.green
                status.Text = State.lastMessage
                status.TextColor3 = CONFIG.COLORS.muted

                recordButton.Text = "●     happy"
                recordButton.BackgroundColor3 =
                    Color3.fromRGB(155, 49, 55)

                playButton.Text = "▶     Christmas"
                playButton.BackgroundColor3 =
                    Color3.fromRGB(40, 112, 72)

                task.wait(0.2)
            end
        end
    end)

    -- CLEANUP

    State.connections.ui = gui.Destroying:Connect(function()
        pulseRunning = false
        disconnectConnection("drag")
    end)
end

-- INITIALIZE

buildUI()

print("[PrimeDash] happy / Christmas carregado!")
