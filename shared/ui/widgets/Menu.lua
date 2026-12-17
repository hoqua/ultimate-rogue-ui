-- Menu: a context menu from the client's Blizzard_Menu, in the client's own look under every theme.
local _, ns = ...

-- items is a list of { text, icon = texture or nil, checked = boolean or nil, onClick = function }.
-- An item with checked draws as a radio button. Opens only out of combat and returns whether it opened.
function ns.ui.Menu(owner, items)
    if not ns.platform.Gate.Allows("protected") then return false end
    MenuUtil.CreateContextMenu(owner, function(_, root)
        for _, item in ipairs(items) do
            local entry
            if item.checked == nil then
                entry = root:CreateButton(item.text, function() item.onClick() end)
            else
                entry = root:CreateRadio(item.text, function() return item.checked end, function() item.onClick() end)
            end
            if item.icon then
                entry:AddInitializer(function(button)
                    local icon = button:AttachTexture()
                    icon:SetSize(16, 16)
                    icon:SetPoint("LEFT", button.fontString, "RIGHT", 4, 0)
                    icon:SetTexture(item.icon)
                end)
            end
        end
    end)
    return true
end
