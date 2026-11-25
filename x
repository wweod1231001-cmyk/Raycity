pcall(function()
    game:GetService("StarterGui"):SetCore("SendNotification", {Title = "Zenthra", Text = "เริ่มโหลดสคริปต์...", Duration = 3})
end)
local __ok, __err = pcall(function()
local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local Lighting = game:GetService("Lighting")

-- ตัวฆ่าสคริปต์รอบเก่า: รันซ้ำโดยไม่ออกเกม ลูปของรอบเก่าจะหยุดเอง (ไม่ค้างวางยูนิตต่อ)
local env = (getgenv and getgenv()) or _G
env.ZenthraRunId = (env.ZenthraRunId or 0) + 1
local RUN_ID = env.ZenthraRunId
local function alive() return env.ZenthraRunId == RUN_ID end

if not game:IsLoaded() then game.Loaded:Wait() end
local player = Players.LocalPlayer
while not player do
    Players:GetPropertyChangedSignal("LocalPlayer"):Wait()
    player = Players.LocalPlayer
end
local playerGui = player:WaitForChild("PlayerGui")
if playerGui:FindFirstChild("ZenthraUI") then playerGui.ZenthraUI:Destroy() end
if Lighting:FindFirstChild("ZenthraUIBlur") then Lighting.ZenthraUIBlur:Destroy() end

local COLORS = {
    black = Color3.fromRGB(0, 0, 0),
    card = Color3.fromRGB(4, 4, 5),
    selected = Color3.fromRGB(37, 37, 39),
    control = Color3.fromRGB(27, 26, 32),
    controlHover = Color3.fromRGB(34, 33, 40),
    border = Color3.fromRGB(79, 78, 83),
    divider = Color3.fromRGB(62, 61, 65),
    white = Color3.fromRGB(235, 234, 241),
    text = Color3.fromRGB(211, 209, 218),
    dim = Color3.fromRGB(139, 136, 147),
    muted = Color3.fromRGB(87, 85, 94),
    switchOff = Color3.fromRGB(43, 42, 51),
    switchKnob = Color3.fromRGB(117, 115, 128),
}

local EASE = TweenInfo.new(0.24, Enum.EasingStyle.Quart, Enum.EasingDirection.Out)
local FAST = TweenInfo.new(0.16, Enum.EasingStyle.Quart, Enum.EasingDirection.Out)
local DROP = TweenInfo.new(0.28, Enum.EasingStyle.Quint, Enum.EasingDirection.Out)
local PAGE = TweenInfo.new(0.22, Enum.EasingStyle.Quint, Enum.EasingDirection.Out)
local MINIMIZE = TweenInfo.new(0.38, Enum.EasingStyle.Quint, Enum.EasingDirection.InOut)

local function create(className, properties, parent)
    local object = Instance.new(className)
    for key, value in pairs(properties or {}) do object[key] = value end
    object.Parent = parent
    return object
end

local function round(object, pixels)
    return create("UICorner", {CornerRadius = UDim.new(0, pixels)}, object)
end

local function outline(object, color, thickness, transparency)
    return create("UIStroke", {
        Color = color or COLORS.border,
        Thickness = thickness or 1,
        Transparency = transparency or 0,
        ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
    }, object)
end

local function padding(object, left, right, top, bottom)
    return create("UIPadding", {
        PaddingLeft = UDim.new(0, left or 0), PaddingRight = UDim.new(0, right or 0),
        PaddingTop = UDim.new(0, top or 0), PaddingBottom = UDim.new(0, bottom or 0),
    }, object)
end

local function text(parent, value, size, color, bold)
    return create("TextLabel", {
        BackgroundTransparency = 1,
        Size = UDim2.fromScale(1, 1),
        Font = bold and Enum.Font.GothamBold or Enum.Font.GothamMedium,
        Text = value or "", TextSize = size or 15,
        TextColor3 = color or COLORS.text,
        TextXAlignment = Enum.TextXAlignment.Left,
        TextYAlignment = Enum.TextYAlignment.Center,
        TextTruncate = Enum.TextTruncate.AtEnd,
    }, parent)
end

local function tween(object, info, properties)
    local animation = TweenService:Create(object, info or EASE, properties)
    animation:Play()
    return animation
end

local function addHover(button, normal, hover)
    button.MouseEnter:Connect(function() tween(button, FAST, {BackgroundColor3 = hover}) end)
    button.MouseLeave:Connect(function() tween(button, FAST, {BackgroundColor3 = normal}) end)
end

local function makeLogo(parent, position)
    local logo = create("Frame", {Position = position, Size = UDim2.fromOffset(34, 34), BackgroundTransparency = 1}, parent)
    local function line(x, y, w, h)
        create("Frame", {Position = UDim2.fromOffset(x, y), Size = UDim2.fromOffset(w, h), BackgroundColor3 = COLORS.white, BorderSizePixel = 0}, logo)
    end
    line(0,0,10,2); line(0,0,2,10); line(24,0,10,2); line(32,0,2,10)
    line(0,32,10,2); line(0,24,2,10); line(24,32,10,2); line(32,24,2,10)
    return logo
end

local function makeSearch(parent, position)
    local holder = create("Frame", {Position = position, Size = UDim2.fromOffset(34,34), BackgroundTransparency = 1}, parent)
    local ring = create("Frame", {Position = UDim2.fromOffset(3,2), Size = UDim2.fromOffset(18,18), BackgroundTransparency = 1}, holder)
    round(ring, 20); outline(ring, Color3.fromRGB(205,204,211), 3, 0)
    local handle = create("Frame", {Position = UDim2.fromOffset(19,19), Size = UDim2.fromOffset(12,3), Rotation = 45, BackgroundColor3 = Color3.fromRGB(205,204,211), BorderSizePixel = 0}, holder)
    round(handle, 2)
    return holder
end

local function makeLock(parent)
    local lock = create("Frame", {AnchorPoint = Vector2.new(1,0), Position = UDim2.new(1,-22,0,20), Size = UDim2.fromOffset(27,29), BackgroundTransparency = 1}, parent)
    local shackle = create("Frame", {Position = UDim2.fromOffset(7,1), Size = UDim2.fromOffset(14,15), BackgroundTransparency = 1}, lock)
    round(shackle, 8); outline(shackle, Color3.fromRGB(145,144,154), 2.5, 0)
    local body = create("Frame", {Position = UDim2.fromOffset(4,11), Size = UDim2.fromOffset(20,15), BackgroundColor3 = COLORS.card, BorderSizePixel = 0}, lock)
    round(body,4); outline(body, Color3.fromRGB(145,144,154), 2, 0)
    round(create("Frame", {Position = UDim2.fromOffset(12,16), Size = UDim2.fromOffset(4,7), BackgroundColor3 = Color3.fromRGB(145,144,154), BorderSizePixel = 0}, lock), 2)
    return lock
end

local function makeSlidersIcon(parent)
    local icon = create("Frame", {Size = UDim2.fromOffset(24,28), BackgroundTransparency = 1}, parent)
    for index, x in ipairs({3,11,19}) do
        create("Frame", {Position = UDim2.fromOffset(x,3), Size = UDim2.fromOffset(2,21), BackgroundColor3 = Color3.fromRGB(128,126,137), BorderSizePixel = 0}, icon)
        local y = ({7,15,10})[index]
        round(create("Frame", {Position = UDim2.fromOffset(x-2,y), Size = UDim2.fromOffset(6,5), BackgroundColor3 = Color3.fromRGB(128,126,137), BorderSizePixel = 0}, icon), 2)
    end
    return icon
end

local function makeSwitch(parent, initial, callback)
    local button = create("TextButton", {
        Size = UDim2.fromOffset(51,28), BackgroundColor3 = initial and Color3.fromRGB(215,214,222) or COLORS.switchOff,
        BorderSizePixel = 0, Text = "", AutoButtonColor = false,
    }, parent)
    round(button, 20)
    local knob = create("Frame", {
        Position = initial and UDim2.fromOffset(27,3) or UDim2.fromOffset(4,3),
        Size = UDim2.fromOffset(22,22), BorderSizePixel = 0,
        BackgroundColor3 = initial and Color3.fromRGB(35,34,40) or COLORS.switchKnob,
    }, button)
    round(knob, 20)
    local value = initial == true
    local busy = false
    local function set(nextValue, silent)
        value = nextValue == true
        tween(button, EASE, {BackgroundColor3 = value and Color3.fromRGB(215,214,222) or COLORS.switchOff})
        tween(knob, TweenInfo.new(.26, Enum.EasingStyle.Quint, Enum.EasingDirection.Out), {
            Position = value and UDim2.fromOffset(27,3) or UDim2.fromOffset(4,3),
            BackgroundColor3 = value and Color3.fromRGB(35,34,40) or COLORS.switchKnob,
        })
        if not silent and callback then task.spawn(callback, value) end
    end
    button.MouseButton1Click:Connect(function()
        if busy then return end
        busy = true; set(not value); task.delay(.1, function() busy = false end)
    end)
    return {Instance = button, Set = set, Get = function() return value end}
end

local Zenthra = {}
Zenthra.__index = Zenthra

function Zenthra:CreateWindow(options)
    options = options or {}
    local screen = create("ScreenGui", {
        Name = "ZenthraUI", IgnoreGuiInset = true, ResetOnSpawn = false,
        ZIndexBehavior = Enum.ZIndexBehavior.Sibling, DisplayOrder = 100,
    }, playerGui)
    local blur = create("BlurEffect", {Name = "ZenthraUIBlur", Size = options.Blur or 0}, Lighting)

    local scaleRoot = create("Frame", {
        AnchorPoint = Vector2.new(.5,.5), Position = UDim2.fromScale(.5,.5),
        Size = UDim2.fromOffset(1080,680), BackgroundTransparency = 1,
    }, screen)
    local scaler = create("UIScale", {Scale = 1}, scaleRoot)
    local scaleRefreshers = {}
    local function rescale()
        local camera = workspace.CurrentCamera
        if camera then
            local viewport = camera.ViewportSize
            scaler.Scale = math.clamp(math.min(viewport.X/1080, viewport.Y/680) * .70, .30, .90)
            task.defer(function()
                for _, refresh in ipairs(scaleRefreshers) do refresh() end
            end)
        end
    end
    rescale()
    if workspace.CurrentCamera then workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(rescale) end

    local shadow = create("Frame", {
        AnchorPoint = Vector2.new(.5,.5), Position = UDim2.fromScale(.5,.5),
        Size = UDim2.fromOffset(1100,700), BackgroundColor3 = Color3.new(0,0,0),
        BackgroundTransparency = .48, BorderSizePixel = 0, ZIndex = 0,
    }, scaleRoot)
    round(shadow, 25)

    local shell = create("Frame", {
        AnchorPoint = Vector2.new(.5,.5), Position = UDim2.fromScale(.5,.5), Size = UDim2.fromOffset(1080,680),
        BackgroundColor3 = COLORS.black, BorderSizePixel = 0, ClipsDescendants = false, ZIndex = 1,
    }, scaleRoot)
    round(shell, 18)

    local outerBorder = create("Frame", {
        AnchorPoint = Vector2.new(.5,.5), Position = shell.Position,
        Size = shell.Size, BackgroundTransparency = 1, BorderSizePixel = 0,
        Active = false, ZIndex = 100,
    }, scaleRoot)
    round(outerBorder, 18)
    local outerStroke = outline(outerBorder, Color3.fromRGB(158,158,164), 2.5, 0)
    create("UIGradient", {
        Rotation = 90,
        Color = ColorSequence.new({
            ColorSequenceKeypoint.new(0, Color3.fromRGB(205,205,209)),
            ColorSequenceKeypoint.new(.18, Color3.fromRGB(125,125,130)),
            ColorSequenceKeypoint.new(.62, Color3.fromRGB(72,72,76)),
            ColorSequenceKeypoint.new(1, Color3.fromRGB(118,118,122)),
        }),
        Transparency = NumberSequence.new({
            NumberSequenceKeypoint.new(0, 0),
            NumberSequenceKeypoint.new(.22, .20),
            NumberSequenceKeypoint.new(.72, .42),
            NumberSequenceKeypoint.new(1, .14),
        }),
    }, outerStroke)

    local header = create("TextButton", {
        Size = UDim2.new(1,0,0,94), BackgroundColor3 = Color3.fromRGB(74,74,76), BorderSizePixel = 0,
        Text = "", AutoButtonColor = false, ZIndex = 5,
    }, shell)
    round(header, 18)
    create("UIGradient", {Rotation = 90, Color = ColorSequence.new({
        ColorSequenceKeypoint.new(0, Color3.fromRGB(111,111,113)),
        ColorSequenceKeypoint.new(.28, Color3.fromRGB(65,65,67)),
        ColorSequenceKeypoint.new(.72, Color3.fromRGB(25,25,27)),
        ColorSequenceKeypoint.new(1, Color3.fromRGB(4,4,5)),
    })}, header)

    local sheen = create("Frame", {
        Size = UDim2.new(1,0,0,52), BackgroundColor3 = Color3.fromRGB(255,255,255),
        BackgroundTransparency = 0, BorderSizePixel = 0, Active = false,
    }, header)
    round(sheen, 18)
    create("UIGradient", {
        Rotation = 90,
        Transparency = NumberSequence.new({
            NumberSequenceKeypoint.new(0, .78),
            NumberSequenceKeypoint.new(.34, .91),
            NumberSequenceKeypoint.new(1, 1),
        }),
    }, sheen)
    makeLogo(header, UDim2.fromOffset(25,22))
    local title = text(header, options.Title or "Zenthra UI", 21, Color3.fromRGB(248,248,248), true)
    title.Position = UDim2.fromOffset(70,9); title.Size = UDim2.fromOffset(210,54)
    local search = makeSearch(header, UDim2.new(1,-55,0,22))

    local body = create("Frame", {
        Position = UDim2.fromOffset(0,76), Size = UDim2.new(1,0,1,-76),
        BackgroundTransparency = 1, BorderSizePixel = 0, ClipsDescendants = true, ZIndex = 6,
    }, shell)
    local sidebar = create("Frame", {Size = UDim2.fromOffset(270,604), BackgroundTransparency = 1}, body)
    create("Frame", {Position = UDim2.new(1,-1,0,36), Size = UDim2.new(0,1,1,-72), BackgroundColor3 = Color3.fromRGB(46,46,49), BorderSizePixel = 0}, sidebar)
    local tabHolder = create("Frame", {Position = UDim2.fromOffset(28,25), Size = UDim2.fromOffset(212,420), BackgroundTransparency = 1}, sidebar)
    create("UIListLayout", {Padding = UDim.new(0,7), SortOrder = Enum.SortOrder.LayoutOrder}, tabHolder)

    local pageArea = create("Frame", {Position = UDim2.fromOffset(270,0), Size = UDim2.new(1,-270,1,0), BackgroundTransparency = 1, ClipsDescendants = true}, body)

    local window = {
        Screen = screen, Shell = shell, Header = header, Body = body, Sidebar = sidebar,
        PageArea = pageArea, Tabs = {}, ActiveTab = nil, Minimized = false,
    }

    local dragging, dragStart, shellStart, moved = false, nil, nil, false
    header.InputBegan:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
            dragging = true; moved = false; dragStart = input.Position; shellStart = shell.Position
        end
    end)
    UserInputService.InputChanged:Connect(function(input)
        if dragging and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
            local delta = input.Position - dragStart
            if delta.Magnitude > 5 then moved = true end
            shell.Position = shellStart + UDim2.fromOffset(delta.X/scaler.Scale, delta.Y/scaler.Scale)
            shadow.Position = shell.Position
            outerBorder.Position = shell.Position
        end
    end)
    UserInputService.InputEnded:Connect(function(input)
        if dragging and (input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch) then
            dragging = false
            if not moved then window:SetMinimized(not window.Minimized) end
        end
    end)

    function window:SetMinimized(state)
        if self._minimizing or self.Minimized == state then return end
        self._minimizing = true; self.Minimized = state
        if state then
            search.Visible = false
            body.Visible = false
            task.delay(.13, function()
                if self.Minimized then body.Visible = false end
                tween(shell, MINIMIZE, {Size = UDim2.fromOffset(184,78)})
                tween(header, MINIMIZE, {Size = UDim2.new(1,0,0,78)})
                tween(outerBorder, MINIMIZE, {Size = UDim2.fromOffset(184,78)})
                tween(shadow, MINIMIZE, {Size = UDim2.fromOffset(204,98)})
            end)
        else
            body.Visible = true
            local resize = tween(shell, MINIMIZE, {Size = UDim2.fromOffset(1080,680)})
            tween(header, MINIMIZE, {Size = UDim2.new(1,0,0,94)})
            tween(outerBorder, MINIMIZE, {Size = UDim2.fromOffset(1080,680)})
            tween(shadow, MINIMIZE, {Size = UDim2.fromOffset(1100,700)})
            resize.Completed:Connect(function()
                if not self.Minimized then
                    search.Visible = true
                    body.Visible = true
                end
            end)
        end
        task.delay(.42, function() self._minimizing = false end)
    end

    function window:AddTab(name, icon)
        local tabButton = create("TextButton", {
            Size = UDim2.fromOffset(212,57), BackgroundColor3 = COLORS.selected, BackgroundTransparency = 1,
            BorderSizePixel = 0, Text = "", AutoButtonColor = false,
        }, tabHolder)
        round(tabButton,8)
        local rail = create("Frame", {Position = UDim2.fromOffset(0,17), Size = UDim2.fromOffset(3,25), BackgroundColor3 = COLORS.white, BorderSizePixel = 0, Visible = false}, tabButton)
        round(rail,3)
        local glyphs = {grid="⌘", eye="◉", image="▧", sliders="", gear="✿", ["map-pin"]="⚑"}
        local glyph = text(tabButton, glyphs[icon] or icon or "•", icon == "grid" and 24 or 21, COLORS.muted, true)
        glyph.Position = UDim2.fromOffset(17,8); glyph.Size = UDim2.fromOffset(33,41); glyph.TextXAlignment = Enum.TextXAlignment.Center

        local iconParts = {}
        if icon == "sliders" then
            local vectorIcon = create("Frame", {
                Position = UDim2.fromOffset(22,16), Size = UDim2.fromOffset(24,26),
                BackgroundTransparency = 1,
            }, tabButton)
            local knobX = {6,15,10}
            for index, y in ipairs({5,13,21}) do
                local line = create("Frame", {
                    Position = UDim2.fromOffset(1,y), Size = UDim2.fromOffset(22,2),
                    BackgroundColor3 = COLORS.muted, BorderSizePixel = 0,
                }, vectorIcon)
                round(line,2); table.insert(iconParts,line)
                local knob = create("Frame", {
                    Position = UDim2.fromOffset(knobX[index],y-2), Size = UDim2.fromOffset(5,6),
                    BackgroundColor3 = COLORS.muted, BorderSizePixel = 0,
                }, vectorIcon)
                round(knob,2); table.insert(iconParts,knob)
            end
        end

        local caption = text(tabButton, name, 16, COLORS.dim, true)
        caption.Position = UDim2.fromOffset(58,8); caption.Size = UDim2.fromOffset(140,41)

        local page = create("Frame", {
            Position = UDim2.fromOffset(24,25), Size = UDim2.new(1,-47,1,-25),
            BackgroundTransparency = 1, ClipsDescendants = true, Visible = false,
        }, pageArea)
        local columns = create("Frame", {Size = UDim2.new(1,-10,1,0), BackgroundTransparency = 1}, page)
        local left = create("ScrollingFrame", {
            Size = UDim2.new(.5,-11,1,0), BackgroundTransparency = 1, BorderSizePixel = 0,
            ScrollBarThickness = 6, ScrollBarImageColor3 = Color3.fromRGB(207,206,214),
            ScrollBarImageTransparency = 0, AutomaticCanvasSize = Enum.AutomaticSize.Y,
            CanvasSize = UDim2.fromOffset(0,0), ElasticBehavior = Enum.ElasticBehavior.Always,
            ScrollingDirection = Enum.ScrollingDirection.Y,
        }, columns)
        local right = create("ScrollingFrame", {
            Position = UDim2.new(.5,11,0,0), Size = UDim2.new(.5,-11,1,0), BackgroundTransparency = 1, BorderSizePixel = 0,
            ScrollBarThickness = 6, ScrollBarImageColor3 = Color3.fromRGB(207,206,214),
            AutomaticCanvasSize = Enum.AutomaticSize.Y, CanvasSize = UDim2.fromOffset(0,0),
            ElasticBehavior = Enum.ElasticBehavior.Always, ScrollingDirection = Enum.ScrollingDirection.Y,
        }, columns)
        for _, column in ipairs({left,right}) do
            padding(column,3,14,3,27)
            create("UIListLayout", {Padding = UDim.new(0,14), SortOrder = Enum.SortOrder.LayoutOrder}, column)
        end

        local tab = {Name=name, Button=tabButton, Rail=rail, Glyph=glyph, IconParts=iconParts, Caption=caption, Page=page, Left=left, Right=right, Sections=0, Window=window}
        table.insert(window.Tabs, tab)

        function window:SelectTab(selected)
            if self.ActiveTab == selected then return end
            local previous = self.ActiveTab
            self.ActiveTab = selected
            for _, item in ipairs(self.Tabs) do
                local active = item == selected
                tween(item.Button, PAGE, {BackgroundTransparency = active and 0 or 1})
                tween(item.Glyph, PAGE, {TextColor3 = active and COLORS.white or COLORS.muted})
                for _, iconPart in ipairs(item.IconParts or {}) do
                    tween(iconPart, PAGE, {BackgroundColor3 = active and COLORS.white or COLORS.muted})
                end
                tween(item.Caption, PAGE, {TextColor3 = active and COLORS.white or COLORS.dim})
                item.Rail.Visible = active
            end
            if previous then
                tween(previous.Page, TweenInfo.new(.12, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {Position = UDim2.fromOffset(14,25)})
                task.delay(.12, function() if self.ActiveTab ~= previous then previous.Page.Visible = false end end)
            end
            selected.Page.Visible = true; selected.Page.Position = UDim2.fromOffset(34,25)
            tween(selected.Page, PAGE, {Position = UDim2.fromOffset(24,25)})
        end
        tabButton.MouseButton1Click:Connect(function() window:SelectTab(tab) end)
        if not window.ActiveTab then window:SelectTab(tab) end

        function tab:AddSection(config)
            config = config or {}; self.Sections += 1
            local target = config.Column == "Right" and self.Right or (config.Column == "Left" and self.Left or (self.Sections%2 == 0 and self.Right or self.Left))
            local section = create("Frame", {
                Size = UDim2.new(1,0,0,154), AutomaticSize = Enum.AutomaticSize.Y,
                BackgroundColor3 = COLORS.card, BorderSizePixel = 0, ClipsDescendants = true,
            }, target)
            round(section,15); outline(section, COLORS.border, 1.5, .05)
            local headerPart = create("Frame", {Size = UDim2.new(1,0,0,95), BackgroundTransparency = 1}, section)
            local sectionTitle = text(headerPart, config.Title or "Section", 16, COLORS.white, true)
            sectionTitle.Position = UDim2.fromOffset(22,14); sectionTitle.Size = UDim2.new(1,-72,0,28)
            local description = text(headerPart, config.Description or "Example section", 13, COLORS.dim, false)
            description.Position = UDim2.fromOffset(22,45); description.Size = UDim2.new(1,-46,0,24)
            makeLock(headerPart)

            local master = create("Frame", {Position = UDim2.fromOffset(0,95), Size = UDim2.new(1,0,0,57), BackgroundTransparency = 1}, section)
            create("Frame", {Size = UDim2.new(1,0,0,1), BackgroundColor3 = COLORS.divider, BorderSizePixel = 0}, master)
            local masterIcon = makeSlidersIcon(master)
            masterIcon.Position = UDim2.fromOffset(25,14)
            local itemsClip = create("Frame", {
                Position = UDim2.fromOffset(0,152), Size = UDim2.new(1,0,0,0),
                BackgroundTransparency = 1, ClipsDescendants = true,
            }, section)
            local items = create("Frame", {
                Size = UDim2.new(1,0,0,0), AutomaticSize = Enum.AutomaticSize.Y,
                BackgroundTransparency = 1,
            }, itemsClip)
            local itemsLayout = create("UIListLayout", {SortOrder = Enum.SortOrder.LayoutOrder}, items)
            local sectionExpanded = config.Enabled ~= false
            local sectionTransition = 0

            local function contentHeight()
                return math.max(0, itemsLayout.AbsoluteContentSize.Y / math.max(scaler.Scale, 0.01))
            end

            local function setSectionExpanded(state, instant)
                sectionExpanded = state == true
                sectionTransition += 1
                local transitionId = sectionTransition
                itemsClip.Visible = true
                if sectionExpanded then
                    local targetHeight = contentHeight()
                    if instant then
                        itemsClip.Size = UDim2.new(1,0,0,targetHeight)
                    else
                        tween(itemsClip, DROP, {Size = UDim2.new(1,0,0,targetHeight)})
                    end
                else
                    if instant then
                        itemsClip.Size = UDim2.new(1,0,0,0)
                        itemsClip.Visible = false
                    else
                        tween(itemsClip, DROP, {Size = UDim2.new(1,0,0,0)})
                        task.delay(DROP.Time, function()
                            if transitionId == sectionTransition and not sectionExpanded then
                                itemsClip.Visible = false
                            end
                        end)
                    end
                end
            end

            local masterSwitch = makeSwitch(master, sectionExpanded, function(state)
                setSectionExpanded(state, false)
                if config.Callback then task.spawn(config.Callback, state) end
            end)
            masterSwitch.Instance.AnchorPoint = Vector2.new(1,.5)
            masterSwitch.Instance.Position = UDim2.new(1,-20,.5,0)

            local function refreshSectionHeight()
                if sectionExpanded then
                    itemsClip.Size = UDim2.new(1,0,0,contentHeight())
                end
            end
            itemsLayout:GetPropertyChangedSignal("AbsoluteContentSize"):Connect(refreshSectionHeight)
            table.insert(scaleRefreshers, refreshSectionHeight)
            setSectionExpanded(sectionExpanded, true)

            local sectionObject = {
                Instance=section, Items=items, Master=masterSwitch,
                SetExpanded=function(_,state) masterSwitch.Set(state) end,
                IsExpanded=function() return sectionExpanded end,
            }

            function sectionObject:AddToggle(data)
                data = data or {}
                local row = create("Frame", {Size = UDim2.new(1,0,0,47), BackgroundTransparency = 1}, items)
                local caption = text(row, data.Name or "Toggle", 15, COLORS.text, true)
                caption.Position = UDim2.fromOffset(27,4); caption.Size = UDim2.new(1,-110,1,-8)
                local control = makeSwitch(row, data.Default == true, data.Callback)
                control.Instance.AnchorPoint=Vector2.new(1,.5); control.Instance.Position=UDim2.new(1,-20,.5,0)
                return control
            end

            function sectionObject:AddButton(data)
                data = data or {}
                local row = create("Frame", {Size=UDim2.new(1,0,0,54), BackgroundTransparency=1}, items)
                local button = create("TextButton", {Position=UDim2.fromOffset(22,6), Size=UDim2.new(1,-44,0,41), BackgroundColor3=COLORS.control, BorderSizePixel=0, Text=data.Name or "Example Button", Font=Enum.Font.GothamBold, TextSize=14, TextColor3=COLORS.text, AutoButtonColor=false}, row)
                round(button,8); outline(button,Color3.fromRGB(58,57,65),1,0); addHover(button,COLORS.control,COLORS.controlHover)
                button.MouseButton1Down:Connect(function() tween(button,FAST,{Size=UDim2.new(1,-50,0,38),Position=UDim2.fromOffset(25,8)}) end)
                button.MouseButton1Up:Connect(function() tween(button,FAST,{Size=UDim2.new(1,-44,0,41),Position=UDim2.fromOffset(22,6)}); if data.Callback then task.spawn(data.Callback) end end)
                return button
            end

            return sectionObject
        end
        return tab
    end

    UserInputService.InputBegan:Connect(function(input,processed)
        if not processed and input.KeyCode==(options.ToggleKey or Enum.KeyCode.RightShift) then
            shell.Visible=not shell.Visible
            shadow.Visible=shell.Visible
            outerBorder.Visible=shell.Visible
            blur.Enabled=shell.Visible
        end
    end)
    screen.Destroying:Connect(function() if blur and blur.Parent then blur:Destroy() end end)
    return window
end

-- ══════════════ ส่วนวาปเข้าประตู + เลือกด่าน + เริ่มเกม (ยิง Remote ตรง) ══════════════
local StarterGui = game:GetService("StarterGui")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local DOOR_POS = Vector3.new(-43, 195, -491)
local STEP_STUDS = 4

local function notify(msg)
    pcall(function() StarterGui:SetCore("SendNotification", {Title = "Zenthra", Text = tostring(msg), Duration = 5}) end)
end

local window = Zenthra:CreateWindow({
    Title = "Zenthra UI",
    Blur = 0,
    ToggleKey = Enum.KeyCode.RightShift,
})
local farmTab = window:AddTab("ฟาม", "grid")
local section = farmTab:AddSection({
    Title = "ประตูเลือกด่าน",
    Description = "เลือกด่านฝั่งขวาก่อน แล้วกดปุ่มนี้ครั้งเดียว",
    Column = "Left",
})

local function guiVisible(obj)
    local cur = obj
    while cur and cur:IsA("GuiObject") do
        if not cur.Visible then return false end
        cur = cur.Parent
    end
    local sg = obj:FindFirstAncestorWhichIsA("ScreenGui")
    return sg == nil or sg.Enabled
end

local function clickButton(btn)
    local fired = 0
    for _, sig in ipairs({"MouseButton1Click", "Activated", "MouseButton1Down", "MouseButton1Up"}) do
        local ok, conns = pcall(function() return getconnections(btn[sig]) end)
        if ok and conns then
            for _, c in ipairs(conns) do pcall(function() c:Fire() end); fired += 1 end
        end
    end
    if fired == 0 and firesignal then
        pcall(function() firesignal(btn.MouseButton1Click); fired += 1 end)
        pcall(function() firesignal(btn.Activated); fired += 1 end)
    end
    return fired
end

local function findGreenie()
    local gui = playerGui:FindFirstChild("LevelSelectGui")
    local b = gui and gui:FindFirstChild("namek", true)
    if b and b:IsA("GuiButton") then return b end
end

local function waitFor(fn, timeout)
    local t = os.clock()
    while os.clock() - t < timeout do
        local v = fn()
        if v then return v end
        task.wait(0.2)
    end
end

local function stepForward(char, root)
    local hum = char:FindFirstChildOfClass("Humanoid")
    if not hum then return end
    local target = root.Position + root.CFrame.LookVector * STEP_STUDS
    hum:MoveTo(target)
    local done = false
    local conn = hum.MoveToFinished:Connect(function() done = true end)
    local t = os.clock()
    while not done and os.clock() - t < 1.5 do task.wait(0.05) end
    conn:Disconnect()
end

local selectLevelAndConfirm
local startGame

-- ══════════════ เลือกด่าน Infinite / Act 1-6 + ล็อคตามจำนวนด่านที่ผ่าน ══════════════
local LEVELS = {"Infinite", "Act 1", "Act 2", "Act 3", "Act 4", "Act 5", "Act 6"}
local selectedLevel = 1

local HttpSvc = game:GetService("HttpService")
local CLEARED_FILE = "Zenthra_cleared.json"
local clearedCount = 0

-- โหลดค่าที่จำไว้ (ตอนอยู่ในเกม หน้าเลือกด่านจะไม่มี ใช้ค่าล่าสุดแทน)
pcall(function()
    if isfile and readfile and isfile(CLEARED_FILE) then
        local data = HttpSvc:JSONDecode(readfile(CLEARED_FILE))
        if type(data.cleared) == "number" then clearedCount = data.cleared end
    end
end)

-- อ่านจากป้าย Planet Greenie "N/6"
local function readClearedFromGui()
    local node = playerGui:FindFirstChild("LevelSelectGui")
    for _, n in ipairs({"MapSelect","Main","Wrapper","Container","namek","Main","Main","LevelsCleared","V"}) do
        node = node and node:FindFirstChild(n)
    end
    if node and node:IsA("TextLabel") then
        local a = node.Text:match("(%d+)%s*/%s*%d+")
        a = tonumber(a)
        if a and a ~= clearedCount then
            clearedCount = a
            pcall(function()
                if writefile then writefile(CLEARED_FILE, HttpSvc:JSONEncode({cleared = a})) end
            end)
        end
        return true
    end
    return false
end
pcall(readClearedFromGui)

-- i=1 Infinite, i=2 Act 1 ... i=7 Act 6
local function isUnlocked(i)
    if i <= 2 then return true end
    return clearedCount >= i - 2      -- Act k ต้องผ่านอย่างน้อย k-1 ด่าน
end

local levelSection = farmTab:AddSection({
    Title = "เลือกด่าน",
    Description = "✔ = เลือกอยู่, 🔒 = ยังไม่ผ่านด่านก่อนหน้า",
    Column = "Right",
})

local levelButtons = {}
local function refreshLevelButtons()
    for i, b in ipairs(levelButtons) do
        if isUnlocked(i) then
            local cleared = i >= 2 and (i - 1) <= clearedCount
            b.Text = (i == selectedLevel and "✔  " or "") .. LEVELS[i] .. (cleared and "  (ผ่านแล้ว)" or "")
            b.TextColor3 = COLORS.text
        else
            b.Text = "🔒  " .. LEVELS[i]
            b.TextColor3 = COLORS.muted
        end
    end
end

for i, name in ipairs(LEVELS) do
    levelButtons[i] = levelSection:AddButton({
        Name = name,
        Callback = function()
            if not isUnlocked(i) then
                notify("🔒 " .. name .. " ยังล็อค: ต้องผ่าน " .. LEVELS[i - 1] .. " ก่อน")
                return
            end
            selectedLevel = i
            refreshLevelButtons()
        end,
    })
end
refreshLevelButtons()

-- ══════════════ Remote (ยืนยันจาก Remote Spy) ══════════════
local C2S = ReplicatedStorage:WaitForChild("endpoints"):WaitForChild("client_to_server")

local LOBBY = "_lobbytemplategreen5"   -- ค่าสำรอง ถ้าหา lobby อัตโนมัติไม่เจอ
local DIFFICULTY_ACT = "Normal"       -- Act 1-6 (ยืนยันจาก spy)
local DIFFICULTY_INF = "Hard"         -- Infinite (ยืนยันจาก spy)

-- Act 6 = namek_level_6 ยืนยันจาก spy แล้ว / Act 1-5 ใช้รูปแบบเดียวกัน
local LEVEL_IDS = {
    ["Infinite"] = "namek_infinite",
    ["Act 1"] = "namek_level_1",
    ["Act 2"] = "namek_level_2",
    ["Act 3"] = "namek_level_3",
    ["Act 4"] = "namek_level_4",
    ["Act 5"] = "namek_level_5",
    ["Act 6"] = "namek_level_6",
}

-- หา lobby ที่ใกล้ตัวละครที่สุด (ชื่อ lobby เปลี่ยนไปตามประตู: green4/5/6)
local function findNearestLobby()
    local char = player.Character
    local root = char and char:FindFirstChild("HumanoidRootPart")
    if not root then return nil end
    local best, bestDist
    for _, d in ipairs(workspace:GetDescendants()) do
        if d.Name:sub(1, 14) == "_lobbytemplate" and (d:IsA("Model") or d:IsA("Folder") or d:IsA("BasePart")) then
            local pos
            if d:IsA("Model") then
                local ok, pivot = pcall(function() return d:GetPivot().Position end)
                pos = ok and pivot
            elseif d:IsA("BasePart") then
                pos = d.Position
            else
                local part = d:FindFirstChildWhichIsA("BasePart", true)
                pos = part and part.Position
            end
            if pos then
                local dist = (pos - root.Position).Magnitude
                if not bestDist or dist < bestDist then best, bestDist = d.Name, dist end
            end
        end
    end
    return best
end

local currentLobby = LOBBY

selectLevelAndConfirm = function()
    if not isUnlocked(selectedLevel) then
        notify("🔒 ด่านนี้ยังล็อค")
        return false
    end
    local level = LEVELS[selectedLevel]
    local id = LEVEL_IDS[level]
    local diff = (level == "Infinite") and DIFFICULTY_INF or DIFFICULTY_ACT
    currentLobby = findNearestLobby() or LOBBY
    warn("[Zenthra] lobby:", currentLobby, "level:", id, "diff:", diff)

    local ok, res1, res2 = pcall(function()
        local a = C2S.request_join_lobby:InvokeServer(currentLobby)
        task.wait(0.3)
        local b = C2S.request_lock_level:InvokeServer(currentLobby, id, false, diff)
        return a, b
    end)
    warn("[Zenthra] join =", tostring(res1), "| lock =", tostring(res2))
    if ok then
        notify("เลือก " .. level .. " (" .. currentLobby .. ")")
        return true
    end
    notify("Select ไม่ผ่าน: " .. tostring(res1))
    return false
end

startGame = function()
    local ok, res = pcall(function()
        return C2S.request_start_game:InvokeServer(currentLobby)
    end)
    warn("[Zenthra] start =", tostring(res))
    notify(ok and "เริ่มเกมแล้ว" or ("เริ่มเกมไม่ได้: " .. tostring(res)))
    return ok
end

-- ══════════════ ระบบตั้งค่า (จำค่าเปิด/ปิดข้ามรอบ) ══════════════
local HttpService = game:GetService("HttpService")
local SETTINGS_FILE = "Zenthra_settings.json"
local settings = {Lobby = false, Place = false, Skip = false, Start = false}

pcall(function()
    if isfile and readfile and isfile(SETTINGS_FILE) then
        local data = HttpService:JSONDecode(readfile(SETTINGS_FILE))
        for k in pairs(settings) do
            if type(data[k]) == "boolean" then settings[k] = data[k] end
        end
    end
end)

local function saveSettings()
    pcall(function()
        if writefile then writefile(SETTINGS_FILE, HttpService:JSONEncode(settings)) end
    end)
end

-- ══════════════ ตั้งค่าการวางยูนิต / Skip ══════════════
local MAX_TRIES = 15       -- ลองตัวเดิมกี่ครั้งก่อนสลับไปท้ายคิว (ไม่ทิ้งตัวไหน)
local RETRY_DELAY = 1.5    -- วินาที รอระหว่างลองใหม่ (กรณีวางพลาดที่ไม่ใช่เรื่องเงิน)
local PLACE_DELAY = 0.6    -- วินาที หน่วงหลังวางสำเร็จ
local SKIP_INTERVAL = 3    -- วินาที ระหว่างส่ง vote_wave_skip
local WAIT_MONEY = 0.5     -- วินาที เช็กเงินซ้ำระหว่างรอเงินให้พอ

-- รหัสยูนิตแต่ละตัว (ได้จาก spy ตามลำดับที่คุณวาง) ตั้งชื่อเองได้
local U1 = "{919b37b8-c32b-46c4-a5e9-288b3a3aacc1}"
local U2 = "{1f7d7fc8-72aa-4136-8b69-aa5758d35153}"
local U3 = "{dbc09d97-a6ff-4dd1-a2bf-70df554a409d}"
local U4 = "{0ba4f4b2-20d6-4fd1-8851-31eb42221ff8}"
local U5 = "{b526ab84-8f10-481e-ba95-4cdd594734c1}"
local U6 = "{8720df30-b6b0-4b55-b960-a1449e0a03c3}"

-- ราคายูนิต (ดูจากแถบยูนิตในเกม) ใส่แล้วจะวาง "ตัวที่ถูกที่สุดก่อน" ได้ตั้งแต่รอบแรก
-- ตัวอย่าง: [U1] = 1400,  (เอา -- ข้างหน้าออกแล้วแก้เลข)
local MANUAL_COSTS = {
    -- [U1] = 0,
    -- [U2] = 0,
    -- [U3] = 0,
    -- [U4] = 0,
    -- [U5] = 0,
    -- [U6] = 0,
}

-- ลำดับการวาง {รหัสยูนิต, X, Y, Z} เรียงตามที่คุณวางใน spy (แก้/เพิ่ม/ลบได้)
local PLACEMENTS = {
    {U1, -2948.835, 91.806, -703.637},
    {U2, -2953.035, 91.806, -700.821},
    {U4, -2953.611, 91.806, -697.769},
    {U3, -2949.563, 91.806, -694.693},
    {U5, -2947.317, 91.806, -699.200},
    {U5, -2943.587, 91.806, -694.771},
    {U5, -2942.164, 91.806, -699.359},
    {U6, -2938.050, 91.806, -697.625},
    {U6, -2938.521, 91.806, -692.486},
    {U6, -2938.153, 91.806, -689.148},
    {U6, -2943.650, 91.806, -689.514},
}

local placing = false
local placeGen = 0
local skipping = false
local voting = false

-- อ่านเงินจากป้าย "2207 ¥" กลางล่างจอ (เลือกป้ายที่ตัวใหญ่สุดที่เป็นตัวเลข+¥ ล้วน ๆ)
local moneyLabel
local function parseMoney(label)
    local t = label.Text:gsub("<[^>]+>", "")
    local function hasYen(str) return str:find("¥", 1, true) or str:find("￥", 1, true) end
    local digits = t:gsub("[¥￥%s]", "")
    if not digits:match("^[%d,%.]+$") then return nil end
    if hasYen(t) then return tonumber((digits:gsub(",", ""))) end
    -- กรณีตัวเลขกับ ¥ แยกเป็นคนละป้าย (พี่น้องกัน)
    local parent = label.Parent
    if parent then
        for _, sib in ipairs(parent:GetChildren()) do
            if sib ~= label and sib:IsA("TextLabel") and hasYen(sib.Text) then
                return tonumber((digits:gsub(",", "")))
            end
        end
    end
end

local function getMoney()
    if moneyLabel and moneyLabel.Parent then
        local v = parseMoney(moneyLabel)
        if v then return v end
    end
    moneyLabel = nil
    local camera = workspace.CurrentCamera
    local minY = camera and camera.ViewportSize.Y * 0.5 or 0
    local bestY
    -- ป้ายเงินอยู่เหนือแถบยูนิต ในครึ่งล่างของจอ เลือกอันที่อยู่สูงสุด (ป้ายราคาในช่องยูนิตอยู่ต่ำกว่า)
    for _, g in ipairs(playerGui:GetChildren()) do
        if g.Name ~= "ZenthraUI" then
            for _, d in ipairs(g:GetDescendants()) do
                if d:IsA("TextLabel") and d.Text ~= "" and parseMoney(d) and guiVisible(d) then
                    local y = d.AbsolutePosition.Y
                    if y >= minY and (not bestY or y < bestY) then
                        moneyLabel, bestY = d, y
                    end
                end
            end
        end
    end
    if moneyLabel then
        warn("[Zenthra] ป้ายเงินที่ใช้:", moneyLabel:GetFullName(), "| ข้อความ =", moneyLabel.Text)
    end
    return moneyLabel and parseMoney(moneyLabel) or nil
end

-- ราคาต่อยูนิต: ใส่เองได้ (เช่น COSTS[U1] = 1400) ถ้าไม่ใส่ สคริปต์จะเรียนรู้เองจากเงินที่ลดลงหลังวางครั้งแรก
local COSTS = {}
local COSTS_FILE = "Zenthra_costs.json"
-- โหลดราคาที่เรียนรู้ไว้จากรอบก่อน (รอบถัดไปจะรู้ราคาตั้งแต่ต้น)
pcall(function()
    if isfile and readfile and isfile(COSTS_FILE) then
        local data = HttpService:JSONDecode(readfile(COSTS_FILE))
        for k, v in pairs(data) do
            if type(v) == "number" then COSTS[k] = v end
        end
    end
end)
for k, v in pairs(MANUAL_COSTS) do COSTS[k] = v end   -- ราคาที่ใส่เองสำคัญสุด
local function saveCosts()
    pcall(function()
        if writefile then writefile(COSTS_FILE, HttpService:JSONEncode(COSTS)) end
    end)
end

-- นับ Model ในแมพที่อยู่ใกล้จุดวาง (ใช้เป็นตัวสำรองเมื่ออ่านเงินไม่ได้เท่านั้น)
local function modelsNear(tx, tz)
    local n = 0
    for _, m in ipairs(workspace:GetDescendants()) do
        if m:IsA("Model") and not Players:GetPlayerFromCharacter(m) then
            local ok, pv = pcall(function() return m:GetPivot() end)
            if ok then
                local dx, dz = pv.X - tx, pv.Z - tz
                if dx * dx + dz * dz <= 12 then n += 1 end
            end
        end
    end
    return n
end

-- นับข้อความ "Not enough money!" ที่เห็นอยู่บนจอ
local function noMoneyCount()
    local n = 0
    for _, g in ipairs(playerGui:GetChildren()) do
        if g.Name ~= "ZenthraUI" then
            for _, d in ipairs(g:GetDescendants()) do
                if d:IsA("TextLabel") and d.Text ~= "" and d.Text:lower():find("not enough money", 1, true) and guiVisible(d) then
                    n += 1
                end
            end
        end
    end
    return n
end

-- พยายามหาราคายูนิตจากช่องในแถบยูนิต (ช่องที่ชื่อหรือแอตทริบิวต์ตรงกับรหัสยูนิต)
local costLookedUp = {}
local function guiCost(id)
    if costLookedUp[id] then return COSTS[id] end
    costLookedUp[id] = true
    pcall(function()
        for _, g in ipairs(playerGui:GetChildren()) do
            if g.Name ~= "ZenthraUI" then
                for _, d in ipairs(g:GetDescendants()) do
                    local match = d.Name == id
                    if not match then
                        for _, v in pairs(d:GetAttributes()) do
                            if v == id then match = true; break end
                        end
                    end
                    if match then
                        for _, x in ipairs(d:GetDescendants()) do
                            if x:IsA("TextLabel") and (x.Text:find("¥", 1, true) or x.Text:find("￥", 1, true)) then
                                local digits = x.Text:gsub("<[^>]+>", ""):gsub("[¥￥%s,]", "")
                                local v = tonumber(digits)
                                if v then COSTS[id] = v; warn("[Zenthra] ราคาจาก GUI", id, "=", v); return end
                            end
                        end
                    end
                end
            end
        end
    end)
    return COSTS[id]
end

-- พิมพ์ป้ายที่มี ¥ ที่เห็นบนจอลง F9 (ไว้ช่วยหาว่าราคายูนิตอยู่ป้ายไหน)
local function dumpYenLabels()
    local n = 0
    for _, g in ipairs(playerGui:GetChildren()) do
        if g.Name ~= "ZenthraUI" then
            for _, d in ipairs(g:GetDescendants()) do
                if d:IsA("TextLabel") and d.Text ~= "" and (d.Text:find("¥", 1, true) or d.Text:find("￥", 1, true)) and guiVisible(d) then
                    n += 1
                    if n <= 20 then warn("[Zenthra] ป้าย ¥:", d:GetFullName(), "| =", d.Text) end
                end
            end
        end
    end
end

local warnedNoMoney = false
-- คืนค่า: สำเร็จไหม, เหตุผล, รอเงินไหม (true = รอเงินจริง, "soft" = เซิร์ฟเวอร์ปฏิเสธโดยไม่รู้สาเหตุ)
local function tryPlace(item)
    local id, tx, tz = item[1], item[2], item[4]
    local need = COSTS[id] or guiCost(id)
    local before = getMoney()
    if not before and not warnedNoMoney then
        warnedNoMoney = true
        notify("อ่านป้ายเงินไม่ได้ ใช้วิธีสำรอง (ส่งบรรทัดใน F9 ให้ผม)")
    end

    -- เงินยังไม่ถึงราคา: รอ ไม่ยิง remote
    if need and before and before < need then
        return false, "รอเงิน " .. tostring(before) .. "/" .. tostring(need), true
    end

    -- ปิดสวิตช์ระหว่างคิดอยู่ ห้ามยิงวางเพิ่ม
    if not placing or not alive() then return false, "ปิดแล้ว", true end

    local near0 = modelsNear(tx, tz)
    local nm0 = noMoneyCount()
    local ok, res = pcall(function()
        return C2S.spawn_unit:InvokeServer(id, CFrame.new(item[2], item[3], item[4]))
    end)
    warn("[Zenthra] spawn_unit | ok =", tostring(ok), "| res =", tostring(res), "| เงินก่อน =", tostring(before), "| ราคา =", tostring(need))
    if not ok then return false, "เรียก remote ไม่สำเร็จ" end
    if res == false then
        -- ยังไม่รู้ราคา: ส่วนใหญ่คือเงินไม่พอ ให้รอแล้วลองใหม่
        if not need then return false, "เซิร์ฟเวอร์ปฏิเสธ (อาจเงินไม่พอ)", "soft" end
        return false, "เซิร์ฟเวอร์ปฏิเสธ"
    end

    task.wait(0.9)
    if noMoneyCount() > nm0 then return false, "เงินไม่พอ", true end
    local after = getMoney()

    -- ตัวยืนยันหลัก: เงินต้องลดลงจริง (อย่างน้อย 60% ของราคา ถ้ารู้ราคา)
    if before and after then
        local drop = before - after
        local threshold = need and need * 0.6 or 1
        if drop >= threshold then
            if not COSTS[id] then
                COSTS[id] = drop
                saveCosts()
                warn("[Zenthra] เรียนรู้ราคา", id, "=", drop)
            end
            return true
        end
        -- เงินไม่ลดตามคาด (อาจมีรายได้เข้าพอดี) เช็กว่ามียูนิตโผล่ที่จุดวางไหม กันวางซ้ำ
        if modelsNear(tx, tz) > near0 then return true end
        return false, "เงินไม่ลด (" .. tostring(before) .. " → " .. tostring(after) .. ")"
    end

    -- อ่านเงินไม่ได้: สำรองด้วย Model ที่โผล่ใหม่ที่จุดวาง
    if modelsNear(tx, tz) > near0 then return true end
    return false, "ยืนยันไม่ได้ว่าวางสำเร็จ"
end

local function runPlacing(gen)
    -- วางตามลำดับ ตัวไหนเงินยังไม่พอจะรอจนพอแล้ววางทันที
    pcall(dumpYenLabels)
    local queue = {}
    for i, item in ipairs(PLACEMENTS) do
        queue[i] = {item = item, n = i, tries = 0, total = 0, soft = 0}
    end
    local total = #queue
    local done = 0

    while placing and alive() and gen == placeGen and #queue > 0 do
        -- เลือกตัวที่ "ถูกที่สุด" ในบรรดาตัวที่เงินพอ (ราคาเท่ากันใช้ลำดับในตาราง)
        -- ตัวที่ยังไม่รู้ราคาจะถูกจัดไว้ท้ายสุด
        local money = getMoney()
        local pick, pickKey
        for i, e in ipairs(queue) do
            local need = COSTS[e.item[1]] or guiCost(e.item[1])
            if not need or not money or money >= need then
                local key = need or math.huge
                if not pickKey or key < pickKey then
                    pick, pickKey = i, key
                end
            end
        end
        if not pick then
            -- ไม่มีตัวไหนซื้อไหว รอเงินเข้าแล้วเช็กใหม่
            task.wait(WAIT_MONEY)
            continue
        end
        local entry = table.remove(queue, pick)
        local ok, why, waiting = tryPlace(entry.item)

        if waiting == "soft" then
            entry.soft += 1
            if entry.soft > 60 then   -- ถูกปฏิเสธซ้ำนานเกินไป ถือว่าเป็นการวางพลาดจริง
                waiting = nil
                why = "ถูกปฏิเสธซ้ำ: " .. tostring(why)
            end
        end

        if waiting then
            -- แค่รอเงิน ไม่นับเป็นการลองพลาด ย้ายไปท้ายคิวให้ตัวอื่นที่เงินพอวางก่อน
            table.insert(queue, entry)
            task.wait(WAIT_MONEY)
            continue
        end

        if ok then
            done += 1
            notify("วางแล้ว " .. done .. "/" .. total)
            task.wait(PLACE_DELAY)
        else
            entry.tries += 1
            entry.total += 1
            if entry.total >= 80 then
                warn("[Zenthra] ยอมแพ้ตัวที่", entry.n, "หลังลอง 80 ครั้ง:", tostring(why))
                notify("ข้ามตัวที่ " .. entry.n .. " (วางไม่ได้)")
                total -= 1
                task.wait(RETRY_DELAY)
                continue
            end
            if entry.tries >= MAX_TRIES then
                warn("[Zenthra] ตัวที่", entry.n, "ยังวางไม่ได้:", tostring(why), "(จะลองใหม่ต่อ)")
                entry.tries = 0
                table.insert(queue, entry)         -- ไปท้ายคิว
            else
                table.insert(queue, 1, entry)      -- ลองตัวเดิมต่อ
            end
            task.wait(RETRY_DELAY)
        end
    end
    if gen == placeGen then
        if placing then notify("วางยูนิตครบ " .. done .. "/" .. total) end
        placing = false
    end
end

local function startPlacing()
    -- เริ่มรอบวางใหม่เสมอ (ตัดรอบเก่าที่ค้างอยู่ทิ้ง)
    placeGen += 1
    local gen = placeGen
    placing = true
    task.spawn(runPlacing, gen)
end

local function startSkipping()
    if skipping then return end
    skipping = true
    task.spawn(function()
        -- ข้ามเวฟเรื่อย ๆ จนกว่าจะปิดสวิตช์ หรือเกมจบ (สคริปต์ถูกปิดตอนย้ายฉาก)
        while skipping and alive() do
            pcall(function() C2S.vote_wave_skip:InvokeServer() end)
            task.wait(SKIP_INTERVAL)
        end
    end)
end

-- หาป้าย "Vote start" ที่เห็นอยู่ และปุ่ม Yes ในกล่องเดียวกัน
local function findVoteUI()
    for _, g in ipairs(playerGui:GetChildren()) do
        if g.Name ~= "ZenthraUI" then
            for _, d in ipairs(g:GetDescendants()) do
                if d:IsA("TextLabel") and d.Text ~= "" and d.Text:lower():find("vote start", 1, true) and guiVisible(d) then
                    local cur = d.Parent
                    for _ = 1, 4 do
                        if not cur or cur == g then break end
                        for _, x in ipairs(cur:GetDescendants()) do
                            if x:IsA("GuiButton") then
                                local label = x:IsA("TextButton") and x.Text or ""
                                if label == "" then
                                    local tl = x:FindFirstChildWhichIsA("TextLabel", true)
                                    label = tl and tl.Text or ""
                                end
                                if label:lower():gsub("%s+", "") == "yes" then return d, x end
                            end
                        end
                        cur = cur.Parent
                    end
                    return d, nil
                end
            end
        end
    end
end

local function startVoting()
    if voting then return end
    voting = true
    task.spawn(function()
        -- ส่ง vote_start + กดปุ่ม Yes ซ้ำ ๆ จนกว่ากล่อง Vote start จะหายไป (สูงสุดประมาณ 90 วินาที)
        for attempt = 1, 45 do
            if not settings.Start or not alive() then break end
            local ok, res = pcall(function() return C2S.vote_start:InvokeServer() end)
            warn("[Zenthra] vote_start ครั้งที่", attempt, "| ok =", tostring(ok), "| res =", tostring(res))
            local label, yesBtn = findVoteUI()
            if yesBtn then clickButton(yesBtn) end
            task.wait(2)
            if attempt >= 2 and not findVoteUI() then break end
        end
        voting = false
    end)
end

-- ══════════════ ลำดับในล็อบบี้: วาป → Greenie → เลือกด่าน → เริ่มเกม ══════════════
local lobbyBusy = false
local function runLobbyFlow()
    if lobbyBusy then return end
    lobbyBusy = true
    task.spawn(function()
        local ok, err = pcall(function()
            local char = player.Character
            local root = char and char:FindFirstChild("HumanoidRootPart")
            if not root then notify("ไม่เจอตัวละคร"); return end

            root.CFrame = CFrame.new(DOOR_POS)
            task.wait(0.4)
            stepForward(char, root)

            -- เปิดหน้า Planet Greenie (ถ้าไม่เปิดก็ไม่เป็นไร ยิง remote ต่อได้)
            local btn = waitFor(function()
                local b = findGreenie()
                return b and guiVisible(b) and b or nil
            end, 3)
            if btn then
                task.wait(0.3)
                clickButton(btn)
                task.wait(0.6)
            end

            -- อ่านจำนวนด่านที่ผ่านล่าสุดก่อนเช็กล็อค
            pcall(readClearedFromGui)
            pcall(refreshLevelButtons)

            if selectLevelAndConfirm() then
                task.wait(1)
                startGame()
            end
        end)
        if not ok then notify("error: " .. tostring(err)) end
        lobbyBusy = false
    end)
end

section:AddButton({
    Name = "วาปเข้าประตู + เลือกด่าน + เริ่มเกม",
    Callback = runLobbyFlow,
})

-- ══════════════ เมนูเปิด/ปิด (จำค่าไว้ใช้รอบถัดไป) ══════════════
local autoSection = farmTab:AddSection({
    Title = "ออโต้ (เปิด/ปิด)",
    Description = "เปิดแล้วจำค่าไว้ รอบหน้าทำงานเอง",
    Column = "Left",
})

autoSection:AddToggle({
    Name = "ล็อบบี้: เลือกด่าน + เริ่มเกม",
    Default = settings.Lobby,
    Callback = function(v)
        settings.Lobby = v; saveSettings()
        if v then runLobbyFlow() end
    end,
})

autoSection:AddToggle({
    Name = "เริ่มด่านอัตโนมัติ (vote_start)",
    Default = settings.Start,
    Callback = function(v)
        settings.Start = v; saveSettings()
        if v then startVoting() end
    end,
})

autoSection:AddToggle({
    Name = "วางยูนิตอัตโนมัติ",
    Default = settings.Place,
    Callback = function(v)
        settings.Place = v; saveSettings()
        if v then startPlacing() else placing = false end
    end,
})

autoSection:AddToggle({
    Name = "Skip Wave อัตโนมัติ (จนจบเกม)",
    Default = settings.Skip,
    Callback = function(v)
        settings.Skip = v; saveSettings()
        if v then startSkipping() else skipping = false end
    end,
})

-- ══════════════ เริ่มทำงานเองตามค่าที่จำไว้ ══════════════
-- แยกโหมดด้วยสิ่งที่เห็นบนจอ: ป้ายเงิน ¥ / "Vote start" / "Enemies Remaining" = อยู่ในเกม
local function isInGame()
    if getMoney() then return true end
    for _, g in ipairs(playerGui:GetChildren()) do
        if g.Name ~= "ZenthraUI" then
            for _, d in ipairs(g:GetDescendants()) do
                if d:IsA("TextLabel") and d.Text ~= "" then
                    local t = d.Text:lower()
                    if (t:find("vote start", 1, true) or t:find("enemies remaining", 1, true)) and guiVisible(d) then
                        return true
                    end
                end
            end
        end
    end
    return false
end

local function startInGameFeatures()
    if settings.Start then startVoting() end
    if settings.Place then startPlacing() end
    if settings.Skip then startSkipping() end
end

task.defer(function()
    task.wait(2)
    local inGame = waitFor(isInGame, 10)
    local hasLobbyGui = playerGui:FindFirstChild("LevelSelectGui") ~= nil
    warn("[Zenthra] โหมด:", inGame and "ในเกม" or (hasLobbyGui and "ล็อบบี้" or "ไม่ทราบ (ถือว่าในเกม)"), "| ค่าที่จำไว้:", HttpService:JSONEncode(settings))
    if inGame or not hasLobbyGui then
        startInGameFeatures()
    elseif settings.Lobby then
        runLobbyFlow()
    end

    -- เฝ้าดูรอบใหม่: ทุกครั้งที่กล่อง "Vote start" โผล่ขึ้นมาใหม่ (เช่นหลังกดยอมแพ้แล้วเริ่มรอบใหม่)
    -- ให้เริ่มสวิตช์ที่เปิดไว้ใหม่เองทั้งหมด ไม่ต้องปิดเปิด
    local lastVisible = findVoteUI() ~= nil
    while alive() do
        task.wait(1.5)
        pcall(readClearedFromGui)       -- อัปเดตจำนวนด่านที่ผ่านจากหน้าเลือกด่าน
        pcall(refreshLevelButtons)      -- อัปเดตปุ่มล็อค/ปลดล็อค
        local visible = findVoteUI() ~= nil
        if visible and not lastVisible then
            warn("[Zenthra] ตรวจพบรอบใหม่ เริ่มสวิตช์ที่เปิดไว้ใหม่")
            notify("รอบใหม่ เริ่มระบบออโต้อีกครั้ง")
            voting = false
            if settings.Start then startVoting() end
            if settings.Place then startPlacing() end
            if settings.Skip and not skipping then startSkipping() end
        end
        lastVisible = visible
    end
end)

end)
if not __ok then
    warn("[Zenthra] ERROR: " .. tostring(__err))
    pcall(function()
        game:GetService("StarterGui"):SetCore("SendNotification", {Title = "Zenthra ERROR", Text = tostring(__err):sub(1, 180), Duration = 15})
    end)
else
    pcall(function()
        game:GetService("StarterGui"):SetCore("SendNotification", {Title = "Zenthra", Text = "โหลดเสร็จ กด RightShift ซ่อน/แสดง", Duration = 4})
    end)
end
