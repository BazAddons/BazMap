-- Use the same client templates as Forever's menus and the other Baz addons.
local _,app=...
local S={}
app.ink=S

-- Item and spell art has square baked-in edges. Crop them and use the
-- client's portrait mask. Pooled markers can switch back to atlas art.
local circle="Interface\\CharacterFrame\\TempPortraitAlphaMask"
function S.roundMarker(view,icon,round,layer,order)
    if not view.CreateMaskTexture then return end
    if round then
        if not icon.circleMask then
            local mask=view:CreateMaskTexture()
            mask:SetTexture(circle,"CLAMPTOBLACKADDITIVE","CLAMPTOBLACKADDITIVE")
            mask:SetAllPoints(icon)
            icon.circleMask=mask
            local rim=view:CreateTexture(nil,layer,nil,order-1)
            rim:SetTexture(circle)
            rim:SetVertexColor(.78,.58,.25)
            rim:SetPoint("TOPLEFT",icon,"TOPLEFT",-1,1)
            rim:SetPoint("BOTTOMRIGHT",icon,"BOTTOMRIGHT",1,-1)
            icon.circleRim=rim
        end
        icon:SetTexCoord(.07,.93,.07,.93)
        if not icon.round then icon:AddMaskTexture(icon.circleMask) end
    elseif icon.round then
        icon:RemoveMaskTexture(icon.circleMask)
        icon.circleRim:Hide()
        icon:SetTexCoord(0,1,0,1)
    end
    icon.round=round
end

function S.markerRim(icon,alpha)
    if not icon.round then return end
    if alpha then
        icon.circleRim:SetAlpha(alpha)
        icon.circleRim:Show()
    else
        icon.circleRim:Hide()
    end
end

-- The standalone terrain preview loads just the viewer, without BazLib.
if app.BazHost then
    local function migrate(db)
        if db.openView==nil and db.centerOnOpen==false then db.openView="world" end
        db.centerOnOpen=nil
        db.ferryPreview=nil
        if db.fogStrengthMigrated~=2 then
            if db.discoveryOpacity==.8 or (not db.fogStrengthMigrated and db.discoveryOpacity==.45) then db.discoveryOpacity=nil end
            db.fogStrengthMigrated=2
        end
    end
    app.windowHost=app.BazHost:Create({title="BazMap",db="BazMapDB",slash={"/bazmap"},keep={"pins","lastPinID"},migrate=migrate})
end

-- The map owns placement, dragging, fullscreen, and stacking for these children.
function S.window(parent,opts)
    opts.parent,opts.movable,opts.strata=parent,false,"DIALOG"
    local window=app.windowHost:CreateWindow(opts)
    window.CloseButton=window.bazClose
    window:ClearAllPoints()
    window:SetToplevel(false)
    window:SetClampedToScreen(false)
    return window
end
S.gold={1,.82,0}
S.paper={1,1,1}
S.mist={.82,.82,.82}

function S.text(parent,size,color,align,flags)
    local f=parent:CreateFontString(nil,"OVERLAY",size>14 and "GameFontNormalLarge" or "GameFontHighlight")
    if flags then
        local face=f:GetFont()
        if type(face)=="string" then f:SetFont(face,size,flags) end
    end
    f:SetTextColor(unpack(color))
    f:SetJustifyH(align or "LEFT")
    f:SetWordWrap(false)
    return f
end
function S.button(parent,name,width,height,action)
    local b=CreateFrame("Button",nil,parent,"UIPanelButtonTemplate")
    b:SetSize(width,height)
    b:SetText(name)
    b:SetScript("OnClick",action)
    return b
end
-- Keep the native inset borders while preventing bright terrain from showing through.
function S.backing(parent)
    local fill=parent:CreateTexture(nil,"BACKGROUND",nil,-8)
    fill:SetPoint("TOPLEFT",3,-3)
    fill:SetPoint("BOTTOMRIGHT",-3,3)
    fill:SetColorTexture(.058,.047,.036,1)
end
-- Readouts sit over the terrain. Keep them click-through and reuse the
-- border when a resize or a compact layout changes their dimensions.
function S.readout(parent,w,h,level)
    local panel
    if app.BazHost then
        panel=S.window(parent,{style="thin",width=w,height=h})
    else
        panel=CreateFrame("Frame",nil,parent,"InsetFrameTemplate")
        panel:SetSize(w,h)
        S.backing(panel)
    end
    panel:SetFrameLevel(parent:GetFrameLevel()+level)
    panel:EnableMouse(false)
    return panel
