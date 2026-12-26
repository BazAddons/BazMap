local _,app=...
if not app.atlas then return end
local S=app.ink

-- The normal view uses BazLib. Presets and quiet mode last one map opening.
local presets={
    {"Personal","Use your saved settings."},
    {"Travel","Flights, transport and entrances.",{
        flightMasters="all",boats=true,zeppelins=true,airships=true,trams=true,
        entrances="all",transportRoutes=true,travelZoom="all"}},
    {"Town","Mail, repairs, banks, auctions, inns.",{
        mailboxes=true,repairs=true,banks=true,auctions=true,inns=true}},
    {"Training","Class, professions, weapons, riding.",{
        classTrainers="mine",tradeTrainers="all",weaponTrainers=true,ridingTrainers=true}},
}
local function presetValues(spec)
    if not spec[3] then return end
    -- Keep pins, names, group visibility and icon size as the player set them.
    local values={mailboxes=false,repairs=false,ammoVendors="off",classTrainers="off",
        tradeTrainers="off",flightMasters="off",entrances="off",boats=false,
        zeppelins=false,airships=false,trams=false}
    for _,s in ipairs(app.gatherOptions or {}) do values[s[1]]=false end
    for _,s in ipairs(app.serviceLayers or {}) do values[s[2]]=false end
    for _,s in ipairs(app.training and app.training.switches or {}) do values[s[1]]=false end
    for key,value in pairs(spec[3]) do values[key]=value end
    return values
end
local switches={
    {"labels","Place names",true,"Names change with the zoom level."},
    {"showPins","Saved pins",true,"The tracked destination and the pin being edited stay visible."},
    {"mailboxes","Mailboxes",false,"Zoom in for local services. You can always search for mail."},
    {"repairs","Repairs",false,"Show nearby repair vendors for your faction."},
    {"boats","Boats",false,"Show docks and ferries available to your faction."},
    {"zeppelins","Zeppelins",false,"Show Horde zeppelin towers."},
    {"airships","Airships",false,"Show airship stops serving Zephras Isle."},
    {"trams","Deeprun Tram",false,"Show the projected underground route and stations between Stormwind and Ironforge."},
    {"transportRoutes","Routes",true,"Hover a transport stop to trace its route."},
}
local choices={
    {"serviceZoom","Services",{"local","close","early"},{"Local","Close","Early"},
        "Choose how soon local service icons appear as you zoom in."},
    {"flightMasters","Flights",{"off","all","learned","unconfirmed"},{"Off","All","Learned","Unconfirmed"},
        "Choose which flight masters appear. Open a flight master's map to confirm learned stops."},
    {"poiSize","Icons",{"normal","large","small"},{"Normal","Large","Small"},
        "Change service, entrance and transport icons. Pins and your player marker keep their sizes."},
    {"entrances","Instance entrances",{"off","all","dungeons","raids"},{"Doors: Off","Doors: All","Dungeons","Raids"},
        "Show dungeon and raid approaches. Click a shared marker to pick a wing."},
    {"groupMembers","Group members",{"off","both","party","raid"},{"Group: Off","Group: All","Party only","Raid only"},
        "Show your party or raid on the surface map. Hover class-colored dots for names."},
}
local function describe(b,title,description,popup)
    b.describe=function()
        if popup then
            -- Keep the tab strip and both columns readable as the pointer moves.
            GameTooltip:SetOwner(b,"ANCHOR_NONE")
            GameTooltip:ClearAllPoints()
            GameTooltip:SetPoint("TOPLEFT",popup,"BOTTOMLEFT",0,-8)
        else
            GameTooltip:SetOwner(b,"ANCHOR_RIGHT")
        end
        GameTooltip:SetText(title)
        GameTooltip:AddLine(type(description)=="function" and description() or description,1,1,1,true)
        if type(b.layerSpec)=="table" then
            GameTooltip:AddLine(b.shortcutStar and b.shortcutStar:IsShown() and "Shift-click to remove the shortcut." or "Shift-click to add a shortcut.",1,.82,0)
        end
        GameTooltip:Show()
    end
    b:HookScript("OnEnter",b.describe)
    local function leave()
        if GameTooltip:IsOwned(b) then GameTooltip:Hide() end
    end
    b:HookScript("OnLeave",leave)
    b:HookScript("OnHide",leave)
