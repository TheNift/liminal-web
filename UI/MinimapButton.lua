local _, ns = ...

local MinimapButton = ns:RegisterModule("MinimapButton")

local DragState = {
    IDLE = "IDLE",
    DRAGGING = "DRAGGING",
}

local MINIMAP_SHAPES = {
    ROUND = { true, true, true, true },
    SQUARE = { false, false, false, false },
    ["CORNER-TOPLEFT"] = { false, false, false, true },
    ["CORNER-TOPRIGHT"] = { false, false, true, false },
    ["CORNER-BOTTOMLEFT"] = { false, true, false, false },
    ["CORNER-BOTTOMRIGHT"] = { true, false, false, false },
    ["SIDE-LEFT"] = { false, true, false, true },
    ["SIDE-RIGHT"] = { true, false, true, false },
    ["SIDE-TOP"] = { false, false, true, true },
    ["SIDE-BOTTOM"] = { true, true, false, false },
    ["TRICORNER-TOPLEFT"] = { false, true, true, true },
    ["TRICORNER-TOPRIGHT"] = { true, false, true, true },
    ["TRICORNER-BOTTOMLEFT"] = { true, true, false, true },
    ["TRICORNER-BOTTOMRIGHT"] = { true, true, true, false },
}

local BUTTON_SIZE = 31
local BORDER_SIZE = 53
local BACKGROUND_SIZE = 20
local ICON_SIZE = 18
local ICON_OFFSET_X = 7
local ICON_OFFSET_Y = -6
local MINIMAP_RIM_PADDING = 5

MinimapButton.DragState = DragState
MinimapButton.dragState = DragState.IDLE
MinimapButton.button = nil

local function ComputeMinimapOffset(angleDegrees)
    local radians = math.rad(angleDegrees or 220)
    local cosAngle = math.cos(radians)
    local sinAngle = math.sin(radians)
    local quadrant = 1
    if cosAngle < 0 then
        quadrant = quadrant + 1
    end
    if sinAngle > 0 then
        quadrant = quadrant + 2
    end

    local minimapWidth = (Minimap and Minimap:GetWidth()) or 140
    local minimapHeight = (Minimap and Minimap:GetHeight()) or 140
    local radiusX = (minimapWidth / 2) + MINIMAP_RIM_PADDING
    local radiusY = (minimapHeight / 2) + MINIMAP_RIM_PADDING

    local shapeKey = GetMinimapShape and GetMinimapShape() or "ROUND"
    local quadTable = MINIMAP_SHAPES[shapeKey] or MINIMAP_SHAPES.ROUND

    if quadTable[quadrant] then
        return cosAngle * radiusX, sinAngle * radiusY
    end

    local diagRadiusX = math.sqrt(2 * (radiusX ^ 2)) - 10
    local diagRadiusY = math.sqrt(2 * (radiusY ^ 2)) - 10
    local x = math.max(-radiusX, math.min(cosAngle * diagRadiusX, radiusX))
    local y = math.max(-radiusY, math.min(sinAngle * diagRadiusY, radiusY))
    return x, y
end

function MinimapButton:UpdatePosition(angleDegrees)
    if not self.button or not Minimap then
        return
    end
    local resolvedAngle = angleDegrees
    if resolvedAngle == nil then
        resolvedAngle = ns.Database:Get("minimapAngle") or 220
    end
    local offsetX, offsetY = ComputeMinimapOffset(resolvedAngle)
    self.button:ClearAllPoints()
    self.button:SetPoint("CENTER", Minimap, "CENTER", offsetX, offsetY)
end

function MinimapButton:UpdateAngleFromCursor()
    if not Minimap then
        return
    end
    local centerX, centerY = Minimap:GetCenter()
    if not centerX or not centerY then
        return
    end
    local scale = Minimap:GetEffectiveScale()
    local cursorX, cursorY = GetCursorPosition()
    cursorX = cursorX / scale
    cursorY = cursorY / scale
    local angleDegrees = math.deg(math.atan2(cursorY - centerY, cursorX - centerX)) % 360
    self.currentDragAngle = angleDegrees
    self:UpdatePosition(angleDegrees)
end

function MinimapButton:SetDragState(nextState)
    if self.dragState == nextState then
        return
    end
    self.dragState = nextState
    if not self.button then
        return
    end

    if nextState == DragState.DRAGGING then
        if GameTooltip:GetOwner() == self.button then
            GameTooltip:Hide()
        end
        self.button:SetScript("OnUpdate", function()
            MinimapButton:UpdateAngleFromCursor()
        end)
    else
        self.button:SetScript("OnUpdate", nil)
        if self.currentDragAngle ~= nil then
            ns.Database:Set("minimapAngle", self.currentDragAngle)
            self.currentDragAngle = nil
        end
    end