end
function S.input(parent,prompt,width)
    local edit=CreateFrame("EditBox",nil,parent,prompt and "SearchBoxTemplate" or "InputBoxTemplate")
    edit:SetSize(width,20)
    edit:SetAutoFocus(false)
    edit:SetMaxLetters(42)
    edit:SetTextColor(1,1,1)
    if prompt and type(edit.Instructions)=="table" then
        edit.Instructions:SetText(prompt)
        edit.Instructions:SetTextColor(.91,.88,.80)
        edit.Instructions:SetShadowColor(0,0,0,1)
        edit.Instructions:SetShadowOffset(1,-1)
    end
    edit:HookScript("OnHide",function(self) self:ClearFocus() end)
    return edit
end
function S.waypoint(icon,tracked)
    local atlas=tracked and "Waypoint-MapPin-Tracked" or "Waypoint-MapPin-Untracked"
    if C_Texture and C_Texture.GetAtlasInfo and not C_Texture.GetAtlasInfo(atlas) then
        atlas=atlas:lower().."-c60"
    end
    if C_Texture and C_Texture.GetAtlasInfo and C_Texture.GetAtlasInfo(atlas) then
        icon:SetAtlas(atlas)
        icon:SetSize(24,28)
    else
        icon:SetTexture("Interface\\WorldMap\\WorldMapPartyIcon")
        icon:SetSize(20,20)
    end
end

function S.mapTool(bar,label,art)
    local button=CreateFrame("Button",nil,bar)
    button:SetSize(24,24)
    local name=button:CreateFontString(nil,"BACKGROUND","GameFontNormal")
    name:SetAlpha(0)
    button:SetFontString(name)
    button:SetText(label)
    local icon=button:CreateTexture(nil,"ARTWORK")
    icon:SetAllPoints()
    local atlas="ui-hud-minimap-tracking-button"
    if C_Texture and C_Texture.GetAtlasInfo and C_Texture.GetAtlasInfo(atlas) then
        icon:SetAtlas(atlas)
        if art then
            -- The client atlas includes the lens. Keep its metal rim exposed.
            local inset=button:CreateTexture(nil,"ARTWORK",nil,1)
            inset:SetPoint("CENTER")
            inset:SetSize(16,16)
            inset:SetColorTexture(.07,.052,.035,1)
        end
    elseif not art then
        icon:SetTexture(136460)
    end
    if art then
        local glyph=button:CreateTexture(nil,"OVERLAY")
        if art==true then
            S.waypoint(glyph,false)
            glyph:SetSize(14,16)
        else
            glyph:SetTexture(art)
            glyph:SetTexCoord(.08,.92,.08,.92)
            glyph:SetSize(16,16)
        end
        glyph:SetPoint("CENTER")
    end
    button:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square","ADD")
    return button,icon
end

-- The original pin and its tracked state stay intact. Only the small
-- inset changes color. Reuse its regions when panning or recycling rows.
S.pinColors={"Default","Red","Gold","Green","Blue","Purple"}
S.pinRGB={
    Red={1,.26,.21},Gold={1,.76,.12},Green={.26,.91,.37},
    Blue={.22,.69,1},Purple={.81,.45,1},
}
function S.pinBadge(parent,anchor,color,dx,dy,order,relative)
    local rgb=S.pinRGB[color]
    local badge=anchor.pinBadge
    if not rgb then
        if badge then badge.edge:Hide();badge.fill:Hide() end
        return
    end
    if not badge then
        badge={edge=parent:CreateTexture(nil,"OVERLAY",nil,order),
            fill=parent:CreateTexture(nil,"OVERLAY",nil,order)}
        anchor.pinBadge=badge
        badge.edge:SetSize(11,11)
        badge.edge:SetPoint("CENTER",anchor,relative or "CENTER",dx,dy)
        badge.edge:SetColorTexture(.045,.026,.012,1)
        badge.fill:SetSize(8,8)
        badge.fill:SetPoint("CENTER",badge.edge,"CENTER",0,0)
    end
    if badge.color~=color then
        badge.fill:SetColorTexture(unpack(rgb))
        badge.color=color
    end
    badge.edge:Show()
    badge.fill:Show()
end