end
-- Reuse the same art as the map where possible. Every button delegates to
-- the original layer control, including the trainer and ammunition filters.
local icon="Interface\\Icons\\"
local artwork={
    labels=icon.."INV_Scroll_03",showPins="Interface\\WorldMap\\WorldMapPartyIcon",
    boats=icon.."INV_Misc_Spyglass_02",zeppelins=icon.."INV_Gizmo_02",airships=icon.."INV_Misc_Orb_01",
    trams=icon.."INV_Misc_Gear_01",transportRoutes=icon.."INV_Misc_Map_01",
    flightMasters="Interface\\TaxiFrame\\UI-Taxi-Icon-Green",entrances=icon.."INV_Misc_Key_03",
    groupMembers=icon.."INV_BannerPVP_02",serviceZoom=icon.."INV_Misc_Spyglass_03",
    poiSize=icon.."INV_Misc_EngGizmos_19",ammoVendors=icon.."INV_Ammo_Arrow_01",
}
for _,s in ipairs(app.gatherOptions or {}) do artwork[s[1]]=s[6] end
local services=app.serviceTextures or {}
artwork.mailboxes,artwork.repairs=services.mailbox,services.repair
for _,s in ipairs(app.serviceLayers or {}) do artwork[s[2]]=services[s[1]] end
if app.training then
    artwork.classTrainers,artwork.tradeTrainers=services.class,services.trade
    for _,s in ipairs(app.training.switches) do artwork[s[1]]=services[s[5]] end
