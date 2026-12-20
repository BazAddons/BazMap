-- Interior charts have their own camera. Never project surface pins onto them.
local _,app=...
if not app.floorData then return end
local S=app.ink
local min,max=math.min,math.max
local strip=46
local function capacity(height)
    return min(10,max(1,math.floor((height-70)/20)))
end
local function limit(value,span)
    local edge=max(0,span*.5)
    return min(edge,max(-edge,value))
end
local function startPage(p,pages)
    for i,page in ipairs(pages) do
        if page.wing==p.name or p.instance==189 and p.name=="Scarlet Monastery - "..page.name then return i end
    end
    return 1
end
-- Forever LFG IDs from OpenMap Map/Dungeons.lua (see OpenMap-LICENSE.txt).
-- The same finder ID may mean something else on a different instance map.
local wings={
    [229]={[31]="Lower Blackrock Spire",[43]="Upper Blackrock Spire"},
    [429]={[33]="Dire Maul - East",[35]="Dire Maul - West",[37]="Dire Maul - North"},
}
local function safe(v)
    if not (issecretvalue and issecretvalue(v)) then return v end
end
local function area(getter)
    if not getter then return end
    local ok,value=pcall(getter)
    if ok then return safe(value) end
end
-- Forever micro map names and IDs from OpenMap Data/Forever/Caves.lua
-- (see OpenMap-LICENSE.txt). Each entry is a site, surface zone, pages,
-- and optionally an estimated opening in world yards (north, west).
-- See tools/cave_openings.py. Multiple cuts, pits and dungeon approaches
-- get charts only. Never substitute the centre of a chart for a doorway.
local sites={
    {"Burning Blade Coven",1411,{2},-166.7,-4362.5},
    {"Tiragarde Keep",1411,{3,4}},
    {"Skull Rock",1411,{5},1472.5,-4865.8},
    {"Dustwind Cave",1411,{6}},
    {"Palemane Rock",1412,{8},-2395.8,300.0},
    {"The Venture Co. Mine",1412,{9}},
    {"Wailing Caverns",1413,{11}},
    {"Uldaman",1418,{16}},
    {"Scarlet Monastery Entrance",1420,{19}},
    {"Night Web's Hollow",1420,{466},2047.5,1832.5},
    {"Coldridge Pass",1426,{28}},
    {"The Grizzled Den",1426,{29}},
    {"Gol'Bolar Quarry",1426,{31},-5725.0,-1683.3},
    {"Frostmane Hovel",1426,{428},-6508.3,479.2},
    {"Blackrock Mountain",1428,{33,34,35}},
    {"Fargodeep Mine",1429,{38,39},-9825.0,187.5},
    {"Jasperlode Mine",1429,{40},-9166.7,-600.0},
    {"Echo Ridge Mine",1429,{426},-8666.7,-125.0},
    {"The Master's Cellar",1430,{43,44,45}},
    {"Gold Coast Quarry",1436,{53},-10454.2,1933.3},
    {"Jangolode Mine",1436,{54},-9966.7,1454.2},
    {"The Deadmines",1436,{55}},
    {"Shadowthread Cave",1438,{58},10769.6,923.2},
    {"Fel Rock",1438,{59},10054.2,1033.3},
    {"Ban'ethil Barrow Den",1438,{60,61},9858.3,1566.7},
    {"Maraudon",1443,{67,68}},
    {"The Noxious Lair",1446,{72}},
    {"The Gaping Chasm",1446,{73}},
    {"The Slithering Scar",1449,{79}},
    {"Twilight's Run",1451,{82},-6300.0,125.0},
}
local function compact(s) return (s:lower():gsub("[%s%p]","")) end
local caveByID={}
for _,site in ipairs(sites) do
    site.name,site.key,site.cavePages=site[1],compact(site[1]),{}
    for i,id in ipairs(site[3]) do
        site.cavePages[i]={mapID=id,name="Chart "..i}
        caveByID[id]={direct=true,name=site.name,cavePages=site.cavePages,page=i}
    end