end

function MinimapButton:RefreshVisibility()
    if not self.button then
        return
    end
    if ns.Database:Get("showMinimapButton") then
        self:UpdatePosition()
        self.button:Show()
    else
        self:SetDragState(DragState.IDLE)
        self.button:Hide()
    end
end

function MinimapButton:Build()
    if self.button or not Minimap then
        return self.button
    end

    local button = CreateFrame("Button", "LiminalWebMinimapButton", Minimap)
    button:SetFrameStrata("MEDIUM")
    button:SetFrameLevel(8)
    button:SetSize(BUTTON_SIZE, BUTTON_SIZE)
    button:SetMovable(true)
    button:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    button:RegisterForDrag("LeftButton")
    button:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")

    local background = button:CreateTexture(nil, "BACKGROUND")
    background:SetSize(BACKGROUND_SIZE, BACKGROUND_SIZE)
    background:SetPoint("TOPLEFT", button, "TOPLEFT", 7, -5)
    background:SetTexture("Interface\\Minimap\\UI-Minimap-Background")
    button.Background = background

    local icon = button:CreateTexture(nil, "ARTWORK")
    icon:SetSize(ICON_SIZE, ICON_SIZE)
    icon:SetPoint("TOPLEFT", button, "TOPLEFT", ICON_OFFSET_X, ICON_OFFSET_Y)
    icon:SetTexture(ns.constants.HEARTHSTONE_TEXTURE)
    icon:SetTexCoord(0.05, 0.95, 0.05, 0.95)
    button.Icon = icon

    local iconMask = button:CreateMaskTexture()
    iconMask:SetSize(ICON_SIZE, ICON_SIZE)
    iconMask:SetPoint("CENTER", icon, "CENTER", 0, 0)
    iconMask:SetTexture("Interface\\CharacterFrame\\TempPortraitAlphaMask", "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
    icon:AddMaskTexture(iconMask)
    button.IconMask = iconMask

    local border = button:CreateTexture(nil, "OVERLAY")
    border:SetSize(BORDER_SIZE, BORDER_SIZE)
    border:SetPoint("TOPLEFT", button, "TOPLEFT", 0, 0)
    border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
    button.Border = border

    button:SetScript("OnMouseDown", function(self)
        self.Icon:SetPoint("TOPLEFT", self, "TOPLEFT", ICON_OFFSET_X + 1, ICON_OFFSET_Y - 1)
    end)

    button:SetScript("OnMouseUp", function(self)
        self.Icon:SetPoint("TOPLEFT", self, "TOPLEFT", ICON_OFFSET_X, ICON_OFFSET_Y)
    end)

    button:SetScript("OnDragStart", function()
        MinimapButton:SetDragState(DragState.DRAGGING)
    end)

    button:SetScript("OnDragStop", function()
        MinimapButton:SetDragState(DragState.IDLE)
    end)

    button:SetScript("OnClick", function(_, buttonName)
        if buttonName == "RightButton" then
            if ns.WindowStateMachine.windowState ~= ns.WindowStateMachine.PanelState.OPEN then
                ns.WindowStateMachine:OpenWindow()
            end
            ns.WindowStateMachine:ToggleSettings()
            return
        end
        ns.WindowStateMachine:ToggleWindow()
    end)

    button:SetScript("OnEnter", function(self)
        if MinimapButton.dragState == DragState.DRAGGING then
            return
        end
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        GameTooltip:SetText("Liminal Web", 1, 0.82, 0)
        GameTooltip:AddLine("Taxi Score: " .. tostring(ns.Database:GetTaxiScore()), 1, 0.82, 0)
        GameTooltip:AddLine("Left-click to toggle Liminal Web.", 0.9, 0.9, 0.9)
        GameTooltip:AddLine("Right-click to toggle Settings.", 0.9, 0.9, 0.9)
        GameTooltip:AddLine("Drag to move around the minimap.", 0.65, 0.65, 0.65)
        GameTooltip:Show()
    end)

    button:SetScript("OnLeave", function(self)
        if GameTooltip:GetOwner() == self then
            GameTooltip:Hide()
        end
    end)

    self.button = button
    self:RefreshVisibility()
    return button
end

function MinimapButton:OnEnable()
    self:Build()
end
