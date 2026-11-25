-- Zenthra Inspector: แตะ/คลิกที่ปุ่มบนจอ แล้วดูรายชื่อ GUI ที่อยู่ตรงจุดนั้นใน F9 (Developer Console)
local Players = game:GetService("Players")
local UIS = game:GetService("UserInputService")
local GuiService = game:GetService("GuiService")
local StarterGui = game:GetService("StarterGui")
local playerGui = Players.LocalPlayer:WaitForChild("PlayerGui")

if getgenv then
    if getgenv().__ZenthraInspector then getgenv().__ZenthraInspector:Disconnect() end
end

local function notify(msg)
    pcall(function()
        StarterGui:SetCore("SendNotification", {Title = "Inspector", Text = msg, Duration = 4})
    end)
end

local conn = UIS.InputBegan:Connect(function(input)
    if input.UserInputType ~= Enum.UserInputType.MouseButton1
        and input.UserInputType ~= Enum.UserInputType.Touch then
        return
    end

    local inset = GuiService:GetGuiInset()
    local found, seen = {}, {}
    -- ลองทั้งแบบมี/ไม่มี inset เพราะ GUI บางตัวตั้ง IgnoreGuiInset ต่างกัน
    for _, pos in ipairs({input.Position, input.Position + inset}) do
        for _, obj in ipairs(playerGui:GetGuiObjectsAtPosition(pos.X, pos.Y)) do
            if not seen[obj] and not obj:IsDescendantOf(playerGui:FindFirstChild("ZenthraUI") or workspace) then
                seen[obj] = true
                table.insert(found, obj)
            end
        end
    end

    warn("========== [Inspector] ตรงจุดที่แตะมี " .. #found .. " ตัว (บนสุดอยู่ก่อน) ==========")
    for i, obj in ipairs(found) do
        local txt = ""
        if obj:IsA("TextLabel") or obj:IsA("TextButton") then txt = ' | Text="' .. obj.Text .. '"' end
        warn(i .. ". [" .. obj.ClassName .. "] " .. obj:GetFullName() .. txt)
    end
    if found[1] then
        notify(found[1].ClassName .. ": " .. found[1].Name .. " (ดูทั้งหมดใน F9)")
    end
end)

if getgenv then getgenv().__ZenthraInspector = conn end
notify("พร้อมแล้ว แตะปุ่ม Select แล้วเปิด F9 ดูผล")