end
-- A matching name or overlapping surface rectangle is ambiguous. Only
-- accept the actual micro map selected by the client for this character.
local function playerMap()
    local id=safe(C_Map.GetBestMapForUnit("player"))
    if type(id)=="number" and id>0 then return id end
end
function app.CurrentCave()
    if not (IsInInstance and C_Map.GetMapArtLayers and C_Map.GetMapArtLayerTextures) then return end
    local ok,inside=pcall(IsInInstance)
    if not ok or safe(inside)~=false then return end
    local id=area(playerMap)
    return caveByID[id]
end
local function cavePosition(id)
    local pos=safe(C_Map.GetPlayerMapPosition(id,"player"))
    if not pos then return end
    local x,y=pos:GetXY()
    x,y=safe(x),safe(y)
    if type(x)=="number" and type(y)=="number" and x>=0 and y>=0 and x<=1 and y<=1 and x+y>0 then
        return x,y
    end
end
function app.SearchCaves(request,matches,book)
    local tail=request:match("^caves?%s+(.+)$")
    local all=request=="caves" or request=="cave"
    local q=compact(tail or request)
    if tail and q=="" then return "Try caves Elwynn" end
    if not (tail or all) and (#q<4 or q:find("%d")) then return end
    for _,p in ipairs(sites) do
        local r=book.byID[p[2]]
        local at=p.key:find(q,1,true)
        if all or at or tail and r and compact(r.name):find(q,1,true) then
            local m={name=p.name,cave=p,note="Interior",zone=r and r.name,
                rank=(q==p.key and 0 or at==1 and 1 or 2)+.09}
            if r and p[4] then
                local x,y=(p[5]-r.w)/r.dw,(p[4]-r.n)/r.dn
                if x>=0 and x<=1 and y>=0 and y<=1 and app.onTerrain(r.data,book:point(r.id,x,y)) then
                    m.coordinate,m.x,m.y,m.reported=r,x,y,true
                    m.note,m.label="~Entrance",p.name.." entrance"
                end
            end
            matches[#matches+1]=m
        end
    end
    if all or tail then return #matches>0 and "Caves and interiors" or "No matching interiors" end
end
function app.CaveTooltip(row,m)
    GameTooltip:SetOwner(row,"ANCHOR_RIGHT")
    GameTooltip:SetText(m.name)
    if m.coordinate then
        GameTooltip:AddLine(string.format("%s   ~%.2f, %.2f",m.zone,m.x*100,m.y*100),1,.82,0,true)
        GameTooltip:AddLine("Click to review an estimated entrance pin.",1,1,1,true)
        GameTooltip:AddLine("Shift-click or choose Map to see inside.",1,1,1,true)
    else
        if m.zone then GameTooltip:AddLine(m.zone,1,.82,0,true) end
        GameTooltip:AddLine("Click to view the interior map.",1,1,1,true)
    end
    GameTooltip:Show()
end
-- Forever UI map IDs checked against OpenMap's Data/Forever/Battlegrounds.lua.
-- Only use the client's own art, fetched on selection. Never change the
-- active Blizzard map or project outdoor units onto a battleground.
local grounds={
    {mapID=1459,english="Alterac Valley",short="av"},
    {mapID=1461,english="Arathi Basin",short="ab"},
    {mapID=2524,english="Darkspear Islands",short="dsi"},
    {mapID=1460,english="Warsong Gulch",short="wsg"},
}
local function nameGround(p)
    local info=safe(C_Map.GetMapInfo(p.mapID))
    return info and safe(info.name)
end
function app.SearchGrounds(request,matches)
    local explicit=request=="bg" or request=="bgs" or request=="battleground" or request=="battlegrounds"
    local tail=request:match("^bg%s+(.+)$")
    local q=explicit and "" or tail or request
    if not explicit and (#q<2 or q:find("[%d/#]")) then return tail and "Try AV, AB, DSI or WSG" end
    for i,p in ipairs(grounds) do
        if not p.name then
            local ok,name=pcall(nameGround,p)
            p.name=ok and type(name)=="string" and name~="" and name or p.english
            p.localKey,p.key,p.page=p.name:lower(),p.english:lower(),i
        end
        local exact=q==p.short or q==p.localKey or q==p.key
        if explicit or exact or #q>=3 and (p.localKey:find(q,1,true) or p.key:find(q,1,true)) then
            matches[#matches+1]={name=p.name,ground=p,note="Battleground",rank=exact and 0 or 2}
        end
    end
    if explicit or tail then return #matches>0 and "Battleground previews" or "Try AV, AB, DSI or WSG" end
end
local function dimension(value)
    local n=safe(value)
    if type(n)=="number" and n>0 and n<=16384 and n%1==0 then return n end
end
local function groundArt(id)
    local layers=safe(C_Map.GetMapArtLayers(id))
    local layer=layers and safe(layers[1])
    if not layer then return end
    local width,height=dimension(layer.layerWidth),dimension(layer.layerHeight)
    local tw,th=dimension(layer.tileWidth),dimension(layer.tileHeight)
    if not (width and height and tw and th) then return end
    local across=math.ceil(width/tw)
    local count=across*math.ceil(height/th)
    if count>64 then return end
    local files=safe(C_Map.GetMapArtLayerTextures(id,1))
    if not files or #files~=count then return end
    for i=1,count do
        local file=safe(files[i])
        if type(file)~="number" or not (file>0 and file%1==0) then return end
    end
    return files,width,height,tw,th,across
end
local function current()
    if safe(IsInInstance())~=true then return end
    local name,kind,_,_,_,_,_,id,_,finder=GetInstanceInfo()
    id,kind,name,finder=safe(id),safe(kind),safe(name),safe(finder)
    if kind~="party" and kind~="raid" or type(id)~="number" then return end
    local pages=app.floorData[id]
    if not pages then return end
    local plan={instance=id,direct=true,name=type(name)=="string" and name~="" and name or "Instance "..id}
    if #pages==1 then plan.page=1;return plan end
    local wing=wings[id] and wings[id][finder]
    local sub,minimap=area(GetSubZoneText),area(GetMinimapZoneText)
    local function matches(s)
        return s and (s==sub or s==minimap or s==name)
    end
    -- Exact room names take precedence within the known wing. A wing
    -- spanning several floors is only a starting point for the chooser.
    local choices,room,conflict=0
    for i,page in ipairs(pages) do
        if not wing or wing==page.wing then
            if matches(page.name) or id==189 and matches("Scarlet Monastery - "..page.name) then
                if room then conflict=true end
                room=i
            end
            if wing or matches(page.wing) then
                plan.page=plan.page or i
                choices=choices+1
            end
        end
    end
    if room and not conflict then plan.page=room
    else plan.choose=choices~=1 end
    return plan
end
function app.CurrentPlan()
    if not IsInInstance or not GetInstanceInfo then return end
    local ok,plan=pcall(current)
    if ok then return plan end
end
local function makeTile(canvas)
    local t=canvas:CreateTexture(nil,"ARTWORK")
    if t.SetSnapToPixelGrid then t:SetSnapToPixelGrid(false) end
    if t.SetTexelSnappingBias then t:SetTexelSnappingBias(0) end
    return t
end
-- The index borrows one extra set of client tiles while a row is hovered.
-- Wait out quick pointer sweeps and keep the main canvas completely still.
local function newPreview(panel)
    local card,tiles,title,skull=nil,{}
    local pending,boss,delay,loaded
    local width
    local function release()
        panel:SetScript("OnUpdate",nil)
        pending,boss=nil,nil
        if loaded then
            card:Hide()
            for _,tile in ipairs(tiles) do tile:SetTexture(nil) end
            loaded=nil
        end
    end
    local function render(_,dt)
        delay=delay-dt
        if delay>0 then return end
        panel:SetScript("OnUpdate",nil)
        if not card then
            card=CreateFrame("Frame",nil,panel,"InsetFrameTemplate")
            card:SetPoint("TOPRIGHT",panel,"TOPLEFT",-5,0)
            S.backing(card)
            title=S.text(card,12,S.gold,"CENTER")
            title:SetPoint("TOPLEFT",6,-6)
            title:SetPoint("TOPRIGHT",-6,-6)
            skull=card:CreateTexture(nil,"OVERLAY")
            skull:SetTexture("Interface\\TargetingFrame\\UI-RaidTargetingIcon_8")
            skull:SetSize(16,16)
            for i=1,12 do
                local t=makeTile(card)
                t:SetTexCoord(0,i%4==0 and 234/256 or 1,0,i>8 and 156/256 or 1)
                tiles[i]=t
            end
        end
        local height=width*668/1002
        card:SetSize(width+12,height+30)
        title:SetText(boss and ("Floor "..boss.floor.."  ·  Approx.") or pending.name or pending.wing or "Floor preview")
        if title:GetStringWidth()>width then title:SetText(boss and "Approx." or "Floor preview") end
        local changed=loaded~=pending
        loaded=pending
        for i,t in ipairs(tiles) do
            if changed and t:SetTexture(pending.tiles[i])==false then release();return end
            local x,y=(i-1)%4*256,math.floor((i-1)/4)*256
            t:ClearAllPoints()
            t:SetPoint("TOPLEFT",card,"TOPLEFT",6+x*width/1002,-24-y*height/668)
            t:SetSize(min(256,1002-x)*width/1002,min(256,668-y)*height/668)
        end
        skull:SetShown(boss~=nil)
        if boss then
            skull:ClearAllPoints()
            skull:SetPoint("CENTER",card,"TOPLEFT",6+width*boss.x,-24-height*boss.y)
        end
        card:Show()
    end
    local function request(page,target,w,h)
        width=min(300,w-307,(h-34)*1.5)
        if not page or not page.tiles or width<120 then release();return end
        if card then card:Hide() end
        pending,boss,delay=page,target,.12
        panel:SetScript("OnUpdate",render)
    end
    return request,release
end
-- Keep a single list for every instance. Creating it on demand avoids
-- building rows or boss markers when someone only wants the floor art.
local function newIndex(root,state,show)
    local panel=CreateFrame("Frame",nil,root,"InsetFrameTemplate")
    panel:SetPoint("TOPRIGHT",-5,-strip)
    panel:SetFrameLevel(root:GetFrameLevel()+5)
    panel:EnableMouse(true)
    panel:EnableMouseWheel(true)
    S.backing(panel)
    panel:Hide()
    local rows,first,visible,items,bosses={},1
    local preview,release=newPreview(panel)
    local hovered
    local function leave()
        hovered=nil
        release()
    end
    local function enter(i)
        if i>visible then leave();return end
        hovered=i
        local k=first+i-1
        local boss=bosses and items[k] or nil
        preview(state.pages[boss and boss.floor or k],boss,state.width,state.height)
    end
    panel:SetScript("OnHide",leave)
    local faces,targets,older,newer
    local range=S.text(panel,12,S.gold,"CENTER")
    range:SetPoint("BOTTOM",0,13)
    local function page(delta)
        local total=#items
        first=min(max(1,total-visible+1),max(1,first+delta))
        range:SetText(first.."–"..min(first+visible-1,total).." / "..total)
        older:SetEnabled(first>1)
        newer:SetEnabled(first+visible<=total)
        for i,b in ipairs(rows) do
            local k=first+i-1
            local entry=i<=visible and items[k]
            b:SetShown(not not entry)
            if entry then
                local floor=bosses and entry.floor or k
                local title=entry.name or entry.wing or "Floor "..floor
                b.label:SetText(title)
                b.number:SetText((bosses and "~ " or "")..floor)
                local selected=bosses and entry==state.boss or not bosses and not state.prompt and k==state.index
                b.glow:SetShown(selected)
                b.label:SetTextColor(unpack(selected and S.gold or S.paper))
            end
        end
        if hovered then enter(hovered) end
    end
    local function tab(useBosses)
        bosses=useBosses and state.bosses~=nil
        items=bosses and state.bosses or state.pages
        local bg=state.pages==grounds
        faces:SetText(bg and "Battlegrounds" or "Floors")
        faces:SetWidth(bg and 264 or 94)
        targets:SetShown(not bg)
        faces:SetEnabled(bosses)
        targets:SetEnabled(not bosses and state.bosses~=nil)
        visible=min(state.capacity,#items)
        panel:SetSize(280,68+visible*20)
        first=state.index
        if bosses then
            first=1
            for k,p in ipairs(items) do
                if p==state.boss or not state.boss and p.floor>=state.index then first=k;break end
            end
        end
        page(0)
    end
    faces=S.button(panel,"Floors",94,22,function() tab(false) end)
    faces:SetPoint("TOPLEFT",8,-8)
    targets=S.button(panel,"Bosses (approx.)",168,22,function() tab(true) end)
    targets:SetPoint("TOPRIGHT",-8,-8)
    older=S.button(panel,"Prev",72,21,function() page(-visible) end)
    older:SetPoint("BOTTOMLEFT",8,8)
    newer=S.button(panel,"Next",72,21,function() page(visible) end)
    newer:SetPoint("BOTTOMRIGHT",-8,8)
    for i=1,10 do
        local b=CreateFrame("Button",nil,panel)
        b:SetPoint("TOPLEFT",8,-32-(i-1)*20)
        b:SetSize(264,20)
        b:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight","ADD")
        b.glow=b:CreateTexture(nil,"BACKGROUND")
        b.glow:SetAllPoints()
        b.glow:SetColorTexture(.44,.26,.09,.63)
        b.number=S.text(b,12,S.gold,"RIGHT")
        b.number:SetPoint("RIGHT",-6,0)
        b.label=S.text(b,13,S.paper)
        b.label:SetPoint("LEFT",6,0)
        b.label:SetWidth(218)
        b:SetScript("OnEnter",function() enter(i) end)
        b:SetScript("OnLeave",leave)
        b:SetScript("OnClick",function()
            local k=first+i-1
            local boss=bosses and items[k] or nil
            show(boss and boss.floor or k,boss)
        end)
        rows[i]=b
    end
    panel:SetScript("OnMouseWheel",function(_,d) page(-d) end)
    function panel:toggle()
        if self:IsShown() then self:Hide();return end
        tab(state.boss or #state.pages==1)
        self:Show()
    end
    return panel
end
function app.NewFloors(view,actions,back)
    local state={tiles={}}
    local root,canvas,heading,caption,indexButton,prev,nextPage,fit,missing,marker
    local w,h,cx,cy,zoom,dx,dy
    local cameras
    local artW,artH,tileW,tileH,columns,count
    local arrow,shade,dot,px,py,rotation,size
    local timer,lastPage,away,captionMode
    local reflow,panned
    local function tracking()
        return px and zoom>1 and not panned and actions.setting("followPlayer",true)
    end
    local function hideUnit()
        if px then arrow:Hide();shade:Hide();dot:Hide() end
        px,py=nil,nil
    end
    local function placeUnit()
        if not px then return end
        local scale=min(w/artW,h/artH)*zoom
        local icon=rotation and arrow or dot
        icon:ClearAllPoints()
        icon:SetPoint("CENTER",canvas,"CENTER",cx+(px-.5)*artW*scale,-cy+(.5-py)*artH*scale)
    end
    local function updateUnit(id)
        if not actions.setting("showPlayer",true) then hideUnit();return "Interior" end
        local ok,x,y=pcall(cavePosition,id)
        if not ok or not x then hideUnit();return "Position unavailable" end
        local angle=area(GetPlayerFacing)
        if type(angle)~="number" or angle~=angle or math.abs(angle)>math.pi*2 then angle=nil end
        local width=actions.setting("arrowSize",40)
        if not arrow then
            shade=canvas:CreateTexture(nil,"OVERLAY",nil,3)
            arrow=canvas:CreateTexture(nil,"OVERLAY",nil,4)
            dot=canvas:CreateTexture(nil,"OVERLAY",nil,4)
            state.arrow,state.dot=arrow,dot
            shade:SetTexture("Interface\\Minimap\\MinimapArrow")
            shade:SetVertexColor(.03,.018,.01,.85)
            shade:SetPoint("CENTER",arrow,"CENTER",0,-1)
            arrow:SetTexture("Interface\\Minimap\\MinimapArrow")
            dot:SetTexture("Interface\\WorldMap\\WorldMapPartyIcon")
        end
        if size~=width then
            size=width
            arrow:SetSize(size,size)
            shade:SetSize(size+5,size+5)
            dot:SetSize(size*.45,size*.45)
        end
        if not px or (angle==nil)~=(rotation==nil) then
            arrow:SetShown(angle~=nil)
            shade:SetShown(angle~=nil)
            dot:SetShown(angle==nil)
            px=nil
        end
        if angle and angle~=rotation then arrow:SetRotation(angle);shade:SetRotation(angle) end
        rotation=angle
        if x~=px or y~=py then
            px,py=x,y
            if tracking() then reflow() else placeUnit() end
        end
        return "Your position"
    end
    reflow=function()
        state.zoom=zoom
        local scale=min(w/artW,h/artH)*zoom
        if tracking() then cx,cy=(.5-px)*artW*scale,(.5-py)*artH*scale end
        cx,cy=limit(cx,artW*scale-w),limit(cy,artH*scale-h)
        local left,top=(w-artW*scale)*.5+cx,(h-artH*scale)*.5+cy
        for i=1,count do
            local t=state.tiles[i]
            local x,y=(i-1)%columns*tileW,math.floor((i-1)/columns)*tileH
            t:ClearAllPoints()
            t:SetPoint("TOPLEFT",canvas,"TOPLEFT",left+x*scale,-top-y*scale)
            t:SetSize(min(tileW,artW-x)*scale,min(tileH,artH-y)*scale)
        end
        if state.boss then
            if not marker then
                marker=canvas:CreateTexture(nil,"OVERLAY")
                marker:SetTexture("Interface\\TargetingFrame\\UI-RaidTargetingIcon_8")
                marker:SetSize(24,24)
            end
            marker:ClearAllPoints()
            marker:SetPoint("CENTER",canvas,"TOPLEFT",left+state.boss.x*artW*scale,-top-state.boss.y*artH*scale)
            marker:Show()
        elseif marker then marker:Hide() end
        placeUnit()
        fit:SetEnabled(count>0 and (zoom>1 or state.boss~=nil))
    end
    local function reset()
        panned=false
        zoom,cx,cy,dx,dy=1,0,0,nil,nil
        reflow()
    end
    function state:resize(width,height)
        if not self.active then return end
        local oldScale=w and min(w/artW,h/artH)
        w,h=max(1,width),max(1,height-strip)
        if self.menu and (self.width~=w or self.height~=h) then self.menu:Hide() end
        self.width,self.height,self.capacity=w,h,capacity(h)
        if oldScale then
            local ratio=min(w/artW,h/artH)/oldScale
            cx,cy=cx*ratio,cy*ratio
        end
        reflow()
    end
    local function setArt(page)
        local files=page.tiles
        artW,artH,tileW,tileH,columns=1002,668,256,256,4
        if page.mapID and C_Map.GetMapArtLayers and C_Map.GetMapArtLayerTextures then
            local ok,data,width,height,tw,th,across=pcall(groundArt,page.mapID)
            if ok and data then files,artW,artH,tileW,tileH,columns=data,width,height,tw,th,across end
        end
        count=files and #files or 0
        local ok=count>0
        for i=1,count do
            local t=state.tiles[i]
            if not t then
                t=makeTile(canvas)
                state.tiles[i]=t
            end
            local x,y=(i-1)%columns*tileW,math.floor((i-1)/columns)*tileH
            t:SetTexCoord(0,min(1,(artW-x)/tileW),0,min(1,(artH-y)/tileH))
            if t:SetTexture(files[i])==false then ok=false end
        end
        if not ok then count=0 end
        for i=count+1,#state.tiles do state.tiles[i]:SetTexture(nil) end
        missing:SetShown(not ok)
        canvas:SetShown(ok)
    end
    local function show(i,boss)
        local pages=state.pages
        if not pages or not pages[i] then return end
        local page=pages[i]
        -- Keep a floor's center in art units so it survives a window resize
        -- while another floor is open. Live cave tracking owns its camera.
        local old=state.index
        if cameras and old and count>0 then
            local scale=min(w/artW,h/artH)*zoom
            cameras[old]=zoom>1 and {zoom,cx/scale,cy/scale} or nil
        end
        hideUnit()
        captionMode=nil
        timer=.1
        if state.menu then state.menu:Hide() end
        state.index,state.boss=i,boss
        heading:SetText(pages==grounds and page.name or boss and boss.name or page.wing or state.name)
        local label=pages==grounds and "Static battleground" or page.mapID and "Static interior" or boss and "Approx." or "Static map"
        if #pages>1 then label=label.."  "..i.."/"..#pages end
        local location=not page.mapID and (page.name or boss and (page.wing or state.name))
        caption:SetText(label..(location and "  ·  "..location or ""))
        indexButton:SetEnabled(#pages>1 or state.bosses~=nil)
        prev:SetEnabled(i>1)
        nextPage:SetEnabled(i<#pages)
        setArt(page)
        local saved=cameras and cameras[i]
        if saved and not boss and count>0 then
            local scale=min(w/artW,h/artH)*saved[1]
            zoom,cx,cy,dx,dy=saved[1],saved[2]*scale,saved[3]*scale,nil,nil
            reflow()
        else reset() end
    end
    -- Only direct cave views sample the player. Follow page transitions
    -- unless the reader selected a different page to look ahead.
    function state:tick(dt)
        if not self.live then return end
        timer=timer+dt
        if timer<.1 then return end
        timer=0
        local id=area(playerMap)
        local plan=caveByID[id]
        local mode
        if not plan or plan.cavePages~=self.pages then
            hideUnit()
            mode="Position unavailable"
            -- A loading frame can momentarily report the surface.
            if id and id==away then back();return end
            away=id
        else
            away=nil
            if lastPage==self.index and plan.page~=lastPage then show(plan.page) end
            lastPage=plan.page
            if plan.page~=self.index then
                hideUnit()
                mode=plan.page
            elseif count>0 then mode=updateUnit(id)
            else mode="Interior" end
        end
        if mode~=captionMode then
            captionMode=mode
            if type(mode)=="number" then
                caption:SetText("Viewing chart "..self.index.."  ·  You are on "..mode)
            else
                caption:SetText(mode..(#self.pages>1 and "  "..self.index.."/"..#self.pages or ""))
            end
        end
    end
    local function move()
        if not dx then return end
        if not IsMouseButtonDown("LeftButton") then dx=nil;return end
        local x,y=actions.cursor()
        if x~=dx or y~=dy then
            panned=true
            cx,cy=cx+x-dx,cy+y-dy
            dx,dy=x,y
            reflow()
        end
    end
    local function wheel(_,delta)
        if state.menu then state.menu:Hide() end
        local z=min(6,max(1,zoom*1.25^delta))
        if z==zoom then return end
        local x,y=actions.cursor()
        y=y-strip*.5
        cx,cy=x+(cx-x)*z/zoom,y+(cy-y)*z/zoom
        zoom=z
        if zoom==1 then panned=false end
        reflow()
    end
    local function toggleIndex()
        if not state.menu then
            state.menu=newIndex(root,state,show)
            state.menu:HookScript("OnHide",function()
                if state.prompt then
                    caption:SetText(state.prompt)
                    state.prompt=nil
                end
            end)
        end
        state.menu:toggle()
    end
    local function create()
        root=CreateFrame("Frame",nil,view)
        root:SetAllPoints(view)
        root:SetFrameLevel(view:GetFrameLevel()+12)
        root:EnableMouse(true)
        local bg=root:CreateTexture(nil,"BACKGROUND")
        bg:SetAllPoints()
        bg:SetColorTexture(.041,.032,.026,1)
        local bar=CreateFrame("Frame",nil,root,"InsetFrameTemplate")
        bar:SetPoint("TOPLEFT")
        bar:SetPoint("TOPRIGHT")
        bar:SetHeight(strip)
        S.backing(bar)
        S.button(bar,"Back",64,24,back):SetPoint("LEFT",8,0)
        fit=S.button(bar,"Fit",46,24,function()
            reset()
            if state.boss then show(state.index) end
        end)
        fit:SetPoint("LEFT",74,0)
        heading=S.text(bar,15,S.gold,"CENTER")
        heading:SetPoint("TOPLEFT",124,-6)
        heading:SetPoint("TOPRIGHT",-124,-6)
        caption=S.text(bar,12,S.mist,"CENTER")
        caption:SetPoint("BOTTOMLEFT",124,7)
        caption:SetPoint("BOTTOMRIGHT",-124,7)
        prev=S.button(bar,"<",28,24,function() show(state.index-1) end)
        prev:SetPoint("RIGHT",-94,0)
        indexButton=S.button(bar,"Index",56,24,toggleIndex)
        indexButton:SetPoint("RIGHT",-37,0)
        nextPage=S.button(bar,">",28,24,function() show(state.index+1) end)
        nextPage:SetPoint("RIGHT",-8,0)
        missing=S.text(root,14,S.paper,"CENTER")
        missing:SetPoint("CENTER",0,-strip*.5)
        missing:SetText("This map is unavailable in this client.")
        canvas=CreateFrame("Frame",nil,root)
        canvas:SetPoint("TOPLEFT",0,-strip)
        canvas:SetPoint("BOTTOMRIGHT")
        canvas:SetClipsChildren(true)
        canvas:EnableMouse(true)
        canvas:EnableMouseWheel(true)
        canvas:SetScript("OnMouseWheel",wheel)
        canvas:SetScript("OnMouseDown",function(_,button)
            if state.menu and state.menu:IsShown() then state.menu:Hide();return end
            if button=="RightButton" then back()
            elseif button=="LeftButton" and zoom>1 then dx,dy=actions.cursor() end
        end)
        canvas:SetScript("OnMouseUp",function() dx=nil end)
        canvas:SetScript("OnUpdate",move)
    end
    function state:open(p,width,height)
        if not root then create() end
        self.pages=p.cavePages or p.mapID and grounds or app.floorData[p.instance]
        self.bosses=app.bossHints and app.bossHints[p.instance]
        self.name=p.name:match("^(.-) %- ") or p.name
        self.active,self.direct=true,p.direct
        self.live=p.direct and p.cavePages~=nil
        lastPage,away=p.page,nil
        w,h=max(1,width),max(1,height-strip)
        self.width,self.height=w,h
        self.index=nil
        cameras=not p.cavePages and not p.mapID and #self.pages>1 and {} or nil
        self.capacity=capacity(h)
        show(p.page or startPage(p,self.pages))
        if self.live and count==0 then self:close();return false end
        if self.live then self:tick(0) end
        root:Show()
        if p.choose then
            self.prompt=caption:GetText()
            caption:SetText("Choose a floor  ·  Static map")
            toggleIndex()
        end
    end
    function state:close()
        if not self.active then return end
        hideUnit()
        self.live=nil
        cameras=nil
        self.active,self.pages,self.index,dx=nil,nil,nil,nil
        self.boss,self.bosses,self.direct=nil,nil,nil
        if self.menu then self.menu:Hide() end
        root:Hide()
        for _,t in ipairs(self.tiles) do t:SetTexture(nil) end
    end
    return state
end
