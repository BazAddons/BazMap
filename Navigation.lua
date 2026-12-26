-- One search palette and one waymark editor. Pins always store normalized
-- client coordinates. Only the transient drawing cache uses tilted pixels.
local _,app=...
-- Reserve the left half of the footer for coordinates and half the button group.
app.footerReadoutWidth=1048
if not app.atlas then return end
local S=app.ink
local fmt,lower=string.format,string.lower
local function clean(s)
    return (s or ""):gsub("|",""):gsub("%c"," "):match("^%s*(.-)%s*$")
end
local function key(s)
    return lower(s):gsub("[%s%p]","")
end
local function pinWords(book,raw)
    if not raw:find("%S%s+%S") then return end
    local terms={}
    for word in raw:gmatch("%S+") do
        local k=key(word)
        if k~="" then terms[#terms+1]={key=k,region=book:regionFor(word)} end
    end
    if #terms>1 then return terms end
end
local function containsWords(terms,r,name,note,color,zone)
    for _,term in ipairs(terms) do
        local k=term.key
        if term.region~=r and not (name:find(k,1,true) or note and note:find(k,1,true)
            or color==k or zone:find(k,1,true)) then return false end
    end
    return true
end
local function bindName()
    if not GetBindLocation then return end
    local ok,name=pcall(GetBindLocation)
    if ok and not (issecretvalue and issecretvalue(name)) and type(name)=="string"
        and name:find("%S") and not name:find("[|%c]") then return clean(name) end
end
local function hearthResult(book,services,name)
    local item={hearth=true,name=name,label=name}
    local p=type(BazMapCharacter)=="table" and BazMapCharacter.hearth
    if type(p)=="table" and p.name~=name then BazMapCharacter.hearth=nil;p=nil end
    if type(p)=="table" and type(p.map)=="number" and book.byID[p.map]
        and type(p.x)=="number" and p.x>=0 and p.x<=1 and type(p.y)=="number" and p.y>=0 and p.y<=1
        and (p.x~=0 or p.y~=0) and app.onTerrain(book.byID[p.map].data,book:point(p.map,p.x,p.y)) then
        item.coordinate,item.x,item.y=book.byID[p.map],p.x,p.y
        item.note,item.detail="Last bind","Your position when you set your Hearthstone."
        return item
    end
    local list,place={},nil
    book:searchAreas(name,list)
    local k=key(name)
    for _,m in ipairs(list) do
        if m.place.key==k or m.place.alias==k then
            if place then place=nil;break end
            place=m.place
        end
    end
    if place and not book.byName[lower(name)] then
        local inn=services.innNear and services:innNear(place)
        item.coordinate,item.x,item.y=place.region,inn and inn.x or place.x,inn and inn.y or place.y
        item.reported=true
        item.note=inn and "~Inn" or "~Area"
        item.detail=inn and ("Nearby innkeeper: "..inn.name) or "Approximate centre of the named area."
    else
        for _,p in ipairs(book.places) do
            if (p.kind=="Zone" or p.kind=="City") and lower(p.name)==lower(name) then
                item.place,item.note,item.detail=p,p.kind,"Open the named map. The inn location is unknown."
                return item
            end
        end
        item.note,item.offMap="Name only",true
        item.detail="Set your Hearthstone with BazMap enabled to record the location."
    end
    return item
end
local function hearthTooltip(row,m)
    GameTooltip:SetOwner(row,"ANCHOR_RIGHT")
    GameTooltip:SetText(m.name)
    GameTooltip:AddLine(m.detail,1,.82,0,true)
    if m.coordinate then
        GameTooltip:AddLine(fmt("%s   %s%.2f, %.2f",m.coordinate.name,m.reported and "~" or "",m.x*100,m.y*100),1,1,1,true)
        GameTooltip:AddLine("Click to review a pin.",.8,.8,.8)
    end
    GameTooltip:Show()
end
local function gps()
    local g=BazGPS
    if g and g.AddWaypoint and g.GetActiveWaypoint and g.ClearNavigation
        and (not g.IsReady or g:IsReady()) then return g end
end
local function pins()
    if not BazMapDB then BazMapDB={} end
    if type(BazMapDB.pins)~="table" then BazMapDB.pins={} end
    return BazMapDB.pins
end
local function identify(p)
    if p.uid then return end
    -- A restored pin list may predate the counter. Allocate above it.
    local last=tonumber(BazMapDB.lastPinID) or 0
    for _,pin in ipairs(pins()) do last=math.max(last,tonumber(pin.uid) or 0) end
    BazMapDB.lastPinID=last+1
    p.uid=last+1
end
-- Saved pins are shared. Each character has its own destination because
-- BazGPS waypoint IDs are scoped to one character and may be reused.
local function newTracker(book)
    local t={}
    local restored=false
    local function samePoint(p,a)
        return a and p.map==a.map and type(a.x)=="number" and type(a.y)=="number"
            and math.abs(p.x-a.x)<.000001 and math.abs(p.y-a.y)<.000001
    end
    local function remember(p,point,legacy)
        identify(p)
        t.pin=p
        t.link={uid=p.uid,map=p.map,x=p.x,y=p.y,gps=point and point.id,
            title=point and point.title,legacy=legacy}
        BazMapCharacter.destination=t.link
    end
    local function forget()
        t.pin,t.link=nil,nil
        BazMapCharacter.destination=nil
    end
    local function restore(g)
        if type(BazMapCharacter)~="table" then BazMapCharacter={} end
        local link=BazMapCharacter.destination
        if type(link)=="table" and link.uid then
            for _,p in ipairs(pins()) do
                if p.uid==link.uid and samePoint(p,link) and book.byID[p.map] then
                    t.pin,t.link=p,link
                    return
                end
            end
            forget()
        elseif g then
            -- Old builds kept just an account-wide GPS id. Never remove a
            -- legacy waypoint from the external saved list.
            local a=g:GetActiveWaypoint()
            if a then
                for _,p in ipairs(pins()) do
                    if p.gpsID and p.gpsID==a.id and p.name==a.title and samePoint(p,a) and book.byID[p.map] then
                        remember(p,a,true)
                        p.gpsID=nil
                        break
                    end
                end
            end
        end
    end
    local function linked(g)
        if not (g and t.link and t.link.gps) then return end
        local a=g:GetActiveWaypoint()
        if a and t.link.gps==a.id and t.link.title==a.title and samePoint(t.pin,a) then return a end
    end
    function t:sync()
        if not book.loaded then return end
        local g=gps()
        if not restored then restore(g);restored=true end
        if self.link and self.link.gps and g and not linked(g) then forget() end
        return self.pin
    end
    function t:stop()
        local g=gps()
        if linked(g) then g:ClearNavigation(not self.link.legacy) end
        forget()
    end
    function t:start(p)
        self:sync()
        local g=gps()
        if not g then remember(p);return end
        local previous=linked(g)
        local owned=previous and not self.link.legacy
        local point,err=g:AddWaypoint(p.map,p.x,p.y,p.name)
        if not point then
            print("BazMap • "..(err or "BazGPS could not start navigation."))
            return
        end
        remember(p,point)
        -- Only retire our previous point once the replacement succeeds.
        -- The public ClearNavigation would also clear the new destination.
        if owned and previous.id~=point.id and g.GetModule and g:GetActiveWaypoint()==point then
            local module=g:GetModule("GPS")
            if module and module.RemoveWaypoint then module:RemoveWaypoint(previous) end
        end
    end
    return t
end
local compass={"N","NE","E","SE","S","SW","W","NW"}
local function bearing(book,player,p,metric,narrow)
    if not player.instance then return "Unavailable" end
    local r=book.byID[p.map]
    if r.data.instance~=player.instance then return "Other map" end
    -- Use real north/west yards. Screen distances are distorted by both
    -- elevation and the tilted camera, especially at the Ironforge gate.
    local dn=r.n+r.dn*p.y-player.n
    local de=player.w-(r.w+r.dw*p.x)
    local yards=math.sqrt(dn*dn+de*de)
    if yards<=5 then return "Here",yards end
    local dir=compass[math.floor(math.atan2(de,dn)*4/math.pi+.5)%8+1]
    local value=math.floor(yards*(metric and .9144 or 1)+.5)
    local units=metric and "m" or "yd"
    if narrow and value>=1000 then
        return fmt(metric and "%s %.1f km" or "%s %.1fk yd",dir,value/1000),yards
    end
    return fmt("%s  %d %s",dir,value,units),yards
end
local function panel(parent,w,h,level)
    -- The client owns the marble fill and all nine border slices.
    local f=CreateFrame("Frame",nil,parent,"InsetFrameTemplate")
    f:SetSize(w,h)
    S.backing(f)
    f:SetFrameLevel(parent:GetFrameLevel()+level)
    f:EnableMouse(true)
    return f
end
local function text(parent,size,color,x,y,width,justify)
    local t=S.text(parent,size,color,justify)
    t:SetPoint("TOPLEFT",x,-y)
    t:SetWidth(width)
    return t
end
-- An ordinary coordinate line that also works across client languages.
-- Leave the leading /way off so a paste into chat cannot execute a command.
local function location(map,x,y)
    return fmt("#%d %.3f %.3f",map,100*x,100*y)
end
-- Do not borrow the native waypoint to make a link. Other navigation
-- addons observe waypoint changes, even ones immediately undone.
local function readable(v)
    return not issecretvalue or not issecretvalue(v)
end
local function hasFishingPole()
    local info=C_Item and C_Item.GetItemInfoInstant or GetItemInfoInstant
    if not info or not GetInventoryItemID then return false end
    local item=GetInventoryItemID("player",INVSLOT_MAINHAND or 16)
    if not readable(item) or not item then return false end
    local _,_,_,_,_,class,subclass=info(item)
    local weapons=Enum and Enum.ItemWeaponSubclass
    local pole=weapons and (weapons.Fishingpole or weapons.FishingPole) or 20
    return readable(class) and readable(subclass) and class==2 and subclass==pole
end
local function stockPoint()
    local point=C_Map.GetUserWaypoint()
    if not readable(point) then return end
    if not point then
        if C_Map.HasUserWaypoint then
            local present=C_Map.HasUserWaypoint()
            if not readable(present) or present then return end
        end
        return false
    end
    local id,pos=point.uiMapID,point.position
    if not readable(id) or not readable(pos) or not pos then return end
    local x,y
    if pos.GetXY then x,y=pos:GetXY() else x,y=pos.x,pos.y end
    if readable(x) and readable(y) and type(id)=="number" and type(x)=="number" and type(y)=="number" then
        return {map=id,x=x,y=y}
    end
end
local function samePoint(a,b)
    return a and b and a.map==b.map and math.abs(a.x-b.x)<.000005 and math.abs(a.y-b.y)<.000005
end
local function canPlace(id)
    if not (C_Map and C_Map.SetUserWaypoint and C_Map.GetUserWaypoint and UiMapPoint and UiMapPoint.CreateFromCoordinates) then return false end
    if not C_Map.CanSetUserWaypointOnMap then return true end
    local ok,allowed=pcall(C_Map.CanSetUserWaypointOnMap,id)
    return ok and readable(allowed) and allowed
end
local function placeStock(pin,confirmed)
    if InCombatLockdown and InCombatLockdown() then return "Try again after combat." end
    if not canPlace(pin.map) then return end
    local current=stockPoint()
    if current==nil then return end
    if samePoint(pin,current) then return "Waypoint already set." end
    if current and not samePoint(current,confirmed) then
        return "Replace the game's waypoint?",current
    end
    local point=UiMapPoint.CreateFromCoordinates(pin.map,pin.x,pin.y)
    if point then
        C_Map.SetUserWaypoint(point)
        if samePoint(pin,stockPoint()) then return "Game waypoint set." end
    end
end
-- Stock map links encode normalized coordinates in ten-thousandths.
-- Ignore the display payload, which can include atlas escapes.
local function chatPoint(raw)
    if raw:find("%c") then return end
    local body=raw:gsub("^%s+",""):gsub("^|c%x%x%x%x%x%x%x%x","")
    local map,x,y,label=body:match("^|Hworldmap:(%d+):(%d+):(%d+)|h.-|h(.*)$")
    if not map or #map>8 or #x>5 or #y>5 then return end
    label=label:gsub("^|r","")
    if label:find("|",1,true) or label~="" and not label:match("^%s") then return end
    x,y=tonumber(x),tonumber(y)
    if x<=10000 and y<=10000 then return tonumber(map),x/10000,y/10000,label end
end
local function stockLink(pin)
    if not (C_Map and C_Map.GetUserWaypointHyperlink and C_Map.GetUserWaypoint) then return end
    if InCombatLockdown and InCombatLockdown() or not samePoint(pin,stockPoint()) then return end
    local link=C_Map.GetUserWaypointHyperlink()
    if readable(link) and type(link)=="string" then
        local id,x,y=chatPoint(link)
        if id==pin.map and math.abs(x-pin.x)<=.0001 and math.abs(y-pin.y)<=.0001 then return link end
    end
end
local function chatAPI()
    local api=ChatFrameUtil or {}
    return api.GetActiveWindow or ChatEdit_GetActiveWindow,api.ChooseBoxForSend or ChatEdit_ChooseBoxForSend,
        api.OpenChat or ChatFrame_OpenChat,api.InsertLink or ChatEdit_InsertLink
end
local function prepareChat(pin,name,zone,code)
    local active,choose,open,insert=chatAPI()
    if not active or CHAT_FOCUS_OVERRIDE then return end
    local box=active()
    local target=box or choose and choose()
    if not target or not target.GetText then return end
    local prior=target:GetText()
    -- OpenChat can queue text for the next frame. A second click must
    -- leave that draft alone even before GetText has caught up.
    if not readable(prior) or prior~="" or target.setText then return "Finish your chat draft first." end
    local ok,link=pcall(stockLink,pin)
    local suffix=name~="" and " "..name or ""
    local msg=fmt("%s %.3f, %.3f",clean(zone),pin.x*100,pin.y*100)..suffix
    if ok and link and #link+#suffix<=255 then msg=link..suffix end
    if #msg>255 or msg:match("^%s*/") then msg=code end
    if #msg>255 then return end
    if box then
        if not insert or not insert(msg) then return end
    elseif open then open(msg)
    else return end
    return "Review the draft in chat."
end
local function addCopy(editor,caption,fields,getLine)
    local panel=CreateFrame("Frame",nil,editor)
    panel:SetAllPoints()
    panel:Hide()
    local line=S.input(panel,nil,282)
    line:SetMaxLetters(128)
    line:SetPoint("TOPLEFT",21,-57)
    local key=IsMacClient and IsMacClient() and "Cmd+C" or "Ctrl+C"
    text(panel,13,S.gold,14,88,292,"CENTER"):SetText("Press "..key.." to copy")
    local status=text(panel,12,S.paper,14,110,292,"CENTER")
    local button,original,value,pin,name,zone,confirmed
    local waypoint
    local function arm(point)
        confirmed=point
        waypoint:SetText(point and "Replace" or "Set waypoint")
    end
    local chat=S.button(panel,"Chat draft",142,24,function()
        arm(nil)
        local ok,msg=pcall(prepareChat,pin,name,zone,value)
        if not ok or not msg then line:SetFocus();line:HighlightText() end
        status:SetText(ok and msg or "Chat unavailable. Copy instead.")
    end)
    chat:SetPoint("TOPLEFT",14,-146)
    waypoint=S.button(panel,"Set waypoint",142,24,function()
        local ok,msg,point=pcall(placeStock,pin,confirmed)
        arm(ok and point or nil)
        status:SetText(ok and msg or "Waypoint unavailable on this map.")
    end)
    waypoint:SetPoint("TOPRIGHT",-14,-146)
    local function toggle()
        if panel:IsShown() then
            panel:Hide()
            line:ClearFocus()
            value,pin,name,zone,confirmed=nil,nil,nil,nil,nil
            line:SetText("")
            caption:SetText(original)
            button:SetText("Copy")
            for _,f in ipairs(fields) do f:Show() end
            return
        end
        value,pin,name,zone=getLine()
        if not value then return end
        arm(nil)
        local active,choose,open,insert=chatAPI()
        local draft=active and (choose and open or insert)
        local native=canPlace(pin.map)
        chat:SetShown(not not draft)
        waypoint:SetShown(not not native)
        chat:SetWidth(native and 142 or 292)
        waypoint:SetWidth(draft and 142 or 292)
        status:SetText("Name and location only.")
        original=caption:GetText()
        caption:SetText("Copy Pin")
        button:SetText("Back")
        for _,f in ipairs(fields) do f:Hide() end
        panel:Show()
        line:SetText(value)
        line:SetFocus()
        line:HighlightText()
    end
    button=S.button(editor,"Copy",64,22,toggle)
    button:SetPoint("TOPRIGHT",-13,-28)
    button:SetScript("OnEnter",function(self)
        if panel:IsShown() then return end
        GameTooltip:SetOwner(self,"ANCHOR_TOP")
        GameTooltip:SetText("Copy or share a pin")
        GameTooltip:AddLine("Copy the name and location, prepare a chat draft or set a game waypoint where supported.",1,1,1,true)
        GameTooltip:AddLine("Notes stay private. You decide when to send.",1,.82,0,true)
        GameTooltip:Show()
    end)
    local function leave(self) if GameTooltip:IsOwned(self) then GameTooltip:Hide() end end
    button:SetScript("OnLeave",leave)
    button:SetScript("OnHide",leave)
    button:HookScript("OnClick",leave)
    line:HookScript("OnTextChanged",function(self)
        if value and self:GetText()~=value then self:SetText(value);self:HighlightText() end
    end)
    line:SetScript("OnEscapePressed",toggle)
    line:SetScript("OnEnterPressed",toggle)
    editor:HookScript("OnHide",function() if panel:IsShown() then toggle() end end)
end
function app.NewNavigation(view,book,places,actions)
    local nav={book=book}
    local sketch=actions.sketch
    local tracker=newTracker(book)
    local quests=app.NewQuestMap and app.NewQuestMap(view,book,actions)
    nav.quests=quests
    local gather=app.NewGather and app.NewGather(view,book,actions)
    nav.gather=gather
    local function noop() end
    local empty={hover=noop,draw=noop,hit=noop,overlap=noop,search=noop,avoidPlayer=noop}
    local explorer=app.NewExplorer and app.NewExplorer(view,book,actions)
    local glow=app.NewZoneGlow(view,actions)
    local services=app.NewServices and app.NewServices(view,book,actions) or empty
    local transport=app.NewTransport and app.NewTransport(view,book,actions) or empty
    local entrances=transport.entrances
    nav.group=app.NewGroup and app.NewGroup(view,book,actions,services,transport)
    local people=app.NewPeople and app.NewPeople(view,book,actions)
    nav.people=people
    local header=actions.header
    local bar=CreateFrame("Frame",nil,header)
    local playerLevel,area
    local function validLevel(n)
        if not (issecretvalue and issecretvalue(n)) and type(n)=="number" and n>0 and n<1000 then return n end
    end
    local function readLevel()
        if UnitLevel then
            local ok,n=pcall(UnitLevel,"player")
            if ok then return validLevel(n) end
        end
    end
    local function levelText(r)
        if not r or not r.low then return "" end
        local color="cccccc"
        if playerLevel then
            color=playerLevel<r.low and "ff8068" or playerLevel>r.high and "94db96" or "ffd100"
        end
        return "|cff"..color.."Lv "..r.levels.."|r"
    end
    -- Read the main hand only on demand, once per equipment change.
    local poleEquipped
    local function fishingLevel(r)
        if not r or not r.fish then return end
        local mode=actions.setting("fishingLevel","always")
        if mode=="never" then return end
        if mode=="pole" then
            if poleEquipped==nil then
                local ok,equipped=pcall(hasFishingPole)
                poleEquipped=ok and equipped or false
            end
            if not poleEquipped then return end
        end
        return r.fish
    end
    bar:RegisterEvent("PLAYER_EQUIPMENT_CHANGED")
    bar:RegisterEvent("PLAYER_LEVEL_UP")
    bar:RegisterEvent("PLAYER_ENTERING_WORLD")
    bar:SetScript("OnEvent",function(_,event,n)
        if event=="PLAYER_EQUIPMENT_CHANGED" then poleEquipped=nil;return end
        if event=="PLAYER_ENTERING_WORLD" then poleEquipped=nil end
        playerLevel=event=="PLAYER_LEVEL_UP" and validLevel(n) or readLevel()
    end)
    bar:SetScript("OnShow",function() poleEquipped=nil;playerLevel=readLevel() end)
    bar:SetSize(304,30)
    local query=S.input(bar,"Search places and pins",224)
    query:SetMaxLetters(255)
    query:SetPoint("LEFT",4,0)
    local well=bar:CreateTexture(nil,"BACKGROUND")
    well:SetPoint("TOPLEFT",query,"TOPLEFT",2,-2)
    well:SetPoint("BOTTOMRIGHT",query,"BOTTOMRIGHT",-2,2)
    well:SetColorTexture(.028,.023,.018,1)
    local resultWidth=332
    local results=S.window(bar,{width=resultWidth,height=180,close=false,opacity=.97,
        tabs={{id="all",name="All Pins"},{id="favorites",name="Favorites"}}})
    results:SetFrameLevel(bar:GetFrameLevel()+5)
    -- Let the native top trim extend beyond the frame like the Layers window.
    results.divider=app.windowHost:CreateWindowDivider(results.bazGame,results.bazGame.TopEdge)
    results.divider:SetPoint("BOTTOMLEFT",results,"BOTTOMLEFT",10,36)
    results.divider:SetPoint("BOTTOMRIGHT",results,"BOTTOMRIGHT",-2,36)
    results:SetPoint("TOPLEFT",bar,"BOTTOMLEFT",0,-13)
    results:Hide()
    local heading=text(results,12,S.gold,13,9,resultWidth-98)
    local count=text(results,12,S.mist,resultWidth-84,9,70,"RIGHT")
    -- Measure rendered text, including localized names and color codes,
    -- without using the constrained width of a recycled result row.
    local meter=S.text(results,12,S.mist)
    meter:Hide()
    local layersMenu,previous,help
    local zoneList,narrowHeading,fogButton
    if explorer then
        -- Keep both exploration controls within the 28-unit title strip.
        zoneList=CreateFrame("Button",nil,results)
        zoneList:SetSize(52,20)
        zoneList:SetPoint("TOPRIGHT",results,"TOPRIGHT",-10,-3)
        local back=S.text(zoneList,12,S.gold,"CENTER")
        back:SetAllPoints(zoneList)
        zoneList:SetFontString(back)
        zoneList:SetText("Zones")
        zoneList:SetScript("OnEnter",function() back:SetTextColor(unpack(S.paper)) end)
        zoneList:SetScript("OnLeave",function() back:SetTextColor(unpack(S.gold)) end)
        zoneList:SetScript("OnClick",function() nav:search("explore") end)
        zoneList:Hide()
        fogButton=CreateFrame("CheckButton",nil,results,"UICheckButtonTemplate")
        fogButton:SetSize(22,22)
        local label=S.text(fogButton,12,S.gold,"RIGHT")
        label:SetPoint("RIGHT",fogButton,"LEFT",-2,0)
        label:SetWidth(30)
        fogButton:SetFontString(label)
        fogButton:SetText("Fog")
        fogButton:SetHitRectInsets(-32,0,0,0)
        fogButton:SetScript("OnClick",function(self)
            explorer:toggle()
            if layersMenu.updateFog then layersMenu:updateFog() end
            self:SetChecked(explorer:shading())
        end)
        fogButton:Hide()
        fogButton:SetScript("OnEnter",function(self)
            GameTooltip:SetOwner(self,"ANCHOR_TOP")
            GameTooltip:SetText("Unexplored areas")
            GameTooltip:AddLine("Shade this character's remaining outdoor discoveries.",1,1,1,true)
            GameTooltip:AddLine("Edges are approximate. Adjust color and strength in Display settings.",1,.82,0,true)
            GameTooltip:Show()
        end)
        local function leave(self) if GameTooltip:IsOwned(self) then GameTooltip:Hide() end end
        fogButton:SetScript("OnLeave",leave)
        fogButton:SetScript("OnHide",leave)
    end
    local rows,matches,first,focus={}, {},1,1
    local routeHeading,origin,plan
    function nav:flightPlan() return plan end
    local report
    local function hideReport()
        if report then report:Hide() end
    end

    local function choosingLayers() return layersMenu and layersMenu.popup:IsShown() end
    local journey=panel(bar,334,60,4)
    journey:SetPoint("TOPLEFT",bar,"BOTTOMLEFT",0,-10)
    journey:Hide()
    local trip=CreateFrame("Button",nil,journey)
    trip:SetPoint("TOPLEFT",6,-5)
    trip:SetSize(288,50)
    local tripTitle=text(trip,14,S.gold,6,5,280)
    local tripSummary=text(trip,12,S.paper,6,27,280)
    local cancelTrip=CreateFrame("Button",nil,journey,"UIPanelCloseButton")
    cancelTrip:SetPoint("TOPRIGHT",-3,-3)
    local function clearTrip()
        if not plan then return end
        plan=nil
        journey:Hide()
        if GameTooltip:IsOwned(trip) then GameTooltip:Hide() end
        if view:IsShown() then actions.draw() end
    end
    cancelTrip:SetScript("OnClick",clearTrip)
    trip:SetScript("OnClick",function() if plan then actions.fitFlight(plan) end end)
    trip:SetScript("OnEnter",function() if plan then app.flights:itinerary(trip,plan) end end)
    trip:SetScript("OnLeave",function() if GameTooltip:IsOwned(trip) then GameTooltip:Hide() end end)
    local function preview(route)
        app.flights:project(route,actions)
        plan=route
        tripTitle:SetText(plan.label)
        local state=plan.missing==0 and "|cff8af796Learned|r" or "|cffffcc80"..plan.missing.." unconfirmed|r"
        tripSummary:SetText(plan.summary.."    "..state)
        journey:Show()
        actions.fitFlight(plan)
    end
    local mode="search"
    local onlyFavorites=false
    local nearOrigin
    local sortPins=S.button(results,"Near Me",88,24)
    sortPins:SetPoint("BOTTOMRIGHT",results,"BOTTOMRIGHT",-10,7)
    sortPins:Hide()
    -- Freeze the origin until this view closes so moving cannot change
    -- the pin under the mouse or keyboard focus.
    local function locate()
        local ok,data,_,_,_,_,_,id,n,w=pcall(actions.unitPoint,"player")
        if ok and data then return {instance=id,n=n,w=w} end
        return false
    end
    sortPins:SetScript("OnEnter",function(self)
        GameTooltip:SetOwner(self,"ANCHOR_TOP")
        GameTooltip:SetText("Nearby saved pins")
        GameTooltip:AddLine("Sort by direct distance from your position when you click.",1,1,1,true)
        GameTooltip:AddLine("Pins on other maps come last. Reset Sort restores favorites first.",1,1,1,true)
        GameTooltip:Show()
    end)
    local function leaveSort() if GameTooltip:IsOwned(sortPins) then GameTooltip:Hide() end end
    sortPins:SetScript("OnLeave",leaveSort)
    sortPins:SetScript("OnHide",leaveSort)
    -- The same nine-slice dialog used by the BazGPS pin editor. Keep it
    -- short enough for the 196-unit viewport in a minimum-size window.
    local editor
    if app.BazHost then
        editor=S.window(bar,{title="New Pin",width=320,height=182})
    else
        editor=CreateFrame("Frame",nil,bar,"BasicFrameTemplateWithInset")
        editor:SetSize(320,182)
        editor:EnableMouse(true)
        S.backing(editor)
    end
    editor:SetFrameLevel(bar:GetFrameLevel()+5)
    -- The marker is anchored at its tip. Leave the entire diamond exposed.
    local function placeEditor(x,y,W,H)
        local w,h=editor:GetWidth(),editor:GetHeight()
        local pad,gap=6,24
        local left,top
        if x+gap+w<=W-pad then left=x+gap
        elseif x-gap-w>=pad then left=x-gap-w
        elseif y+16+h<=H-pad then top=y+16
        elseif y-40-h>=pad then top=y-40-h
        else left=x<W/2 and W-w-pad or pad end
        left=math.max(pad,math.min(left or x-w/2,W-w-pad))
        top=math.max(pad,math.min(top or y-14-h/2,H-h-pad))
        if editor.pinLeft==left and editor.pinTop==top then return end
        editor.pinLeft,editor.pinTop=left,top
        editor:ClearAllPoints()
        editor:SetPoint("TOPLEFT",view,"TOPLEFT",left,-top)
    end
    editor:Hide()
    local caption=type(editor.TitleText)=="table" and editor.TitleText or text(editor,14,S.gold,32,5,256,"CENTER")
    local coords=text(editor,13,S.gold,16,33,220)
    local input=S.input(editor,nil,282)
    input:SetPoint("TOPLEFT",21,-56)
    local note=S.input(editor,nil,282)
    note:SetMaxLetters(160)
    note:SetPoint("TOPLEFT",21,-83)
    local placeholder=text(note,12,S.mist,1,3,276)
    placeholder:SetText("Add a note (optional)")
    local function showHint() placeholder:SetShown(note:GetText()=="") end
    note:HookScript("OnTextChanged",showHint)
    local selected,saved,confirm,clipLabels,color
    local colorName=text(editor,12,S.gold,96,116,49,"RIGHT")
    local swatches={}
    local save,follow,remove
    local function showCoordinates()
        local p=selected
        coords:SetText(fmt("%s     %s%.2f, %.2f",book.byID[p.map].name,p.approximate and "~" or "",p.x*100,p.y*100))
    end
    local function disarm()
        if confirm then
            confirm=nil
            remove:SetText("Delete")
            showCoordinates()
        end
    end
    local function pick(value)
        color=S.pinRGB[value] and value or nil
        colorName:SetText(color or "Default")
        for _,b in ipairs(swatches) do b.chosen:SetShown(b.value==(color or "Default")) end
        disarm()
    end
    for i,value in ipairs(S.pinColors) do
        local b=CreateFrame("Button",nil,editor)
        b.value=value
        b:SetSize(25,25)
        b:SetPoint("TOPLEFT",151+26*(i-1),-110)
        b.chosen=b:CreateTexture(nil,"OVERLAY")
        b.chosen:SetPoint("CENTER")
        b.chosen:SetSize(40,40)
        b.chosen:SetTexture("Interface\\Buttons\\UI-ActionButton-Border")
        b.chosen:SetVertexColor(1,.79,.2)
        b.chosen:SetBlendMode("ADD")
        local rim=b:CreateTexture(nil,"BORDER")
        rim:SetSize(34,34)
        rim:SetPoint("CENTER")
        rim:SetTexture("Interface\\Buttons\\UI-Quickslot2")
        local sample=b:CreateTexture(nil,"ARTWORK")
        sample:SetPoint("CENTER")
        if i==1 then
            S.waypoint(sample,false)
            sample:SetSize(16,19)
        else
            sample:SetSize(16,16)
            sample:SetColorTexture(unpack(S.pinRGB[value]))
        end
        b:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square","ADD")
        b:SetScript("OnClick",function(self) pick(self.value) end)
        b:SetScript("OnEnter",function(self)
            GameTooltip:SetOwner(self,"ANCHOR_TOP")
            GameTooltip:SetText(self.value)
            GameTooltip:Show()
        end)
        b:SetScript("OnLeave",function(self) if GameTooltip:IsOwned(self) then GameTooltip:Hide() end end)
        swatches[i]=b
    end
    input:HookScript("OnTextChanged",disarm)
    note:HookScript("OnTextChanged",disarm)
    input:SetScript("OnTabPressed",function() note:SetFocus() end)
    note:SetScript("OnTabPressed",function() input:SetFocus() end)
    local hits,markers,labels={},{},{}
    -- Fleet coordinates use positive Y up. Use the same final marker
    -- positions as mouse hit testing, including displaced quest icons.
    if actions.ferry then
        actions.ferry.occupied=function(x,y,hw,hh)
            y=-y
            if quests and quests:overlap(x,y,hw,hh) then return true end
            for i=1,#hits do
                local h=hits[i]
                if math.abs(h.x-x)<hw+12 and y>h.y-27-hh and y<h.y+4+hh then return true end
            end
            return transport:overlap(x,y,hw,hh) or nav.group and nav.group:overlap(x,y,hw,hh)
        end
    end
    local labelCount=0
    local hovering
    local function pinAt(x,y)
        if not x then return end
        for i=#hits,1,-1 do
            local hit=hits[i]
            if not hit.draft and math.abs(x-hit.x)<12 and y>=hit.y-27 and y<=hit.y+4 then return hit.p end
        end
    end
    local function pinTooltip(owner,p,anchor)
        GameTooltip:SetOwner(owner,anchor)
        GameTooltip:SetText(p.name)
        GameTooltip:AddLine(fmt("%s   %.2f, %.2f",book.byID[p.map].name,p.x*100,p.y*100),1,.82,0)
        if p.approximate then GameTooltip:AddLine("Approximate location",1,.82,0) end
        if p.note then GameTooltip:AddLine(p.note,1,1,1,true) end
        if S.pinRGB[p.color] then GameTooltip:AddLine(p.color,unpack(S.pinRGB[p.color])) end
        if p.favorite then GameTooltip:AddLine("Favorite",1,.82,0) end
        if sketch and p.uid then
            local n=sketch:countFor(p.uid)
            if n>0 then GameTooltip:AddLine(n..(n==1 and " sketch mark" or " sketch marks"),1,.82,0) end
        end
        GameTooltip:AddLine("Click to edit.",.8,.8,.8)
        GameTooltip:Show()
    end
    local function hoverMap(x,y)
        if results:IsShown() or editor:IsShown() or choosingLayers() then x=nil end
        local p=pinAt(x,y)
        if quests and quests:hover(not p and x or nil,y) then
            if hovering and GameTooltip:IsOwned(view) then GameTooltip:Hide() end
            hovering=nil
            services:hover()
            transport:hover()
            if nav.group then nav.group:hover() end
            if people and people.active then people:hover() end
            return true
        end
        if people and people.active then
            local region
            if x and not p then
                for i=1,labelCount do
                    local f=labels[i]
                    if f.zoneBadge and f:IsShown() and math.abs(x-f.dx)<f.hw and math.abs(y-f.dy)<10 then
                        region=f.zoneBadge
                        break
                    end
                end
            end
            if region then
                if hovering and GameTooltip:IsOwned(view) then GameTooltip:Hide() end
                hovering=nil
                services:hover()
                transport:hover()
                if nav.group then nav.group:hover() end
            end
            people:hover(region)
            if region then return true end
        end
        if nav.group then
            if x and not p and nav.group:overlap(x,y,1,1) then
                if hovering and GameTooltip:IsOwned(view) then GameTooltip:Hide() end
                hovering=nil
                services:hover()
                transport:hover()
                nav.group:hover(x,y)
                return true
            end
            nav.group:hover()
        end
        if hovering~=p then
            if hovering and GameTooltip:IsOwned(view) then GameTooltip:Hide() end
            hovering=p
            if p then
                services:hover()
                transport:hover()
                pinTooltip(view,p,"ANCHOR_CURSOR")
            end
        end
        if not p then
            if transport:hit(x,y) then
                services:hover()
                transport:hover(x,y)
                return true
            else
                transport:hover()
                services:hover(x,y)
                if services:hit(x,y) then return true end
            end
        end
        return p or not x
    end
    function nav:hover(x,y)
        local busy=hoverMap(x,y)
        if gather and gather:hover(not busy and x or nil,y) then busy=true end
        if quests then quests:hoverArea(not busy and x or nil,y) end
        transport:refreshTime()
    end
    local function temporary()
        return selected and (not saved or layersMenu.quiet or not actions.setting("showPins",true))
    end
    local function hideLayers()
        if help then help.panel:Hide() end
        previous=nil
        layersMenu.popup:Hide()
    end
    local function closeFloor()
        if nav.floors and nav.floors.active then
            if nav.floors.live and view:IsVisible() then actions.refreshPlayer() end
            nav.floors:close()
            if view:IsVisible() then actions.draw() end
        end
    end
    function nav:reading()
        return (help and help.panel:IsShown()) or results:IsShown() or editor:IsShown() or choosingLayers() or (report and report:IsShown())
            or (nav.floors and nav.floors.active)
    end
    function nav:closeLayers()
        if help and help.panel:IsShown() then help.panel:Hide();return true end
        if not choosingLayers() then return end
        local resume=previous
        hideLayers()
        if resume then resume:Show() end
        actions.draw()
        return true
    end
    -- A running client can reload the viewer with the previous TOC.
    -- Keep search, pins and the map usable until it discovers Layers.lua.
    local function withoutLayers()
        return {popup={IsShown=function() return false end,Hide=noop},reset=noop}
    end
    layersMenu=(app.NewLayers or withoutLayers)(bar,actions,function()
        if help then help.panel:Hide() end
        hideReport()
        closeFloor()
        actions.hideMenu()
        nav:hover()
        previous=editor:IsShown() and editor or results:IsShown() and results or nil
        if previous then previous:Hide() end
        query:ClearFocus()
        layersMenu:refresh()
        layersMenu.popup:Show()
        actions.draw()
    end,function() nav:closeLayers() end,function(q) nav:search(q) end,explorer,function()
        if fogButton then fogButton:SetChecked(explorer:shading()) end
    end)
    function nav:quiet() return layersMenu.quiet end
    function nav:showTram() layersMenu:showTram() end
    function nav:trams() return actions.setting("trams",false) end
    function nav:toggleLayers(quiet)
        if layersMenu.toggle then
            closeFloor()
            layersMenu:toggle(quiet and "RightButton" or "LeftButton")
        end
    end
    function nav:updateLayers(reset)
        if layersMenu.updateInteriors then layersMenu:updateInteriors() end
        if reset then layersMenu:reset() end
        if choosingLayers() then layersMenu:refresh()
        elseif layersMenu.invalidate then layersMenu:invalidate() end
    end
    local function dismiss()
        hideReport()
        if explorer then explorer:clear() end
        closeFloor()
        nav:hover()
        hideLayers()
        local redraw=temporary()
        results:Hide()
        editor:Hide()
        query:ClearFocus()
        input:ClearFocus()
        note:ClearFocus()
        query:SetText("")
        selected,confirm=nil,nil
        clipLabels()
        if redraw and view:IsShown() then actions.draw() end
    end
    function nav:close(resetTrip)
        if sketch and sketch.active then
            sketch:close()
            if view:IsVisible() then actions.draw() end
        end
        glow:clear()
        dismiss()
        if resetTrip and explorer then explorer:reset() end
        if resetTrip then area=nil;clearTrip() end
    end
    -- This field contains only the camera snapshot. Keep it independent of
    -- pin text and create the controls only when the first link is requested.
    function nav:report(link,title,anchor)
        if editor:IsShown() or previous==editor then
            print("BazMap • Finish editing your pin before copying a map view.")
            return
        end
        dismiss()
        actions.hideMenu()
        if not report then
            report=panel(view,342,113,10)
            report.title=text(report,14,S.gold,13,12,262)
            local button=S.button(report,"Done",58,22,hideReport)
            button:SetPoint("TOPRIGHT",-9,-7)
            local line=S.input(report,nil,304)
            report.line=line
            line:SetPoint("TOPLEFT",20,-39)
            line:SetMaxLetters(160)
            local chord=IsMacClient and IsMacClient() and "Cmd+C" or "Ctrl+C"
            text(report,13,S.paper,12,69,318,"CENTER"):SetText("Press "..chord.." to copy the local viewer link.")
            text(report,12,S.mist,12,89,318,"CENTER"):SetText("Map position and zoom only. Nothing sent.")
            line:HookScript("OnTextChanged",function(self)
                if report.link and self:GetText()~=report.link then self:SetText(report.link);self:HighlightText() end
            end)
            line:SetScript("OnEscapePressed",hideReport)
            line:SetScript("OnEnterPressed",hideReport)
            report:SetScript("OnHide",function()
                line:ClearFocus()
                report.link=false
                line:SetText("")
            end)
        end
        report:ClearAllPoints()
        report:SetPoint(anchor,view,anchor,anchor=="TOPRIGHT" and -8 or 8,-8)
        report.title:SetText(title)
        report.link=link
        report:Show()
        report.line:SetText(link)
        report.line:SetFocus()
        report.line:HighlightText()
    end
    local favorite=CreateFrame("CheckButton",nil,editor,"UICheckButtonTemplate")
    favorite:SetSize(23,23)
    favorite:SetPoint("TOPLEFT",13,-111)
    favorite:SetHitRectInsets(0,-65,0,0)
    local favoriteLabel=S.text(favorite,12,S.paper)
    favoriteLabel:SetPoint("LEFT",favorite,"RIGHT",1,0)
    favoriteLabel:SetText("Favorite")
    favorite:SetScript("OnClick",disarm)
    local close=editor.CloseButton
    if type(close)~="table" then
        close=CreateFrame("Button",nil,editor,"UIPanelCloseButton")
        close:SetPoint("TOPRIGHT",0,0)
    end
    close:SetScript("OnClick",dismiss)
    local function updateEditor()
        local g=gps()
        save:SetText(saved and "Update" or "Save")
        follow:SetText(tracker.pin==selected and "Stop" or g and "Navigate" or "Track")
        remove:SetText(confirm and "Confirm" or saved and "Delete" or "Cancel")
        if confirm and sketch and selected.uid then
            coords:SetText("|cffffaa55Delete pin & art for all characters?|r")
        else
            showCoordinates()
        end
    end
    function nav:revealEditor()
        if not selected or not editor:IsShown() then return end
        local r=book.byID[selected.map]
        actions.reveal(r.data,editor:GetWidth(),editor:GetHeight(),book:point(selected.map,selected.x,selected.y))
    end
    local function edit(p,isSaved)
        dismiss()
        clearTrip()
        selected,saved=p,isSaved
        caption:SetText(isSaved and "Saved Pin" or p.approximate and "Approx. Pin" or "New Pin")
        favorite:SetChecked(p.favorite==true)
        input:SetText(p.name)
        input:SetCursorPosition(0)
        note:SetText(p.note or "")
        note:SetCursorPosition(0)
        showHint()
        pick(p.color)
        updateEditor()
        editor:Show()
        nav:revealEditor()
        actions.draw()
    end
    local function commit()
        local p=selected
        local name=clean(input:GetText())
        if name=="" then name=book.byID[p.map].name end
        p.name=name
        local memo=clean(note:GetText())
        p.note=memo~="" and memo or nil
        p.favorite=favorite:GetChecked() and true or nil
        p.color=color
        if not saved then table.insert(pins(),1,p) end
        saved=true
        confirm=nil
        return p
    end
    local function store()
        local auto=not saved and actions.setting("trackNew",false)
        local p=commit()
        if auto then tracker:start(p) end
        dismiss()
        actions.draw()
        return p
    end
    save=S.button(editor,"Save",sketch and 70 or 88,24,store)
    save:SetPoint("TOPLEFT",11,-146)
    input:SetScript("OnEnterPressed",store)
    input:SetScript("OnEscapePressed",dismiss)
    note:SetScript("OnEnterPressed",store)
    note:SetScript("OnEscapePressed",dismiss)
    follow=S.button(editor,"Navigate",sketch and 84 or 110,24,function()
        if tracker.pin==selected then
            tracker:stop()
            updateEditor()
            actions.draw()
            return
        end
        local p=commit()
        tracker:start(p)
        edit(p,true)
        actions.draw()
    end)
    follow:SetPoint("LEFT",save,"RIGHT",sketch and 4 or 6,0)
    follow:SetScript("OnEnter",function(self)
        GameTooltip:SetOwner(self,"ANCHOR_TOP")
        GameTooltip:SetText(self:GetText())
        local help=tracker.pin==selected and "Stop tracking and keep the saved pin."
            or gps() and "Save this pin and follow the BazGPS route or its direct arrow when routing is unavailable."
            or "Save this pin and show its direction and distance in the map header."
        GameTooltip:AddLine(help,1,1,1,true)
        GameTooltip:Show()
    end)
    local function leaveFollow(self) if GameTooltip:IsOwned(self) then GameTooltip:Hide() end end
    follow:SetScript("OnLeave",leaveFollow)
    follow:SetScript("OnHide",leaveFollow)
    remove=S.button(editor,"Cancel",sketch and 72 or 88,24,function()
        if saved then
            if not confirm then confirm=true;updateEditor();return end
            if tracker.pin==selected then tracker:stop() end
            if sketch then sketch:dropPin(selected) end
            for i,p in ipairs(pins()) do
                if p==selected then table.remove(pins(),i);break end
            end
        end
        dismiss()
        actions.draw()
    end)
    local fields={input,note,favorite,colorName,save,follow,remove,unpack(swatches)}
    if sketch then
        local attach=S.button(editor,"Draw",60,24,function(self)
            if GameTooltip:IsOwned(self) then GameTooltip:Hide() end
            local p=store()
            identify(p)
            sketch:start(p)
        end)
        fields[#fields+1]=attach
        attach:SetPoint("LEFT",follow,"RIGHT",4,0)
        remove:SetPoint("LEFT",attach,"RIGHT",4,0)
        attach:SetScript("OnEnter",function(self)
            GameTooltip:SetOwner(self,"ANCHOR_TOP")
            GameTooltip:SetText("Save pin and draw")
            GameTooltip:AddLine("Your marks stay on this character. Deleting the pin removes its drawings.",1,1,1,true)
            GameTooltip:Show()
        end)
        attach:SetScript("OnLeave",function(self) if GameTooltip:IsOwned(self) then GameTooltip:Hide() end end)
        attach:HookScript("OnHide",function(self) if GameTooltip:IsOwned(self) then GameTooltip:Hide() end end)
    else
        remove:SetPoint("LEFT",follow,"RIGHT",6,0)
    end
    addCopy(editor,caption,fields,function()
        if not selected then return end
        disarm()
        local name=clean(input:GetText())
        return location(selected.map,selected.x,selected.y)..(name~="" and " "..name or ""),selected,name,book.byID[selected.map].name
    end)
    function nav:drop(r,x,y,name,reported)
        if not r then print("BazMap • Choose a point inside a mapped zone.");return end
        edit({map=r.id,x=x,y=y,approximate=reported and true or nil,
            name=name and name~="" and name or fmt("%s  %.1f, %.1f",r.name,100*x,100*y)},false)
        input:SetFocus()
        input:HighlightText()
    end

    local visible=5
    local function placeTooltip(owner,p)
        local r=p.region
        GameTooltip:SetOwner(owner,"ANCHOR_RIGHT")
        GameTooltip:SetText(p.name)
        if p.x then
            GameTooltip:AddLine(fmt("%s   ~%.1f, %.1f",r.name,p.x*100,p.y*100),1,.82,0,true)
            if p.kind=="Area" then GameTooltip:AddLine("Approximate area center.",1,1,1,true) end
            GameTooltip:AddLine("Shift-click to review an approximate pin.",1,1,1,true)
        end
        if r.low then
            GameTooltip:AddLine("Typical zone levels   "..levelText(r),1,1,1)
            if playerLevel then
                GameTooltip:AddLine(fmt("Level %d   ·   %s",playerLevel,
                    playerLevel<r.low and "Below range" or playerLevel>r.high and "Above range" or "In range"),.85,.85,.85)
            end
        end
        local fish=fishingLevel(r)
        if fish then GameTooltip:AddLine("Fishing ~"..fish,.8,.8,.8) end
        GameTooltip:Show()
    end
    local function display()
        if mode=="nearby" then heading:SetText("Nearby services")
        elseif mode=="connections" then heading:SetText(matches[1] and matches[1].entrance and "Choose destination" or "Travel options")
        elseif routeHeading then heading:SetText(routeHeading)
        elseif mode=="pins" and nearOrigin==false and #matches>0 then heading:SetText("No position")
        elseif matches[focus] and matches[focus].pin then
            local p=matches[focus].pin
            local label=mode=="pins" and (nearOrigin and "Nearest" or onlyFavorites and "Favorites" or "Saved Pins") or "Pin"
            local prefix=label.."   "
            heading:SetText(fmt("%s|cffffffff%s%.2f, %.2f|r",prefix,p.approximate and "~" or "",p.x*100,p.y*100))
        elseif #matches==0 and mode~="pins" and app.ammo and app.ammo.request(clean(query:GetText())) then
            heading:SetText("No matching stock recorded")
        elseif mode=="pins" and onlyFavorites then
            heading:SetText(#matches>0 and "Favorite Pins" or query:GetText()=="" and "Mark a pin as Favorite" or "No matching favorites")
        elseif #matches==0 then
            heading:SetText(mode=="pins" and (query:GetText()=="" and "Shift-click to add a pin" or "No matching pins") or "No matching places")
        else heading:SetText(mode=="pins" and "Saved Pins" or "Destinations") end
        count:SetText(#matches==0 and "" or fmt("%d / %d",focus,#matches))
        local detail=mode=="search" and explorer and explorer.detail or false
        if zoneList then zoneList:SetShown(detail) end
        local exploring=mode=="search" and explorer and explorer.browsing or false
        if fogButton then
            if exploring then
                fogButton:ClearAllPoints()
                fogButton:SetPoint("TOPRIGHT",results,"TOPRIGHT",detail and -68 or -12,-2)
                fogButton:SetChecked(explorer:shading())
            end
            fogButton:SetShown(exploring)
        end
        local filtering=mode=="pins" and not routeHeading
        results.tabBar:SetShown(filtering)
        results.bazClose:SetShown(filtering)
        local emptyPins=filtering and #matches==0
        results.divider:SetShown(filtering and not emptyPins)
        if filtering then results:SelectTab(onlyFavorites and "favorites" or "all") end
        sortPins:SetShown(filtering and #pins()>0)
        if filtering then sortPins:SetText(nearOrigin and "Reset Sort" or "Near Me") end
        local inset=filtering and not emptyPins and 94 or exploring and (detail and 120 or 64) or 0
        -- Fit five pins even in the minimum 196-unit map viewport.
        local height=filtering and math.min(26,math.max(22,math.floor(((nav.height or 300)-86)/5))) or 28
        local showCount=not (detail and resultWidth<430)
        count:SetShown(showCount)
        local reserved=inset+(showCount and #matches>0 and 70 or 0)
        if narrowHeading~=reserved or results.rowHeight~=height then
            narrowHeading=reserved
            results.rowHeight=height
            heading:ClearAllPoints()
            heading:SetWidth(resultWidth-28-reserved)
            count:ClearAllPoints()
            local anchor=filtering and "BOTTOMLEFT" or "TOPLEFT"
            heading:SetJustifyH(emptyPins and "CENTER" or "LEFT")
            if emptyPins then
                heading:SetPoint("CENTER",results,"CENTER",0,-12)
            else
                heading:SetPoint(anchor,13,filtering and 13 or -7)
            end
            count:SetPoint(anchor,resultWidth-inset-84,filtering and 13 or -7)
            for i,row in ipairs(rows) do
                row:ClearAllPoints()
                row:SetPoint("TOPLEFT",8,(filtering and -31 or -28)-(i-1)*height)
                row:SetHeight(height)
            end
        end
        for i,row in ipairs(rows) do
            local index=i+first-1
            local m=matches[index]
            if m and m.exploreZone and i<=visible then m.note=explorer:status(m.exploreZone.id) end
            row:SetShown(m~=nil and i<=visible)
            if row.hovered and row.entry~=m then
                if m and m.people then people:tooltip(row,m.people)
                elseif m and m.hearth then hearthTooltip(row,m)
                elseif m and (m.exploreZone or m.explorePiece) then explorer:tooltip(row,m)
                elseif m and m.pin then pinTooltip(row,m.pin,"ANCHOR_RIGHT")
                elseif m and m.service then services:tooltip(row,m.service,"ANCHOR_RIGHT")
                elseif m and m.entrance then entrances:tooltip(row,m.entrance,"ANCHOR_RIGHT")
                elseif m and m.cave then app.CaveTooltip(row,m)
                elseif m and m.plan then app.flights:itinerary(row,m.plan)
                elseif m and m.stop then transport:tooltip(row,m.stop,"ANCHOR_RIGHT")
                elseif m and m.place and (m.place.x or m.place.kind=="Zone") then placeTooltip(row,m.place)
                elseif GameTooltip:IsOwned(row) then GameTooltip:Hide() end
            end
            row.entry=m
            if m then
                row.title:SetText(m.pin and m.pin.favorite and "|TInterface\\TargetingFrame\\UI-RaidTargetingIcon_1:14:14|t "..m.name or m.name)
                local tagged=m.pin and m.pin.color
                S.pinBadge(row,row,tagged,12,0,2,"LEFT")
                local indent=tagged and 24 or 7
                local preview=m.ground~=nil or m.cave~=nil or m.entrance and app.NewFloors and app.floorData[m.entrance.instance]~=nil or false
                row.floorButton:SetShown(preview)
                if row.measuredNote~=m.note or not row.naturalWidth then
                    meter:SetText(m.note or "")
                    row.measuredNote=m.note
                    row.naturalWidth=math.ceil(meter:GetStringWidth())+4
                end
                -- Keep a stable distance column as exploration estimates change.
                local width=math.min(math.max(m.explorePiece and 80 or preview and 64 or 40,row.naturalWidth),
                    math.floor((resultWidth-(preview and 56 or 0))*.37))
                if row.indent~=indent or row.noteWidth~=width or row.preview~=preview or row.panelWidth~=resultWidth then
                    row.panelWidth=resultWidth
                    row.preview=preview
                    row.indent,row.noteWidth=indent,width
                    row.title:ClearAllPoints()
                    row.title:SetPoint("TOPLEFT",indent,-6)
                    row.title:SetWidth(resultWidth-34-width-indent-(preview and 56 or 0))
                    row.note:ClearAllPoints()
                    row.note:SetPoint("TOPRIGHT",row,"TOPRIGHT",preview and -63 or -7,-7)
                    row.note:SetWidth(width)
                end
                row.note:SetText(m.note)
                row.glow:SetShown(index==focus)
                row.title:SetTextColor(unpack(index==focus and S.gold or S.paper))
            end
        end
        local shown=math.min(visible,#matches)
        -- Leave space for both corners even with zero or one result.
        results:SetHeight(filtering and math.max(126,73+shown*height) or math.max(111,34+shown*height))
        clipLabels()
    end
    local function showFloor(item)
        if not (item and app.NewFloors and (item.ground or item.cave or item.entrance and app.floorData[item.entrance.instance])) then return end
        nav:hover()
        query:ClearFocus()
        results:Hide()
        if not nav.floors then
            nav.floors=app.NewFloors(view,actions,function()
                local direct=nav.floors.direct
                closeFloor()
                if direct then return end
                first=math.max(1,math.min(first,#matches-visible+1),focus-visible+1)
                results:Show()
                display()
                query:SetFocus()
            end)
        end
        local opened=nav.floors:open(item.cave or item.ground or item.entrance,nav.width,nav.height)
        actions.draw()
        return opened~=false
    end
    function nav:currentPlan(p)
        actions.hideMenu()
        dismiss()
        if p.cavePages then
            actions.pause()
            return showFloor({cave=p})
        end
        return showFloor({entrance=p})
    end
    function nav:leaveInstance()
        if nav.floors and nav.floors.direct then closeFloor() end
    end
    local function attempt(item)
        if item and item.hearth and item.name~=bindName() then return nav:search("hearthstone") end
        if not item or item.offMap then return end
        if item.exploreZone then return nav:search("explore "..item.exploreZone.name) end
        if (item.ground or item.cave and not item.coordinate or IsShiftKeyDown and IsShiftKeyDown()) and showFloor(item) then return end
        area=nil
        dismiss()
        if item.plan then preview(item.plan);return end
        if item.service and not item.coordinate then
            local p=item.service
            nav:drop(p.r,p.x,p.y,p.name,true)
            return
        end
        clearTrip()
        if item.entrance then
            local p=item.entrance
            local u,v=book:point(p.r.id,p.x,p.y)
            actions.go(p.r.data,u,v,p.r.id,p.r.data==app.atlas.forge and 245 or 1000)
            nav:drop(p.r,p.x,p.y,p.name..(p.side and " ("..p.side..")" or ""),true)
            return
        end
        if item.stop and item.stop.flight and (item.depart or IsControlKeyDown and IsControlKeyDown()) then
            nav:search("fp "..item.stop.short.." to ")
            return
        end
        if item.coordinate then
            local arrival=item.stop and transport:visit(item.stop)
            if arrival then
                nav:drop(arrival.r,arrival.x,arrival.y,arrival.name,true)
                return
            end
            local r=item.coordinate
            local u,v=book:point(r.id,item.x,item.y)
            actions.go(r.data,u,v,r.id,r.data==app.atlas.forge and 245 or 1100)
            nav:drop(r,item.x,item.y,item.label,item.reported)
            if item.explorePiece then
                explorer:select(item)
                actions.draw()
            end
        elseif item.jump then actions.jump(item.jump)
        elseif item.pin then
            local p=item.pin
            local r=book.byID[p.map]
            local u,v=book:point(p.map,p.x,p.y)
            actions.go(r.data,u,v,r.id,r.data==app.atlas.forge and 245 or 1100)
            edit(p,true)
        else
            local p=item.place
            if p.kind=="City" and p.region.id==1455 then return actions.jump("ironforge") end
            local draft=p.x and IsShiftKeyDown and IsShiftKeyDown()
            if p.x and not draft then area=p end
            local extent=p.kind=="District" and 245 or p.kind=="Zone" and math.abs(p.region.dn)*1.05 or p.kind=="City" and 1400 or 1000
            actions.go(p.data,p.u,p.v,p.region and p.region.id,extent)
            if draft then nav:drop(p.region,p.x,p.y,p.name,true) end
        end
    end
    -- Use the client's breadcrumb parents, limited to destinations the
    -- terrain viewer can actually project. Search and Maps share attempt().
    function nav:mapMenu(root)
        book:load()
        local nodes,top={},{}
        local function add(id,label,item,parent)
            local node={name=label,item=item,children={},parent=parent}
            nodes[id]=node
            return node
        end
        local function shortcut(id,key,parent)
            for _,p in ipairs(places) do
                if p[2]==key then return add(id,p[1],{jump=key},parent) end
            end
        end
        local world=shortcut("world","world")
        shortcut(1414,"kalimdor")
        shortcut(1415,"ek")
        shortcut("maelstrom","maelstrom")
        shortcut("drowned","drowned",1415)
        shortcut(2521,"zephras")
        local parents={}
        -- Prefer the same direct children used by the stock navigation bar.
        -- A client may expose a zone only through its own parentMapID.
        local function children(id)
            if not C_Map.GetMapChildrenInfo then return end
            for _,child in ipairs(C_Map.GetMapChildrenInfo(id) or {}) do
                if child.mapID and child.mapID~=id then parents[child.mapID]=id end
            end
        end
        children(1414)
        children(1415)
        for _,p in ipairs(book.places) do
            if p.kind=="City" or p.kind=="Zone" then
                local id=p.region.id
                if p.kind=="Zone" then children(id) end
                if not parents[id] then
                    local info=C_Map.GetMapInfo(id)
                    if info and info.parentMapID~=id then parents[id]=info.parentMapID end
                end
                if id~=2521 and (not C_Map.IsMapValidForNavBarDropdown or C_Map.IsMapValidForNavBarDropdown(id)) then
                    add(id,p.name,{place=p},p.data==app.atlas.west and 1414 or 1415)
                end
            end
        end
        -- Retain the hand-framed destinations if the client is still
        -- loading its coordinate transforms on first open.
        if not book.byID[1429] then shortcut(1429,"elwynn",1415) end
        if not book.byID[1453] then shortcut(1453,"stormwind",1415) end
        for id,node in pairs(nodes) do
            local parent=nodes[parents[id]] or nodes[node.parent]
            if node~=world then
                local list=parent and parent.children or top
                list[#list+1]=node
            end
        end
        local function selectMap(node)
            return function() attempt(node.item) end
        end
        local function populate(menu,list)
            table.sort(list,function(a,b) return a.name<b.name end)
            if #list>14 and menu.SetScrollMode then menu:SetScrollMode(math.min(420,UIParent:GetHeight()*.7)) end
            for _,node in ipairs(list) do
                if #node.children>0 then
                    local sub=menu:CreateButton(node.name)
                    sub:CreateButton("View "..node.name,selectMap(node))
                    sub:CreateDivider()
                    populate(sub,node.children)
                else
                    menu:CreateButton(node.name,selectMap(node))
                end
            end
        end
        root:CreateButton(world.name,selectMap(world))
        root:CreateDivider()
        populate(root,top)
    end
    local function move(delta)
        focus=math.max(1,math.min(#matches,focus+delta))
        first=math.max(1,math.min(focus,math.max(first,focus-visible+1)))
        display()
    end
    for i=1,5 do
        local row=CreateFrame("Button",nil,results)
        row:SetSize(resultWidth-16,28)
        row:SetPoint("TOPLEFT",8,-28-(i-1)*28)
        row.glow=row:CreateTexture(nil,"ARTWORK")
        row.glow:SetTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight")
        row.glow:SetBlendMode("ADD")
        row.glow:SetAlpha(.55)
        row.glow:SetAllPoints()
        row.title=text(row,14,S.paper,7,6,179)
        row.note=S.text(row,12,S.mist,"RIGHT")
        row.note:SetPoint("TOPRIGHT",row,"TOPRIGHT",-7,-7)
        row.floorButton=S.button(row,"Map",54,22,function()
            focus=first+i-1
            showFloor(matches[focus])
        end)
        row.floorButton:SetPoint("RIGHT",-4,0)
        row.floorButton:Hide()
        row:SetScript("OnClick",function() attempt(matches[first+i-1]) end)
        row.hovered=false
        row:SetScript("OnEnter",function(self)
            focus=first+i-1
            self.hovered=true
            self.entry=nil
            display()
        end)
        local function leave(self)
            self.hovered=false
            if GameTooltip:IsOwned(self) then GameTooltip:Hide() end
        end
        row:SetScript("OnLeave",leave)
        row:SetScript("OnHide",leave)
        rows[i]=row
    end
    results:EnableMouseWheel(true)
    results:SetScript("OnMouseWheel",function(_,d) move(-d) end)
    local onlineRevision
    if people then
        function people.hoveredRow()
            if not onlineRevision or not results:IsVisible() then return end
            for _,row in ipairs(rows) do
                if row.hovered and row.entry and row.entry.people and GameTooltip:IsOwned(row) then return row,row.entry.people end
            end
        end
    end
    local function search(keepRegion)
        onlineRevision=nil
        local raw=query:GetText() or ""
        if explorer then explorer.detail,explorer.browsing=false,false end
        local q=key(raw)
        matches,first,focus={},1,1
        routeHeading,origin=nil,nil
        -- Resolve shared pins before interpreting a label as a route.
        local native=raw:find("|Hworldmap:",1,true)
        local region=raw:match("^%s*(.-) %d+%.%d%d%d, %d+%.%d%d%d")
        if native then
            local id,x,y,label=chatPoint(raw)
            raw=id and location(id,x,y)..label or ""
        end
        if native or raw:match("^%s*#%d+%s") or region and book:regionFor(region) then
            local r,x,y,label=book:coordinates(raw)
            if r then
                local code=location(r.id,x,y)
                for _,p in ipairs(pins()) do
                    if p.map==r.id and location(p.map,p.x,p.y)==code then
                        matches[#matches+1]={pin=p,name=p.name,note="Saved"}
                    end
                end
                if #matches>0 then
                    routeHeading="Already saved here"
                else
                    routeHeading=fmt("%s  %.2f, %.2f",r.name,x*100,y*100)
                    local name=clean(label)
                    matches[1]={coordinate=r,x=x,y=y,label=name,name=name~="" and name or r.name,note="New Pin"}
                end
            else routeHeading="Check map ID and coordinates" end
            display()
            return
        end
        if mode~="pins" then
            playerLevel=readLevel()
            local request=lower(clean(raw))
            if people and (request=="online" or request:find("^online%s")) then
                routeHeading=people:search(request:sub(7):gsub("^%s+",""),matches)
                onlineRevision=people.revision
                if keepRegion then
                    for i,m in ipairs(matches) do
                        if m.people==keepRegion then focus=i;first=math.max(1,i-visible+1);break end
                    end
                end
                display()
                return
            end
            if app.SearchCaves then
                routeHeading=app.SearchCaves(request,matches,book)
                if routeHeading then display();return end
            end
            if app.SearchGrounds then
                routeHeading=app.SearchGrounds(request,matches)
                if routeHeading then display();return end
            end
            if request=="hearth" or request=="hearthstone" then
                local name=bindName()
                routeHeading=name and "Hearthstone" or "Hearthstone unavailable"
                if name then matches[1]=hearthResult(book,services,name) end
                display()
                return
            end
            if explorer then
                routeHeading=explorer:search(request,matches)
                if routeHeading then display();return end
            end
            local target=tonumber(request:match("^level%s*(%d%d?)$") or request:match("^lvl?%s*(%d%d?)$"))
            if target or request=="level" then
                target=target or playerLevel
                routeHeading=target and ("Zones at level "..target) or "Try level 30"
                if target then
                    for _,p in ipairs(book.places) do
                        local r=p.region
                        if p.kind=="Zone" and r.low and r.low<=target and target<=r.high then
                            matches[#matches+1]={name=p.name,place=p,note=levelText(r),rank=math.abs(target*2-r.low-r.high)}
                        end
                    end
                    table.sort(matches,function(a,b)
                        if a.rank~=b.rank then return a.rank<b.rank end
                        return a.name<b.name
                    end)
                    if #matches==0 then routeHeading="No matching zones" end
                end
                display()
                return
            end
        end
        if mode~="pins" and transport.routes then
            routeHeading,origin=transport:routes(clean(raw),matches)
            if routeHeading then
                table.sort(matches,function(a,b)
                    if a.rank~=b.rank then return a.rank<b.rank end
                    if a.distance~=b.distance then return a.distance<b.distance end
                    return a.name<b.name
                end)
                display()
                return
            end
        end
        local exact=mode~="pins" and book:regionFor(clean(raw))
        if mode~="pins" and raw:find("%d") then
            local r,x,y,label=book:coordinates(raw,actions.zone())
            if r then
                matches[1]={coordinate=r,x=x,y=y,label=clean(label),rank=-1,
                    name=fmt("%s  %.2f, %.2f",r.name,x*100,y*100),note="New Pin"}
            end
        end
        local list=pins()
        local terms=#list>0 and pinWords(book,raw)
        local function match(name,note,pin,place,jump,serial)
            local k=key(name)
            local at=k:find(q,1,true)
            local alias=exact and place and (place.kind=="Zone" or place.kind=="City") and place.region==exact
            local extra
            if pin and not at then
                local r=book.byID[pin.map]
                local zone,description,color=key(r.name),pin.note and key(pin.note),pin.color and key(pin.color)
                extra=description and description:find(q,1,true) or color==q or zone:find(q,1,true)
                    or terms and containsWords(terms,r,k,description,color,zone)
            end
            if not at and not alias and jump~=q and not extra then return end
            matches[#matches+1]={name=name,note=note,pin=pin,place=place,jump=jump,
                serial=serial,rank=jump=="drowned" and k==q and .2 or (k==q or alias or jump==q) and 0 or at==1 and 1 or extra and 5 or 2}
        end
        -- Partition the list without reordering saves or changing marker hit priority.
        if mode=="pins" then
            for i,p in ipairs(list) do
                local r=book.byID[p.map]
                if r and p.favorite then match(p.name,r.name,p,nil,nil,i) end
            end
        end
        if mode~="pins" or not onlyFavorites then
            for i,p in ipairs(list) do
                local r=book.byID[p.map]
                if r and (mode~="pins" or not p.favorite) then match(p.name,mode=="pins" and r.name or "Pin",p,nil,nil,i) end
            end
        end
        if mode=="pins" and nearOrigin then
            local metric=actions.setting("useMeters",false)
            for _,m in ipairs(matches) do
                local label,distance=bearing(book,nearOrigin,m.pin,metric,false)
                m.distance=distance or math.huge
                if distance then m.note=label end
            end
            table.sort(matches,function(a,b)
                if a.distance~=b.distance then return a.distance<b.distance end
                if (not a.pin.favorite)~=(not b.pin.favorite) then return not not a.pin.favorite end
                return a.serial<b.serial
            end)
        elseif mode~="pins" then
            for _,p in ipairs(places) do
                if q=="" or not book.byName[lower(p[1])] then match(p[1],"Map",nil,nil,p[2]) end
            end
            if q~="" then
                for _,p in ipairs(book.places) do
                    local r=p.region
                    if p.kind~="Landmark" then
                        match(p.name,p.kind=="Zone" and r.levels and levelText(r) or p.kind,nil,p)
                    end
                end
                book:searchAreas(clean(raw),matches,actions.zone())
                -- A mine can have a surface destination and a separate area
                -- result. Keep both actions clear even in compact windows.
                if matches[1] and matches[1].cave then
                    for _,site in ipairs(matches) do
                        if not site.cave then break end
                        for _,m in ipairs(matches) do
                            if m.place and m.place.kind=="Area" and m.name==site.name and m.place.region.name==site.zone then
                                m.note="~Center"
                            end
                        end
                    end
                end
                services:search(clean(raw),matches)
                transport:search(clean(raw),matches)
                if entrances then entrances:search(clean(raw),matches) end
                if #matches==0 and not (app.ammo and app.ammo.request(clean(raw))) then
                    if raw:lower():match("^%s*/way%s") or raw:match("%d[%d%.]*[%s,]+%d") then
                        routeHeading="Check zone and coordinates"
                    elseif book:suggest(clean(raw),matches,actions.zone()) then
                        routeHeading="Did you mean?"
                    end
                end
                table.sort(matches,function(a,b)
                    if a.rank~=b.rank then return a.rank<b.rank end
                    if a.distance and b.distance then
                        if a.distance~=b.distance then return a.distance<b.distance end
                        if a.name==b.name then return a.serial<b.serial end
                    end
                    if (a.pin~=nil)~=(b.pin~=nil) then return a.pin~=nil end
                    if a.pin and b.pin and a.name==b.name then return a.serial<b.serial end
                    if a.name==b.name then return a.note<b.note end
                    return a.name<b.name
                end)
            end
        end
        display()
    end
    if explorer then
        explorer:listen(function()
            if mode=="search" and results:IsVisible() and query:GetText():lower():match("^%s*explore%f[%A]") then search() end
        end)
    end
    local function open(which,group,departures)
        hideReport()
        closeFloor()
        -- Snapshot the locations before a redraw can recycle this marker.
        if group then
            results:Hide()
            query:SetText("")
            matches,first,focus={},1,1
            routeHeading,origin=nil,nil
            local preferred
            for i,p in ipairs(group) do
                if p.entrance then
                    matches[i]=entrances:result(p)
                elseif which=="connections" then
                    local name=p.flight and p.short or p.short.." to "..p.next.short
                    local route=departures and p.flight and departures[p.flight]
                    local depart=departures and p.flight and not route
                    if route and not preferred then preferred=i end
                    if depart and not preferred and not departures.origin then preferred=i end
                    matches[i]={stop=p,name=name,note=route and "Preview" or depart and "Depart" or p.kind,
                        plan=route,depart=depart,
                        coordinate=p.r,x=p.x,y=p.y,label=p.label,reported=true}
                else
                    local name=p.kind=="mailbox" and fmt("Mailbox  %.1f, %.1f",p.x*100,p.y*100) or p.name
                    matches[i]={service=p,name=name,note=(p.showAmmo or p.unknown) and p.ammoNote or p.note}
                end
            end
            if preferred then focus=preferred;first=math.max(1,focus-visible+1) end
        end
        actions.pause()
        actions.hideMenu()
        hideLayers()
        local redraw=temporary()
        editor:Hide()
        selected,confirm=nil,nil
        if redraw then actions.draw() end
        mode=which
        if explorer and which=="search" then explorer:reset() end
        results:Show()
        if group then display() else search() end
    end
    query:HookScript("OnTextChanged",function()
        if results:IsShown() then
            if mode=="nearby" or mode=="connections" then mode="search" end
            search()
        end
    end)
    query:HookScript("OnEditFocusGained",function() if not results:IsShown() then open("search") end end)
    query:SetScript("OnEnterPressed",function() attempt(matches[focus]) end)
    query:SetScript("OnEscapePressed",dismiss)
    query:SetScript("OnArrowPressed",function(_,k)
        if k=="UP" or k=="DOWN" then move(k=="UP" and -1 or 1) end
    end)
    results:SetCloseShown(true)
    results.bazClose:SetScript("OnClick",dismiss)
    for id,button in pairs(results.tabButtons) do
        button:SetScript("OnClick",function(self)
            onlyFavorites=self.id=="favorites"
            search()
            query:SetFocus()
        end)
    end
    sortPins:SetScript("OnClick",function()
        if nearOrigin then nearOrigin=nil else nearOrigin=locate() end
        search()
        query:SetFocus()
    end)
    function nav:showPins(favorites,value,nearby)
        dismiss()
        onlyFavorites=favorites
        nearOrigin=nil
        if nearby then nearOrigin=locate() end
        query:SetText(value or "")
        open("pins")
        query:SetFocus()
    end
    local pinButton=S.mapTool(bar,"Pins",true)
    pinButton:SetScript("OnClick",function(self,which)
        if GameTooltip:IsOwned(self) then GameTooltip:Hide() end
        local favorites=which=="RightButton"
        if results:IsShown() and mode=="pins" and onlyFavorites==favorites then dismiss()
        else nav:showPins(favorites) end
    end)
    pinButton:SetPoint("RIGHT",app.NewLayers and -32-(layersMenu.toolWidth or 0) or -2,0)
    pinButton:RegisterForClicks("LeftButtonUp","RightButtonUp")
    pinButton:SetScript("OnEnter",function(self)
        GameTooltip:SetOwner(self,"ANCHOR_BOTTOM")
        GameTooltip:SetText("Saved Pins")
        GameTooltip:AddLine("Right-click for favorites.",1,1,1)
        GameTooltip:Show()
    end)
    local function leavePins() if GameTooltip:IsOwned(pinButton) then GameTooltip:Hide() end end
    pinButton:SetScript("OnLeave",leavePins)
    pinButton:SetScript("OnHide",leavePins)
    function nav:search(value)
        dismiss()
        query:SetText(value or "")
        open("search")
        query:SetFocus()
    end
    -- Bind events arrive with the map closed, including repeat binds in the
    -- same town. Always invalidate the old point before sampling again.
    function nav:bound()
        if type(BazMapCharacter)~="table" then BazMapCharacter={} end
        BazMapCharacter.hearth=nil
        local name=bindName()
        local ok,inside=true,false
        if IsInInstance then ok,inside=pcall(IsInInstance) end
        if name and ok and not (issecretvalue and issecretvalue(inside)) and inside==false then
            local success,data,_,_,id,x,y=pcall(actions.unitPoint,"player")
            if success and data then BazMapCharacter.hearth={name=name,map=id,x=x,y=y} end
        end
        if mode=="search" and results:IsVisible() then
            local q=lower(clean(query:GetText()))
            if q=="hearth" or q=="hearthstone" then search() end
        end
    end
    -- Use the journal footer at normal sizes. On a narrow map the readout
    -- moves inside the canvas so it never runs underneath the buttons.
    local inset=S.readout(view,382,50,2)
    inset:SetPoint("BOTTOMLEFT",12,12)
    local shortCursor=text(inset,12,S.paper,15,9,261)
    local shortPlayer=text(inset,12,S.mist,15,26,261)
    local shortLevel=text(inset,12,S.gold,276,9,91,"RIGHT")
    local shortFishing=text(inset,12,S.mist,276,26,91,"RIGHT")
    local status=actions.status
    status:ClearAllPoints()
    status:SetPoint("LEFT",13,5)
    status:SetPoint("RIGHT",actions.locate,"LEFT",-10,8)
    local you=S.text(actions.footer,12,S.mist)
    you:SetPoint("LEFT",13,-10)
    you:SetPoint("RIGHT",actions.locate,"LEFT",-10,-7)
    function app.attachMapHelp(host)
        if not host.CreateQuickHelp or help then return end
        help=host:CreateQuickHelp(actions.footer,{
            width=352,column=150,
            tabs={
                {id="map",name="BazMap Help",rows={
                    {"Mouse wheel","Zoom at the cursor"},
                    {"Drag the map","Pan around Azeroth"},
                    {"Find Me","Resume following"},
                    {"Shift-click Find Me","Keep the current zoom"},
                    {"Search","Try bank IF or Goldshire"},
                    {"/bazmap guide","Open the full guide"},
                }},
                {id="pins",name="Pins",rows={
                    {"Shift-click terrain","Drop a pin"},
                    {"Save","Keep the pin and note"},
                    {"Right-click Pins","Open Favorites"},
                    {"Near Me","Sort pins by distance"},
                    {"Copy","Share a pin location"},
                    {"Escape","Cancel an edit"},
                }},
                {id="tracking",name="Tracking",rows={
                    {"Magnifier","Choose map layers"},
                    {"Right-click it","Hide or restore extras"},
                    {"Shift-click a layer","Add a shortcut"},
                    {"Presets","Try a temporary view"},
                    {"Services","Show banks and vendors"},
                    {"Trainers","Choose trainer icons"},
                }},
            },
            beforeShow=function()
                actions.hideMenu()
                nav:closeLayers()
                nav:hover()
                query:ClearFocus()
            end,
        })
        help:SetPoint("RIGHT",actions.footer,"RIGHT",-34,-3)
        help:HookScript("OnEnter",function(self)
            if GameTooltip:IsOwned(self) then
                GameTooltip:SetOwner(self,"ANCHOR_TOP")
                GameTooltip:SetText("BazMap Help")
                GameTooltip:Show()
            end
        end)
        help.panel:ClearAllPoints()
        help.panel:SetPoint("BOTTOMRIGHT",actions.footer,"TOPRIGHT",-10,5)
        app.mapHelp=help
    end
    -- In a framed window the journal title is free. In fullscreen leave a
    -- stable slot next to the close controls and preserve any pin bearing.
    local flightGap=10
    local ride=S.text(header,12,S.gold,"RIGHT")
    ride:SetPoint("RIGHT",header,"RIGHT",-76-flightGap,3)
    ride:Hide()
    local rideName=S.text(header,12,S.paper,"RIGHT")
    rideName:SetPoint("RIGHT",header,"RIGHT",-76-flightGap,10)
    rideName:Hide()
    local flightWidth,flightLabel,flightTime=0
    -- At minimum window size there are 82 units after search and buttons.
    -- Keep the bearing on its own line and let the pin name ellipsize.
    local minPin,minClock=80,112
    function nav:updateFlight(full,W)
        nav.flightStamp=app.flights.stamp
        local name,time=app.flights:remaining()
        local total=W-nav.barLeft-(full and 76 or 14)-6
        local reserved=tracker.pin and 130 or 82
        if full and name then reserved=(tracker.pin and 120 or 0)+minClock end
        local width=math.min(384,math.max(304,total-reserved))
        local resized=width~=nav.barWidth
        if resized then
            nav.barWidth=width
            bar:SetWidth(width)
            query:SetWidth(width-(app.NewLayers and 68 or 38)-(layersMenu.toolWidth or 0))
            if type(query.Instructions)=="table" then
                query.Instructions:SetText(width<370 and "Search" or "Search places and pins")
            end
        end
        local space=0
        if full and name then
            local available=total-width
            local reserve=math.max(minPin,math.min(120,available-minClock))
            local budget=available-(tracker.pin and reserve or 0)
            if budget>=minClock then space=math.min(budget,275) end
        end
        local changed=resized or flightWidth~=space
        if not changed and name==flightLabel and time==flightTime and W==nav.flightWidth and full==nav.flightFull then return end
        nav.flightWidth,nav.flightFull=W,full
        flightWidth,flightLabel,flightTime=space,name,time
        local text,stack=nil,false
        if name and (not full or space>0) then
            local budget=full and space-12-flightGap or W-150
            local prefix=full and "" or "BazMap  •  "
            text=prefix.."Flight to "..name.."   "..time
            meter:SetText(text)
            if full then
                stack=meter:GetStringWidth()>budget
                if stack then
                    rideName:SetWidth(budget)
                    meter:SetText("Flight to "..name)
                    rideName:SetText(meter:GetStringWidth()<=budget and meter:GetText() or name)
                end
                ride:SetWidth(budget)
                ride:SetText(stack and time or text)
            elseif meter:GetStringWidth()>budget then
                text=prefix.."Flight   "..time
            end
        end
        if stack~=rideName:IsShown() then
            ride:ClearAllPoints()
            ride:SetPoint("RIGHT",header,"RIGHT",-76-flightGap,stack and -4 or 3)
            rideName:SetShown(stack)
        end
        ride:SetShown(space>0)
        if not full then actions.rideTitle(text) end
        return changed
    end
    local destination=CreateFrame("Button",nil,header)
    destination:SetHeight(26)
    destination:RegisterForClicks("LeftButtonUp","RightButtonUp")
    destination:Hide()
    local direction=S.text(destination,12,S.gold,"RIGHT")
    local title=S.text(destination,12,S.paper,"RIGHT")
    destination:SetScript("OnClick",function(_,button)
        local p=tracker.pin
        if not p then return end
        if button=="RightButton" then
            tracker:stop()
            if editor:IsShown() then updateEditor() end
            actions.draw()
        else
            actions.hideMenu()
            attempt({pin=p})
        end
    end)
    destination:SetScript("OnEnter",function(self)
        local p=tracker.pin
        if not p then return end
        GameTooltip:SetOwner(self,"ANCHOR_BOTTOM")
        GameTooltip:SetText(p.name)
        GameTooltip:AddLine(fmt("%s   %.2f, %.2f",book.byID[p.map].name,p.x*100,p.y*100),1,.82,0)
        GameTooltip:AddLine("Direction and straight-line distance from you.",1,1,1,true)
        GameTooltip:AddLine("Click to view the pin. Right-click to stop tracking.",.82,.82,.82,true)
        GameTooltip:Show()
    end)
    local function leaveTarget(self)
        if GameTooltip:IsOwned(self) then GameTooltip:Hide() end
    end
    destination:SetScript("OnLeave",leaveTarget)
    destination:SetScript("OnHide",leaveTarget)
    local compact,short,lastCursor,lastPlayer,lastGPS,lastLevel,lastFish
    local room,lastText,lastName
    local lastPin,lastInstance,lastN,lastW,lastMetric,lastNarrow
    local function showTarget(player)
        local p=tracker.pin
        if not p or not room then return end
        local metric,narrow=actions.setting("useMeters",false),room<110
        if lastPin~=p or lastInstance~=player.instance or lastN~=player.n or lastW~=player.w
            or lastMetric~=metric or lastNarrow~=narrow then
            lastPin,lastInstance,lastN,lastW,lastMetric,lastNarrow=p,player.instance,player.n,player.w,metric,narrow
            local value=bearing(book,player,p,metric,narrow)
            if value~=lastText then direction:SetText(value);lastText=value end
        end
        if lastName~=p.name then title:SetText(p.name);lastName=p.name end
    end
    function nav:readout(player,r,x,y,estimated,parent,mapX,mapY)
        local old=tracker.pin
        local p=tracker:sync()
        local g=gps()
        if old~=p or lastGPS~=g then
            lastGPS=g
            if editor:IsShown() then updateEditor() end
            actions.draw()
        end
        showTarget(player)
        if bar:IsMouseOver() or journey:IsShown() and journey:IsMouseOver() or results:IsShown() and results:IsMouseOver()
            or editor:IsShown() and editor:IsMouseOver() then r=nil end
        local show=actions.setting("coordinates",true)
        local drawing=sketch and sketch.active
        glow:focus(not drawing and not layersMenu.quiet and not nav:reading() and not plan and r,parent,mapX,mapY)
        local busy=short and (results:IsShown() or editor:IsShown() or plan or choosingLayers())
        inset:SetShown(show and compact and not (help and help.panel:IsShown()) and not busy and not drawing)
        local cursor="|cffffd100Cursor|r   —"
        if r then
            cursor=fmt("|cffffd100Cursor|r  %s%s  %.2f, %.2f",estimated and "~" or "",r.name,x*100,y*100)
        end
        local current=player.data and book.byID[player.zone]
        local me=current and fmt("|cffffd100You|r      %s   %.2f, %.2f",current.name,player.x*100,player.y*100)
            or player.data and player.data.name and ("|cffffd100You|r      "..player.data.name)
            or "|cffffd100You|r      Location unavailable"
        if player.inTram then
            me="|cffffd100You|r      Deeprun Tram   "..(player.tram and "(projected)" or "Position unavailable")
        end
        local targetSkill=fishingLevel(r)
        if lastCursor~=cursor or lastLevel~=playerLevel or lastFish~=targetSkill then
            local level=levelText(r)
            local fish=targetSkill and "Fishing ~"..targetSkill or ""
            status:SetText(cursor.."  "..level.."  |cffcccccc"..fish.."|r")
            shortCursor:SetText(cursor)
            shortLevel:SetText(level)
            shortFishing:SetText(fish)
            lastCursor,lastLevel,lastFish=cursor,playerLevel,targetSkill
        end
        if lastPlayer~=me then
            you:SetText(me)
            shortPlayer:SetText(me)
            lastPlayer=me
        end
    end
    local markerX,markerY,radius
    clipLabels=function()
        journey:SetShown(plan~=nil and not results:IsShown() and not editor:IsShown() and not choosingLayers())
        local editing=editor:IsShown() and type(editor.pinLeft)=="number"
        local bottom=results:IsShown() and (9+results:GetHeight())
            or journey:IsShown() and 66 or choosingLayers() and 188 or 0
        for i=1,labelCount do
            local f=labels[i]
            local overlap=markerX and math.abs(f.dx-markerX)<f.hw+radius
                and math.abs(f.dy-markerY)<f.fontSize*.5+radius
            if editing then
                local x,y=f.dx+nav.width/2-editor.pinLeft,f.dy+nav.height/2-editor.pinTop
                overlap=overlap or x+f.hw>=0 and x-f.hw<=editor:GetWidth()
                    and y+f.fontSize>=0 and y-f.fontSize<=editor:GetHeight()
            end
            local edge=choosingLayers() and f.layerEdge or (results:IsShown() or journey:IsShown()) and f.resultEdge or math.huge
            local member=nav.group and nav.group:overlap(f.dx,f.dy,f.hw,f.fontSize*.5)
                or quests and quests:overlap(f.dx,f.dy,f.hw,f.fontSize*.5)
            local shifted=services.offset and services:overlap(f.dx,f.dy,f.hw,f.fontSize*.5)
                or transport.offset and transport:overlap(f.dx,f.dy,f.hw,f.fontSize*.5)
            f:SetShown(not overlap and not member and not shifted and edge>=bottom and not (f.nearInset and inset:IsShown()))
        end
    end
    -- Only recheck the visible label pool when the marker moves or changes.
    -- Walking with the map open must not require a redraw of the terrain.
    function nav:playerAt(x,y,r)
        local travelMoved=transport:avoidPlayer(x,y,r,services)
        local shifted=services.avoidPlayer and services:avoidPlayer(x,y,r,transport)
        local moved=nav.group and nav.group:layout(x,y,r)
        if not travelMoved and not shifted and not moved and markerX==x and markerY==y and radius==r then return end
        markerX,markerY,radius=x,y,r
        if gather then gather:player(x,y,r) end
        clipLabels()
    end
    function nav:selectFlight(x,y)
        if not IsControlKeyDown or not IsControlKeyDown() or (IsShiftKeyDown and IsShiftKeyDown()) then return end
        if pinAt(x,y) then return end
        local icon=transport:hit(x,y)
        if icon and icon.mixed then
            local trips={}
            if results:IsShown() and origin then
                trips.origin=origin
                for _,m in ipairs(matches) do
                    if m.plan then trips[m.plan.stops[#m.plan.stops].flight]=m.plan end
                end
            end
            open("connections",icon.stops,trips)
            query:SetFocus()
            return true
        end
        local p=icon and icon.stops[1]
        if not p or not p.flight then return end
        if results:IsShown() and origin and origin.flight~=p.flight then
            for _,m in ipairs(matches) do
                if m.plan and m.plan.stops[#m.plan.stops].flight==p.flight then
                    attempt(m)
                    return true
                end
            end
            self:search("fp "..origin.short.." to "..p.short)
        else
            clearTrip()
            self:search("fp "..p.short.." to ")
        end
        return true
    end
    -- Keep the destination, not the pooled font string, through mouse-up.
    function nav:zoomTarget(x,y)
        if self:reading() or plan or layersMenu.quiet then return end
        for i=1,labelCount do
            local f=labels[i]
            if f.destination and f:IsShown() and math.abs(x-f.dx)<=f.hw-5
                and math.abs(y-f.dy)<=f.fontSize*.5+3 then return f.destination end
        end
        return glow:target(),true
    end
    function nav:click(x,y)
        local savedPin=pinAt(x,y)
        if savedPin then edit(savedPin,true);return true end
        if quests and quests:click(x,y) then return true end
        local icon=transport:hit(x,y)
        if icon then
            local s=icon.stops[1]
            if icon.mixed then
                open("connections",icon.stops)
                query:SetFocus()
            elseif s.entrance then attempt(entrances:result(s))
            elseif #icon.stops>1 then self:search(s.kind.." from "..s.name)
            else
                local dest=transport:visit(s)
                if dest then self:drop(dest.r,dest.x,dest.y,dest.name,true)
                else self:drop(s.r,s.x,s.y,s.label,true) end
            end
            return true
        end
        local p,group=services:hit(x,y)
        if p then
            if #group>1 then
                open("nearby",group)
                query:SetFocus()
            else self:drop(p.r,p.x,p.y,p.name,true) end
            return true
        end
    end
    local function occupied(x,y,r)
        if services:overlap(x,y,r,r) or transport:overlap(x,y,r,r)
            or quests and quests:overlap(x,y,r,r) or nav.group and nav.group:overlap(x,y,r,r) then return true end
        for _,p in ipairs(hits) do
            if math.abs(p.x-x)<12+r and y>p.y-27-r and y<p.y+4+r then return true end
        end
        for i=1,labelCount do
            local f=labels[i]
            if f:IsShown() and math.abs(x-f.dx)<r+f.hw and math.abs(y-f.dy)<r+f.fontSize*.5 then return true end
        end
    end
    function nav:draw(layers,cx,cy,scale,W,H,full)
        glow:camera(layers,cx,cy,scale,W,H)
        local showPins=actions.setting("showPins",true)
        if sketch then sketch:camera(layers,cx,cy,scale,W,H,layersMenu.quiet,nav.floors and nav.floors.active,showPins) end
        if layersMenu.quiet or nav:reading() or plan or (sketch and sketch.active) then glow:clear() end
        nav.width,nav.height=W,H
        book:load()
        if people then
            people:configure(layersMenu.quiet or (sketch and sketch.active) or (nav.floors and nav.floors.active))
            if onlineRevision and onlineRevision~=people.revision and mode=="search" and results:IsShown() then
                search(matches[focus] and matches[focus].people)
            end
        end
        compact,short=W<app.footerReadoutWidth,H<355
        local show=actions.setting("coordinates",true)
        status:SetShown(show and not compact)
        you:SetShown(show and not compact)
        inset:SetShown(show and compact and not (help and help.panel:IsShown()) and not (sketch and sketch.active) and not (short and (results:IsShown() or editor:IsShown() or plan or choosingLayers())))
        local left=full and 12 or 62
        if layersMenu.layout then layersMenu:layout(W-left,H) end
        local panelWidth=math.min(464,math.max(332,W-left-14))
        if panelWidth~=resultWidth then
            resultWidth=panelWidth
            results:SetWidth(resultWidth)
            narrowHeading=nil
            for _,row in ipairs(rows) do row:SetWidth(resultWidth-16) end
        end
        if nav.barLeft~=left then
            bar:ClearAllPoints()
            bar:SetPoint("LEFT",header,"LEFT",left,3)
            nav.barLeft=left
        end
        nav:updateFlight(full,W)
        local right=(full and 76 or 14)+flightWidth
        if nav.destinationRight~=right then
            destination:ClearAllPoints()
            destination:SetPoint("RIGHT",header,"RIGHT",-right,3)
            nav.destinationRight=right
        end
        local available=W-left-bar:GetWidth()-right-6
        if layersMenu.shortcuts then
            local reserve=tracker.pin and math.min(available,220) or 0
            local space=nav.floors and nav.floors.active and 0 or math.max(0,available-reserve)
            available=available-layersMenu:shortcuts(space)
        end
        available=math.min(360,available)
        if room~=available then
            room=available
            destination:SetWidth(math.max(1,room))
            -- The centre of this strip is 16px from its top. Keep both
            -- lines above the lower gold rail on compact windows.
            local stacked=room>=minPin and room<225
            direction:ClearAllPoints()
            title:ClearAllPoints()
            direction:SetPoint("RIGHT",destination,"RIGHT",0,stacked and -7 or 0)
            title:SetPoint("LEFT",destination,"LEFT",0,stacked and 7 or 0)
            if stacked then title:SetPoint("RIGHT",destination,"RIGHT",0,7)
            else title:SetPoint("RIGHT",direction,"LEFT",-10,0) end
            title:SetShown(room>=minPin)
        end
        destination:SetShown(tracker.pin~=nil and room>=72)
        showTarget(actions.player)
        visible=math.min(5,math.max(1,math.floor((H-42)/28)))
        if nav.floors and nav.floors.active then
            if gather then gather:draw(layers,cx,cy,scale,W,H,0,true) end
            if explorer then explorer:draw(layers,cx,cy,scale,W,H,true) end
            if nav.group then nav.group:clear() end
            if quests then quests:clear() end
            nav.floors:resize(W,H)
            status:Hide()
            you:Hide()
            inset:Hide()
            return
        end
        if explorer then explorer:draw(layers,cx,cy,scale,W,H,layersMenu.quiet or (sketch and sketch.active)) end
        if results:IsShown() then move(0) end
        local used,n=0,0
        local function screen(data,u,v)
            for _,part in ipairs(layers) do
                if part.data==data then
                    local x,y=actions.image(part,u,v)
                    return (x-cx)*scale,(y-cy)*scale,scale*part.width/(data.size*1600/3)
                end
            end
        end
        if editor:IsShown() and selected then
            local r=book.byID[selected.map]
            local x,y=screen(r.data,book:point(selected.map,selected.x,selected.y))
            placeEditor((x or 0)+W/2,(y or 0)+H/2,W,H)
        end
        local function mark(p,draft)
            local r=book.byID[p.map]
            if not r then return end
            local u,v=book:point(p.map,p.x,p.y)
            local x,y=screen(r.data,u,v)
            if not x or math.abs(x)>W/2 or y< -H/2 or y>H/2+28 then return end
            used=used+1
            local icon=markers[used]
            if not icon then
                icon=view:CreateTexture(nil,"OVERLAY",nil,2)
                markers[used]=icon
            end
            local kind=draft or p==tracker.pin
            S.waypoint(icon,kind)
            S.pinBadge(view,icon,p.color,0,3,2)
            icon:ClearAllPoints()
            icon:SetPoint("BOTTOM",view,"CENTER",x,-y)
            icon:Show()
            hits[used]={p=p,x=x,y=y,draft=draft}
        end
        hits={}
        if not layersMenu.quiet and showPins then
            for _,p in ipairs(pins()) do if p~=tracker.pin then mark(p) end end
        elseif sketch and sketch.pin and sketch.pin~=tracker.pin then
            mark(sketch.pin,true)
        end
        if tracker.pin then mark(tracker.pin) end
        if temporary() and selected~=tracker.pin then mark(selected,true) end
        for i=used+1,#markers do
            markers[i]:Hide()
            S.pinBadge(view,markers[i],nil)
        end
        local size=actions.setting("poiSize","normal")
        local extra=size=="small" and -4 or size=="large" and 6 or 0
        services:draw(layers,cx,cy,scale,W,H,hits,extra,layersMenu.quiet)
        transport:draw(layers,cx,cy,scale,W,H,hits,services,plan,extra,layersMenu.quiet,
            plan and left-W/2,plan and journey:GetWidth(),plan and journey:GetHeight()+6-H/2)
        if nav.group then nav.group:camera(layers,cx,cy,scale,W,H,hits,layersMenu.quiet) end
        if quests then
            if sketch and sketch.active then quests:clear()
            else quests:camera(layers,cx,cy,scale,W,H,hits,layersMenu.quiet,services,transport,nav.group,extra) end
        end
        -- drawPlayer runs after this pass. Project this camera's arrow so
        -- counts near it can move before the final label clipping check.
        local peopleX,peopleY,peopleRadius
        if people and people.active and actions.player.data and actions.setting("showPlayer",true) then
            local player=actions.player
            peopleX,peopleY=screen(player.data,player.u,player.v)
            peopleRadius=(actions.setting("arrowSize",40) or 40)*.5+2
        end
        local function label(name,x,y,size,color,region,destination)
            local f=labels[n+1]
            if not f then
                f=S.text(view,size,color,"CENTER","OUTLINE")
                labels[n+1]=f
            end
            if f.fontSize~=size then
                local face=f:GetFont()
                if type(face)=="string" then f:SetFont(face,size,"OUTLINE") end
                f.fontSize=size
            end
            f:SetText(name)
            local hw=f:GetStringWidth()/2+8
            if region then
                if peopleX and math.abs(x-peopleX)<hw+peopleRadius and math.abs(y-peopleY)<peopleRadius+10 then return end
                for _,hit in ipairs(hits) do
                    if math.abs(x-hit.x)<hw+12 and y>=hit.y-37 and y<=hit.y+14 then return end
                end
                if services:overlap(x,y,hw,10) or transport:overlap(x,y,hw,10) then return end
            elseif services:overlap(x,y,hw,size*.5) or transport:overlap(x,y,hw,size*.5) then
                y=y-23
                if services:overlap(x,y,hw,size*.5) or transport:overlap(x,y,hw,size*.5) then return end
            end
            if math.abs(x)+hw>W/2 or math.abs(y)+size>H/2 then return end
            if plan and transport:onPath(x,y,hw,size*.5) then return end
            for i=1,n do
                local a=labels[i]
                if math.abs(x-a.dx)<hw+a.hw and math.abs(y-a.dy)<size+10 then return end
            end
            f.dx,f.dy,f.hw=x,y,hw
            f.destination=destination or false
            f.zoneBadge=region or false
            f.resultEdge=x-hw<left+resultWidth+2-W/2 and x+hw>left-W/2 and y-size+H/2 or math.huge
            f.layerEdge=layersMenu and x-hw<left+layersMenu.popup:GetWidth()-W/2 and x+hw>left-W/2 and y-size+H/2 or math.huge
            f.nearInset=x-hw<396-W/2 and y+size>H/2-65
            f:SetTextColor(unpack(color))
            f:ClearAllPoints()
            f:SetPoint("CENTER",view,"CENTER",x,-y)
            f:Show()
            n=n+1
            return true
        end
        if not layersMenu.quiet and actions.setting("labels",true) then
            if area and not plan then
                local x,y,z=screen(area.data,area.u,area.v)
                -- A 480×300 window opens a landmark at about .196 px/yard.
                -- Keep this one result legible before the other town labels appear.
                if x and z>=.12 then label(area.name,x,y-(area.kind=="Area" and 35 or 29),14,S.gold,nil,area) end
            end
            for _,part in ipairs(layers) do
                local d=part.data
                if not plan and (d==app.atlas.east or d==app.atlas.west) and scale<2400 then
                    local x=(part.x+part.width*.5-cx)*scale
                    local y=(part.y+part.width*d.aspect*.5-cy)*scale
                    label(d==app.atlas.east and "Eastern Kingdoms" or "Kalimdor",x,y,W<720 and 15 or 21,S.gold,nil,d==app.atlas.east and "ek" or "kalimdor")
                end
            end
            for _,p in ipairs(book.places) do
                local x,y,z=screen(p.data,p.u,p.v)
                if x then
                    if p.kind=="District" and z<4.5 then label(p.name,x,y,15,S.gold,nil,p)
                    elseif p.kind=="City" and z>=.066 and z<.78 and not (layers[3] and p.region and p.region.id==1455) then label(p.name,x,y,17,S.gold,nil,p)
                    elseif p.kind=="Zone" and z>=.094 and z<.24 then label(p.name,x,y,15,S.paper,nil,p.region)
                    elseif p.kind=="Landmark" and p~=area and z>=.24 then label(p.name,x,y-29,14,S.paper,nil,p) end
                end
            end
        end
        if people and people.active then people:draw(screen,label) end
        labelCount=n
        clipLabels()
        for i=n+1,#labels do labels[i]:Hide() end
        if gather then
            gather:draw(layers,cx,cy,scale,W,H,extra,layersMenu.quiet or plan or sketch and sketch.active,occupied)
            gather:player(markerX,markerY,radius)
        end
    end
    return nav
end
