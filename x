-- Key UI + Map Loader
-- แก้คีย์ที่ถูกต้องตรงนี้ (ใส่ได้หลายคีย์)
local VALID_KEYS = {
    ["YOUR_KEY_HERE"] = true,
}

local MAPS = {
    {
        name = "Map 1",
        url = "https://api.jnkie.com/api/v1/luascripts/public/59a56528cb295ac2c0a54608321896ea504080ade8424b8f0cb405296cb64fd9/download",
    },
    {
        name = "Map 2",
        url = "https://api.jnkie.com/api/v1/luascripts/public/568c3751bab95f9cbc44e3ed951f91be03031a97202e6e40b62770f6f99fd6dd/download",
    },
}

local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")
local TweenService = game:GetService("TweenService")

-- เลือกที่วาง GUI
local parent
pcall(function() parent = (gethui and gethui()) or game:GetService("CoreGui") end)
if not parent then parent = Players.LocalPlayer:WaitForChild("PlayerGui") end

if parent:FindFirstChild("KeyMapUI") then parent.KeyMapUI:Destroy() end

local function new(class, props, children)
    local inst = Instance.new(class)
    for k, v in pairs(props or {}) do inst[k] = v end
    for _, c in ipairs(children or {}) do c.Parent = inst end
    return inst
end

local function corner(r) return new("UICorner", { CornerRadius = UDim.new(0, r or 8) }) end

local gui = new("ScreenGui", { Name = "KeyMapUI", ResetOnSpawn = false, ZIndexBehavior = Enum.ZIndexBehavior.Sibling })

local main = new("Frame", {
    Size = UDim2.fromOffset(340, 270),
    Position = UDim2.new(0.5, -170, 0.5, -135),
    BackgroundColor3 = Color3.fromRGB(25, 27, 35),
    BorderSizePixel = 0,
    Parent = gui,
}, { corner(12) })

local title = new("TextLabel", {
    Size = UDim2.new(1, -50, 0, 40),
    Position = UDim2.fromOffset(16, 0),
    BackgroundTransparency = 1,
    Text = "🔑 Key System",
    TextColor3 = Color3.fromRGB(255, 255, 255),
    TextXAlignment = Enum.TextXAlignment.Left,
    Font = Enum.Font.GothamBold,
    TextSize = 18,
    Parent = main,
})

local close = new("TextButton", {
    Size = UDim2.fromOffset(28, 28),
    Position = UDim2.new(1, -38, 0, 6),
    BackgroundColor3 = Color3.fromRGB(200, 60, 60),
    Text = "X",
    TextColor3 = Color3.new(1, 1, 1),
    Font = Enum.Font.GothamBold,
    TextSize = 14,
    Parent = main,
}, { corner(6) })
close.MouseButton1Click:Connect(function() gui:Destroy() end)

local keyBox = new("TextBox", {
    Size = UDim2.new(1, -32, 0, 38),
    Position = UDim2.fromOffset(16, 50),
    BackgroundColor3 = Color3.fromRGB(38, 41, 52),
    PlaceholderText = "ใส่คีย์ที่นี่...",
    Text = "",
    TextColor3 = Color3.new(1, 1, 1),
    PlaceholderColor3 = Color3.fromRGB(140, 140, 150),
    Font = Enum.Font.Gotham,
    TextSize = 15,
    ClearTextOnFocus = false,
    Parent = main,
}, { corner(8) })

local checkBtn = new("TextButton", {
    Size = UDim2.new(1, -32, 0, 36),
    Position = UDim2.fromOffset(16, 96),
    BackgroundColor3 = Color3.fromRGB(70, 110, 230),
    Text = "ตรวจสอบคีย์",
    TextColor3 = Color3.new(1, 1, 1),
    Font = Enum.Font.GothamBold,
    TextSize = 15,
    Parent = main,
}, { corner(8) })

local status = new("TextLabel", {
    Size = UDim2.new(1, -32, 0, 20),
    Position = UDim2.fromOffset(16, 138),
    BackgroundTransparency = 1,
    Text = "กรุณาใส่คีย์ก่อน",
    TextColor3 = Color3.fromRGB(180, 180, 190),
    Font = Enum.Font.Gotham,
    TextSize = 13,
    Parent = main,
})

local mapButtons = {}
local unlocked = false

local function setStatus(text, color)
    status.Text = text
    status.TextColor3 = color or Color3.fromRGB(180, 180, 190)
end

local function setUnlocked(state)
    unlocked = state
    for _, b in ipairs(mapButtons) do
        b.BackgroundColor3 = state and Color3.fromRGB(50, 170, 100) or Color3.fromRGB(70, 72, 82)
        b.AutoButtonColor = state
    end
end

for i, map in ipairs(MAPS) do
    local btn = new("TextButton", {
        Size = UDim2.new(1, -32, 0, 38),
        Position = UDim2.fromOffset(16, 166 + (i - 1) * 46),
        BackgroundColor3 = Color3.fromRGB(70, 72, 82),
        Text = "▶ รัน " .. map.name,
        TextColor3 = Color3.new(1, 1, 1),
        Font = Enum.Font.GothamBold,
        TextSize = 15,
        AutoButtonColor = false,
        Parent = main,
    }, { corner(8) })
    mapButtons[i] = btn

    btn.MouseButton1Click:Connect(function()
        if not unlocked then
            setStatus("ต้องใส่คีย์ที่ถูกต้องก่อน", Color3.fromRGB(230, 100, 100))
            return
        end
        setStatus("กำลังโหลด " .. map.name .. "...", Color3.fromRGB(230, 200, 90))
        local ok, err = pcall(function()
            loadstring(game:HttpGet(map.url))()
        end)
        if ok then
            setStatus("รัน " .. map.name .. " สำเร็จ", Color3.fromRGB(90, 220, 130))
        else
            setStatus("ผิดพลาด: " .. tostring(err):sub(1, 40), Color3.fromRGB(230, 100, 100))
        end
    end)
end

local function checkKey()
    local key = keyBox.Text:gsub("^%s+", ""):gsub("%s+$", "")
    if VALID_KEYS[key] then
        setUnlocked(true)
        setStatus("คีย์ถูกต้อง เลือกแมพได้เลย", Color3.fromRGB(90, 220, 130))
    else
        setUnlocked(false)
        setStatus("คีย์ไม่ถูกต้อง", Color3.fromRGB(230, 100, 100))
    end
end

checkBtn.MouseButton1Click:Connect(checkKey)
keyBox.FocusLost:Connect(function(enter) if enter then checkKey() end end)

-- ลากหน้าต่างได้
local dragging, dragStart, startPos
main.InputBegan:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
        dragging, dragStart, startPos = true, input.Position, main.Position
    end
end)
UserInputService.InputChanged:Connect(function(input)
    if dragging and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
        local d = input.Position - dragStart
        main.Position = UDim2.new(startPos.X.Scale, startPos.X.Offset + d.X, startPos.Y.Scale, startPos.Y.Offset + d.Y)
    end
end)
UserInputService.InputEnded:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
        dragging = false
    end
end)

gui.Parent = parent