end
local function newShortcuts(state,bar,actions)
    local controls,byKey,buttons={},{},{}
    local saved,order,selected,page,previous=nil,{},{},1
    local nextPage,capacity,lastSpace
    local function sync()
        local list=actions.setting("layerShortcuts")
        if list==saved then return end
        saved,order,selected,page,previous=list,{},{},1,nil
        if type(list)=="table" then
            for _,key in ipairs(list) do
                if byKey[key] and not selected[key] then
                    selected[key]=true
                    order[#order+1]=key
                end
            end
        end
        for _,b in ipairs(controls) do
            local active=selected[b.layerSpec[1]]
            if active and not b.shortcutStar then
                local star=b:CreateTexture(nil,"OVERLAY")
                star:SetTexture("Interface\\TargetingFrame\\UI-RaidTargetingIcon_1")
                star:SetSize(12,12)
                star:SetPoint("TOPRIGHT",3,3)
                b.shortcutStar=star
            end
            if b.shortcutStar then b.shortcutStar:SetShown(active==true) end
        end
    end
    local function edit(key)
        if not app.host or not app.host.Set then return end
        sync()
        local list={}
        for _,old in ipairs(order) do if old~=key then list[#list+1]=old end end
        if not selected[key] then list[#list+1]=key end
        app.host:Set("layerShortcuts",list)
    end
    -- Preserve the actual checkbox state when Shift-clicking a native check.
    local function register(b,s,action)
        controls[#controls+1]=b
        byKey[s[1]]=b
        b.layerSpec,b.layerClick,b.shortcutStar=s,action,false
        b:SetScript("OnClick",function(self,which)
            if IsShiftKeyDown and IsShiftKeyDown() then
                edit(s[1])
                if type(s[3])=="boolean" then self:SetChecked(actions.setting(s[1],s[3])==true) end
                if GameTooltip:IsOwned(self) then self.describe() end
            else action(self,which) end
        end)
    end
    local function hover(b)
        local s=b.layerSpec
        GameTooltip:SetOwner(b,"ANCHOR_BOTTOM")
        GameTooltip:SetText(s[2])
        GameTooltip:AddLine(b.valueLabel,1,.82,0)
        if state.quiet then GameTooltip:AddLine("Extras temporarily hidden.",1,1,1) end
        if state.preset then GameTooltip:AddLine(state.preset.." changes last until the map closes.",1,.82,0) end
        GameTooltip:AddLine(type(s[3])=="table" and "Click to cycle. Right-click to go back." or "Click to toggle.",1,1,1)
        GameTooltip:AddLine("Shift-click to remove the shortcut.",.82,.82,.82)
        GameTooltip:Show()
    end
    local function leave(b)
        if GameTooltip:IsOwned(b) then GameTooltip:Hide() end
    end
    local function create(i)
        local b=CreateFrame("Button",nil,bar)
        b:SetSize(26,26)
        b:SetPoint("LEFT",bar,"RIGHT",8+(i-1)*30,0)
        b:RegisterForClicks("LeftButtonUp","RightButtonUp")
        b.art=b:CreateTexture(nil,"ARTWORK")
        b.art:SetPoint("CENTER")
        b.art:SetSize(21,21)
        local edge=b:CreateTexture(nil,"BORDER")
        edge:SetAllPoints()
        edge:SetTexture("Interface\\Buttons\\UI-Quickslot2")
        edge:SetTexCoord(.22,.78,.22,.78)
        b.tick=b:CreateTexture(nil,"OVERLAY")
        b.tick:SetSize(15,15)
        b.tick:SetPoint("BOTTOMRIGHT",3,-2)
        b.tick:SetTexture("Interface\\Buttons\\UI-CheckBox-Check")
        b:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square","ADD")
        b:SetScript("OnEnter",hover)
        b:SetScript("OnLeave",leave)
        b:SetScript("OnHide",leave)
        b:SetScript("OnClick",function(self,which)
            if IsShiftKeyDown and IsShiftKeyDown() then edit(self.layerSpec[1])
            else byKey[self.layerSpec[1]].layerClick(self,which) end
        end)
        buttons[i]=b
        return b
    end
    function state:invalidate()
        previous=nil
        sync()
    end
    function state:shortcuts(space)
        if previous==space then return self.used end
        sync()
        previous=space
        lastSpace=space
        -- Budget a 30px slot per icon and leave room for the whole pager.
        -- On a narrow map with a tracked pin, the bearing takes precedence.
        local overflow=#order*30+6>space
        local paged=overflow and space>=82
        capacity=overflow and not paged and 0 or math.max(0,math.floor((space-(paged and 52 or 6))/30))
        local pages=capacity>0 and math.ceil(#order/capacity) or 0
        if page>pages then page=1 end
        local start=(page-1)*capacity
        local n=math.min(#order-start,capacity)
        for i=1,n do
            local b=buttons[i] or create(i)
            local key=order[start+i]
            local s=byKey[key].layerSpec
            if b.layerSpec~=s then
                b.layerSpec=s
                b.art:SetTexture(artwork[key] or icon.."INV_Misc_QuestionMark")
            end
            local enabled
            if type(s[3])=="table" then
                local v=actions.setting(key,s[3][1])
                local label=s[4][v]
                for k,option in ipairs(s[3]) do if v==option then label=label or s[4][k];break end end
                b.valueLabel=label or "Off"
                enabled=v~="off"
            else
                enabled=actions.setting(key,s[3])==true
                b.valueLabel=enabled and "On" or "Off"
            end
            enabled=enabled and not self.quiet
            b.art:SetDesaturated(not enabled)
            b.art:SetAlpha(enabled and 1 or .55)
            b.tick:SetShown(enabled)
            b:Show()
            if GameTooltip:IsOwned(b) then hover(b) end
        end
        for i=n+1,#buttons do buttons[i]:Hide() end
        if paged then
            if not nextPage then
                nextPage=S.button(bar,"",46,23,function(_,which)
                    if capacity==0 or #order==0 then return end
                    local step=which=="RightButton" and -1 or 1
                    page=(page-1+step)%math.ceil(#order/capacity)+1
                    previous=nil
                    state:shortcuts(lastSpace)
                end)
                nextPage:RegisterForClicks("LeftButtonUp","RightButtonUp")
                describe(nextPage,"Layer shortcuts","Click for the next page. Right-click for the previous page.")
            end
            nextPage:ClearAllPoints()
            nextPage:SetPoint("LEFT",bar,"RIGHT",6+capacity*30,0)
            nextPage:SetText(page.."/"..pages)
        end
        if nextPage then nextPage:SetShown(paged) end
        self.used=paged and 52+capacity*30 or n>0 and 6+n*30 or 0
        return self.used
    end
    return register
end
function app.NewLayers(bar,actions,open,close,search,explorer,syncFog)
    local state={quiet=false}
    local savedSetting=actions.setting
    local function temporarySetting(key,default)
        local value=state.overrides[key]
        if value~=nil then return value end
        return savedSetting(key,default)
    end
    local function selectPreset(spec)
        state.quiet=false
        state.overrides=presetValues(spec)
        state.preset=state.overrides and spec[1]
        actions.setting=state.overrides and temporarySetting or savedSetting
    end
    local register=newShortcuts(state,bar,actions)
    local tabs={{id="general",name="General"},{id="presets",name="Presets"},{id="services",name="Services"}}
    if app.training then tabs[4]={id="trainers",name="Trainers"} end
    if app.gatherOptions then tabs[#tabs+1]={id="nodes",name="Nodes"} end
    local popup=S.window(bar,{width=460,height=236,tabs=tabs,footerHeight=31,
        close=true,onClose=close,opacity=.97,onTabChanged=function() state:refresh() end})
    popup:SetPoint("TOPLEFT",bar,"BOTTOMLEFT",0,-10)
    popup:SetFrameLevel(bar:GetFrameLevel()+8)
    state.popup=popup
    local pages=popup.tabPages
    -- Keep normal font sizes even in the smallest resizable map.
    local widgets={}
    local function place(widget,x,y,cx,cy,width,compactWidth)
        widgets[#widgets+1]={widget,x,y,cx,cy,width,compactWidth}
    end
    function state:layout(space,height)
        local small=space<460 or height<246
        if small==self.small then return end
        self.small=small
        popup:SetSize(small and 396 or 460,small and 186 or 236)
        for _,item in ipairs(widgets) do
            local b,x,y,cx,cy,w,cw=unpack(item)
            b:ClearAllPoints()
            b:SetPoint("TOPLEFT",small and cx or x,small and -cy or -y)
            if w then b:SetWidth(small and cw or w) end
        end
    end
    -- All panels share the same coordinate system so the persistent
    -- controls below can line up with widgets that belong to a single tab.
    for _,panel in pairs(pages) do
        panel:ClearAllPoints()
        panel:SetAllPoints(popup)
    end
    local servicePage,presetPage,trainerPage=pages.services,pages.presets,pages.trainers
    local choose=popup.tabButtons.presets
    local function quiet()
        state.quiet=not state.quiet
        state:refresh()
        actions.draw()
    end
    function state:toggle(button)
        if button=="RightButton" then quiet()
        elseif popup:IsShown() then close()
        else open() end
    end
    -- Use the same atlas as Forever's minimap. Keep a named button for
    -- bindings and expose the preset state separately from its artwork.
    local toggle,icon=S.mapTool(bar,"Layers")
    local fogWidth=explorer and 30 or 0
    state.toolWidth=(app.NewCutaways and 30 or 0)+fogWidth
    toggle:SetPoint("RIGHT",-2-state.toolWidth,0)
    if app.NewCutaways then
        local interiors=S.mapTool(bar,"Interiors",136248) -- Trade_Mining
        interiors:SetPoint("RIGHT",-2-fogWidth,0)
        local function enabled() return savedSetting("caveCutaways",true)~=false end
        function state:updateInteriors()
            interiors:SetAlpha(enabled() and 1 or .5)
        end
        interiors:SetScript("OnShow",function() state:updateInteriors() end)
        describe(interiors,"Toggle interiors",function()
            return enabled() and "Click to hide caves, mines and tunnels." or "Click to show caves, mines and tunnels."
        end)
        interiors:SetScript("OnClick",function(self)
            if not (app.host and app.host.Set) then return end
            app.host:Set("caveCutaways",not enabled())
            if GameTooltip:IsOwned(self) then self.describe() end
        end)
        state:updateInteriors()
    end
    if explorer then
        local fog=S.mapTool(bar,"Fog of war","Interface\\Icons\\Spell_Nature_Sleep")
        fog:SetPoint("RIGHT",-2,0)
        function state:updateFog()
            fog:SetAlpha(explorer:shading() and 1 or .5)
        end
        describe(fog,"Fog of war",function()
            return explorer:shading() and "Click to hide unexplored area shading." or "Click to shade unexplored areas at all zoom levels."
        end)
        fog:SetScript("OnShow",function() state:updateFog() end)
        fog:SetScript("OnClick",function(self)
            explorer:toggle()
            state:updateFog()
            syncFog()
            if GameTooltip:IsOwned(self) then self.describe() end
        end)
        state:updateFog()
    end
    local badge=S.text(toggle,14,S.gold,"CENTER","OUTLINE")
    badge:SetPoint("TOPRIGHT",5,5)
    toggle:SetScript("OnClick",function(_,button)
        if GameTooltip:IsOwned(toggle) then GameTooltip:Hide() end
        state:toggle(button)
    end)
    toggle:RegisterForClicks("LeftButtonUp","RightButtonUp")
    describe(toggle,"Map tracking",function()
        if state.quiet then return "Right-click to restore "..(state.preset or "your saved layers").."." end
        if state.preset then return state.preset.." is temporary. Open Layers and right-click "..state.preset.." to restore Personal." end
        return "Choose layers or a temporary preset. Shift-click a layer to add a shortcut. Right-click to hide or restore extras."
    end)
    local function panelTip(button,title,description)
        describe(button,title,description,popup)
    end
    -- Keep the temporary visibility toggle in the shared footer on every tab.
    local hide=CreateFrame("Button",nil,popup)
    hide:SetSize(24,24)
    place(hide,420,206,362,156)
    local action=hide:CreateFontString(nil,"BACKGROUND","GameFontNormal")
    action:SetAlpha(0)
    hide:SetFontString(action)
    hide:SetText("Hide extras")
    local eye=hide:CreateTexture(nil,"ARTWORK")
    eye:SetAllPoints()
    if C_Texture and C_Texture.GetAtlasInfo and C_Texture.GetAtlasInfo("GM-icon-visible") then
        eye:SetAtlas("GM-icon-visible")
    else
        eye:SetTexture("Interface\\Icons\\Spell_Shadow_DetectInvisibility")
    end
    hide:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square","ADD")
    panelTip(hide,"Map extras",function()
        if state.quiet then return "Restore "..(state.preset or "your saved layers").."." end
        return "Hide extras and keep your position, destination and route. You can also right-click the magnifier."
    end)
    hide:SetScript("OnClick",function()
        quiet()
        if GameTooltip:IsOwned(hide) then hide.describe() end
    end)
    local function change(key,value)
        if state.overrides then
            state.quiet=false
            state.overrides[key]=value
            state:refresh()
            actions.draw()
            return
        end
        if not app.host or not app.host.Set then return end
        state.quiet=false
        app.host:Set(key,value)
        state:refresh()
    end
    function state:showTram() change("trams",true) end
    local checks,cycles={},{}
    local function check(parent,i,s,trainer)
        local b=CreateFrame("CheckButton",nil,parent,"UICheckButtonTemplate")
        b:SetSize(23,23)
        local col,row=(i-1)%2,math.floor((i-1)/2)
        place(b,16+220*col,(trainer and 67 or 36)+32*row,10+192*col,(trainer and 55 or 30)+23*row)
        local width=s[1]=="transportRoutes" and 88 or 145
        b:SetHitRectInsets(0,-width,0,0)
        local label=S.text(b,12,S.paper)
        label:SetPoint("LEFT",b,"RIGHT",1,0)
        label:SetWidth(width-1)
        label:SetText(s[2])
        register(b,s,function() change(s[1],not actions.setting(s[1],s[3])) end)
        panelTip(b,s[2],s[4])
        return b
    end
    for i,s in ipairs(switches) do checks[i]=check(pages.general,i,s) end
    local function index(s)
        local value=actions.setting(s[1],s[3][1])
        for i,v in ipairs(s[3]) do if value==v then return i end end
        return 1
    end
    -- Normal and compact bounds for the shared controls.
    local slots={
        {288,164,252,124,156,134},
        {16,206,10,156,148,134},
        {174,206,150,156,124,110},
        {308,206,266,156,102,90},
        {146,164,128,124,132,118},
    }
    local function cycle(parent,s,width,height)
        local b=S.button(parent,"",width,height)
        register(b,s,function(_,button)
            local step=button=="RightButton" and -1 or 1
            change(s[1],s[3][(index(s)-1+step)%#s[3]+1])
        end)
        b:RegisterForClicks("LeftButtonUp","RightButtonUp")
        return b
    end
    for i,s in ipairs(choices) do
        local slot=slots[i]
        local b=cycle(popup,s,slot[5],23)
        place(b,unpack(slot))
        panelTip(b,s[2],s[5].." Click to cycle. Right-click to go back.")
        cycles[i]=b
    end
    local serviceOptions={switches[3],switches[4]}
    for _,s in ipairs(app.serviceLayers or {}) do
        serviceOptions[#serviceOptions+1]={s[2],s[3],false,s[4]}
    end
    local serviceChecks={}
    for i,s in ipairs(serviceOptions) do serviceChecks[i]=check(servicePage,i,s) end
    local ammo
    if app.ammo then
        local s=app.ammo.option
        ammo=cycle(servicePage,s,226,22)
        place(ammo,16,164,10,124,262,236)
        panelTip(ammo,s[2],s[5].." Click to cycle. Right-click to go back.")
    end
    local tip=S.text(servicePage,12,S.mist)
    place(tip,18,211,12,160)
    tip:SetWidth(132)
    tip:SetText("Approx. locations")
    local trainerChecks,trainerButtons={},{}
    local function apply(spec)
        selectPreset(spec)
        if popup.selectedTab=="general" then state:refresh() else popup:SelectTab("general") end
        actions.draw()
    end
    choose:RegisterForClicks("LeftButtonUp","RightButtonUp")
    choose:SetScript("OnClick",function(_,which)
        if which=="RightButton" then apply(presets[1]) else popup:SelectTab("presets") end
    end)
    panelTip(choose,"Layer presets","Try a temporary view. Right-click here or close the map to restore your saved layers.")
    local ticks={}
    for i,spec in ipairs(presets) do
        local b=S.button(presetPage,spec[1],110,23,function() apply(spec) end)
        place(b,16,38+(i-1)*40,10,31+(i-1)*29,126,110)
        local tick=b:CreateTexture(nil,"OVERLAY")
        tick:SetTexture("Interface\\Buttons\\UI-CheckBox-Check")
        tick:SetSize(18,18)
        tick:SetPoint("LEFT",b,"LEFT",4,0)
        ticks[spec[1]]=tick
        local line=S.text(presetPage,12,S.paper)
        line:SetPoint("LEFT",b,"RIGHT",8,0)
        line:SetWidth(246)
        line:SetText(spec[2])
        panelTip(b,spec[1],spec[2]..(i>=3 and " Zoom in to see local services." or "")
            ..(i==1 and "" or " Layer changes are temporary. Your pins and group settings carry over."))
    end
    local hint=S.text(presetPage,12,S.mist)
    place(hint,18,211,12,160)
    hint:SetText("Closing the map restores Personal.")
    if app.training then
        for i,s in ipairs(app.training.options) do
            local b=cycle(trainerPage,s,180,23)
            place(b,16+220*(i-1),36,10+192*(i-1),30,208,184)
            panelTip(b,s[2],"Click to cycle. Right-click to go back. Search works with these icons hidden.")
            trainerButtons[i]=b
        end
        for i,s in ipairs(app.training.switches) do trainerChecks[i]=check(trainerPage,i,s,true) end
        local find=S.button(trainerPage,"Find my trainer",208,21,function() search("my trainer") end)
        place(find,236,131,202,99,208,184)
        local hint=S.text(trainerPage,12,S.mist)
        place(hint,18,169,12,127)
        hint:SetText("?  Faction unconfirmed")
        local example=S.text(trainerPage,12,S.mist)
        place(example,18,211,12,160)
        example:SetText("Try mining IF")
    end
    local nodeChecks={}
    if pages.nodes then
        for i,s in ipairs(app.gatherOptions) do
            local b=check(pages.nodes,i*2-1,s)
            nodeChecks[i]=b
            local art=b:CreateTexture(nil,"ARTWORK")
            art:SetSize(18,18)
            art:SetPoint("LEFT",b,"RIGHT",128,0)
            art:SetTexture(s[6])
        end
        local function hint(text,y,color)
            local line=S.text(pages.nodes,12,color)
            place(line,236,6-y,202,-y,208,184)
            line:SetText(text)
        end
        hint("Known locations",-36,S.gold)
        hint("Zoom in to see individual spots. Nodes may be depleted.",-54,S.paper)
        local note=S.text(pages.nodes,11,S.mist)
        place(note,18,169,13,125)
        note:SetText("Shift-click a category to add a shortcut.")
        local credit=S.text(pages.nodes,11,S.mist)
        place(credit,18,211,13,160)
        credit:SetText("Forever Nodes")
    end
    state:layout(460,246)
    popup:HookScript("OnHide",function() popup:SelectTab("general") end)
    function state:refresh()
        self:invalidate()
        badge:SetText(self.quiet and "*" or self.preset and "+" or "")
        icon:SetAlpha(self.quiet and .55 or 1)
        toggle:SetText(self.quiet and "Layers *" or self.preset and "Layers +" or "Layers")
        local label=not presetPage:IsShown() and self.preset or "Presets"
        if tabs[2].name~=label then tabs[2].name=label;popup:LayoutTabs() end
        for i,b in ipairs(cycles) do
            local key=choices[i][1]
            b:SetShown(pages.general:IsShown() or not presetPage:IsShown() and (not pages.nodes or not pages.nodes:IsShown() or key=="poiSize") and (key=="serviceZoom" or key=="poiSize"))
        end
        if presetPage:IsShown() then
            for name,tick in pairs(ticks) do tick:SetShown(name==(self.preset or "Personal")) end
        end
        hide:SetText(self.quiet and "Restore" or "Hide extras")
        eye:SetAlpha(self.quiet and .45 or 1)
        for i,b in ipairs(nodeChecks) do b:SetChecked(actions.setting(app.gatherOptions[i][1],false)==true) end
        for i,s in ipairs(switches) do checks[i]:SetChecked(actions.setting(s[1],s[3])==true) end
        for i,s in ipairs(serviceOptions) do serviceChecks[i]:SetChecked(actions.setting(s[1],false)==true) end
        if ammo then
            local s=app.ammo.option
            ammo:SetText(s[2]..": "..s[4][s[3][index(s)]])
        end
        for i,s in ipairs(choices) do
            local slot=index(s)
            local value=s[4][slot]
            local caption=s[1]=="serviceZoom" and (servicePage:IsShown() or trainerPage and trainerPage:IsShown()) and "Zoom" or s[2]
            cycles[i]:SetText((s[1]=="entrances" or s[1]=="groupMembers") and value
                or i==2 and slot==4 and "Unconfirmed only" or caption..": "..value)
        end
        if trainerPage then
            for i,s in ipairs(app.training.switches) do trainerChecks[i]:SetChecked(actions.setting(s[1],false)==true) end
            for i,s in ipairs(app.training.options) do
                local value=s[3][index(s)]
                local label=s[4][value]
                if i==1 then label="Class: "..label
                elseif value=="off" or value=="all" then label="Professions: "..label end
                trainerButtons[i]:SetText(label)
            end
        end
    end
    function state:reset()
        if self.quiet or self.preset then
            selectPreset(presets[1])
            self:refresh()
        end
    end
    return state
end
