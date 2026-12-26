-- Leave the stock world map and /way untouched.
local _, app = ...
local S,nav,book,sketch=app.ink
local map = app.map
local yard = 1600 / 3
local min,max,floor = math.min, math.max, math.floor
local function clamp(x,lo,hi) return min(hi,max(lo,x)) end
local function inside(x,y) return x and x>=0 and x<=1 and y>=0 and y<=1 end

local aspect=map.aspect
local baseSide=map.baseSide or 1
local nativeWidth=512*baseSide*2^map.maxLevel
local atlas=app.atlas
local function setting(key,default)
    if app.host then return app.host:Get(key) end
    return default
end
local layers,combined,cutaway
local function layer(data,left,top,width)
    return {data=data,x=left,y=top,width=width}
end
local function onMap(x,y) return x and x>=0 and x<=1 and y>=0 and y<=aspect end

local function readable(value)
    return not (issecretvalue and issecretvalue(value)) and value~=nil
end
local function world(zone,point)
    local id,pos=C_Map.GetWorldPosFromMapPos(zone,point)
    if not readable(id) or not readable(pos) then return end
    local n,w=pos:GetXY()
    if readable(n) and readable(w) then return id,n,w end
end
local function localPoint(data,n,w)
    local span=data.size*yard
    return ((32-data.column)*yard-w)/span,((32-data.row)*yard-n)/span
end
-- A diagnostic can project the same routes even with the viewer closed
-- or focused on another chart. Keep its cursors separate from the camera.
function app.AzerothLayers()
    return {layer(atlas.west,1/68,-1.5/68,26/68),layer(atlas.east,47/68,7/68,20/68)},localPoint
end
-- Ground distances use the route's north/west coordinates. Keep the
-- display tilt but skip altitude so it cannot read as a lateral offset.
function app.OffsetLayers(data)
    local chart=data==atlas.isle and {layer(data,0,0,1)} or app.AzerothLayers()
    chart.horizontal=true
    return chart,localPoint
end
if atlas then book=app.NewAtlas(localPoint) end
local function project(data,zone,x,y)
    local id,n,w=world(zone,CreateVector2D(x,y))
    if id==data.instance then return localPoint(data,n,w) end
end

-- The simple outer frame handles Esc and dragging. The journal strips
-- stay visible without the portrait and resize handle in fullscreen.
local frame=CreateFrame("Frame","BazMapWindow",UIParent)
frame:Hide()
frame:SetFrameStrata("DIALOG")
frame:SetToplevel(true)
frame:SetClampedToScreen(true)
frame:SetMovable(true)
frame:SetResizable(true)
if frame.SetDontSavePosition then frame:SetDontSavePosition(true) end
frame:SetPoint("CENTER")
table.insert(UISpecialFrames,"BazMapWindow")
local chrome
if app.BazHost then
    chrome=S.window(frame,{title="BazMap",icon="Interface\\Icons\\INV_Misc_Map_01",onClose=function() frame:Hide() end})
else
    chrome=CreateFrame("Frame",nil,frame,"PortraitFrameTemplate")
    chrome:EnableMouse(true)
    if chrome.CloseButton then chrome.CloseButton:SetScript("OnClick",function() frame:Hide() end) end
end
chrome:SetAllPoints(frame)
chrome:Show()
local chartTitle,rideTitle
local function setRideTitle(value)
    rideTitle=value
    local title=rideTitle or chartTitle
    if chrome.SetTitle then chrome:SetTitle(title)
    elseif chrome.TitleContainer then chrome.TitleContainer.TitleText:SetText(title) end
end

local footer=CreateFrame("Frame",nil,frame)
local footerHeight=39
footer:SetHeight(footerHeight)
footer:EnableMouse(true)
local backdrop="Legacy-Challenge-BG"
if C_Texture and C_Texture.GetAtlasInfo and not C_Texture.GetAtlasInfo(backdrop)
    and C_Texture.GetAtlasInfo("legacy-challenge-bg-c60") then
    backdrop="legacy-challenge-bg-c60"
end
local function journalStrip(parent,edge)
    local base=parent:CreateTexture(nil,"BACKGROUND",nil,-1)
    base:SetAllPoints()
    base:SetColorTexture(.075,.05,.034,1)
    local stone=parent:CreateTexture(nil,"BACKGROUND")
    stone:SetAllPoints()
    stone:SetAtlas(backdrop)
    stone:SetTexCoord(.1,.9,19/510,52/510)
    local rail=parent:CreateTexture(nil,"ARTWORK")
    rail:SetAtlas(backdrop)
    rail:SetTexCoord(0,1,53/510,60/510)
    rail:SetPoint(edge.."LEFT")
    rail:SetPoint(edge.."RIGHT")
    rail:SetHeight(7)
end
journalStrip(footer,"TOP")
local status=footer:CreateFontString(nil,"OVERLAY","GameFontHighlight")
status:SetPoint("LEFT",14,-3)
status:SetJustifyH("LEFT")
status:SetWordWrap(false)

local view=CreateFrame("Button",nil,frame)
view:SetFrameLevel(chrome:GetFrameLevel()+1)
footer:SetFrameLevel(view:GetFrameLevel())
if type(chrome.PortraitContainer)=="table" and chrome.PortraitContainer.SetFrameLevel then
    chrome.PortraitContainer:SetFrameLevel(view:GetFrameLevel()+1)
end
view:EnableMouse(true)
view:EnableMouseWheel(true)
view:SetClipsChildren(true)
-- The header lives outside the clipped terrain, including in fullscreen.
local header,headerHeight=nil,atlas and 38 or 0
local windowTrim=66+headerHeight
if atlas then
    header=CreateFrame("Button",nil,frame)
    header:SetFrameLevel(view:GetFrameLevel())
    header:SetHeight(headerHeight)
    header:SetPoint("BOTTOMLEFT",view,"TOPLEFT")
    header:SetPoint("BOTTOMRIGHT",view,"TOPRIGHT")
    journalStrip(header,"BOTTOM")
end
local bg=view:CreateTexture(nil,"BACKGROUND")
bg:SetAllPoints()
bg:SetColorTexture(.046,.038,.031,1)
local pin=view:CreateTexture(nil,"OVERLAY")
pin:SetTexture("Interface\\WorldMap\\WorldMapPartyIcon")
pin:SetSize(20,20)
pin:Hide()

-- Keep the player separate from the user's destination pin.
local arrow=view:CreateTexture(nil,"OVERLAY",nil,4)
arrow:SetTexture("Interface\\Minimap\\MinimapArrow")
arrow:SetSize(40,40)
arrow:Hide()
local arrowShade=view:CreateTexture(nil,"OVERLAY",nil,3)
arrowShade:SetTexture("Interface\\Minimap\\MinimapArrow")
arrowShade:SetVertexColor(.03,.018,.01,.85)
arrowShade:SetSize(45,45)
arrowShade:SetPoint("CENTER",arrow,"CENTER",0,-1)
arrowShade:Hide()
local playerDot=view:CreateTexture(nil,"OVERLAY",nil,4)
playerDot:SetTexture("Interface\\WorldMap\\WorldMapPartyIcon")
playerDot:SetSize(18,18)
playerDot:Hide()

-- Mouse anchors and the view centre use image coordinates.
local cx,cy,scale,goal=.5,.5,1,1
local W,H,anchorX,anchorY,originX,originY
local markX,markY,dragX,dragY
local tapX,tapY,tapTarget
local fullscreen=false
local following=false
local function pauseFollow() following=false end
local function minimumScale()
    if fullscreen and not atlas then return max(W,H/aspect) end
    return min(W,H/aspect)
end
local function panLocked()
    return atlas and (scale<=minimumScale() or goal<=minimumScale())
end
local function altitude(data,i,j)
    local a,b=data.heights[1+j+data.pad]:byte(i*2+1,i*2+2)
    return data.elevationBase+((a-33)*90+b-33)/data.precision
end
local function height(data,x,y)
    local cells,pad=data.cells,data.pad
    local rowCells=floor(cells*data.aspect+.5)
    local u,v=clamp(x,0,1)*cells,clamp(y*cells,-pad,rowCells+pad)
    local i,j=min(cells-1,floor(u)),min(rowCells+pad-1,floor(v))
    local a,b=u-i,v-j
    return (1-b)*((1-a)*altitude(data,i,j)+a*altitude(data,i+1,j))+
        b*((1-a)*altitude(data,i,j+1)+a*altitude(data,i+1,j+1))
end
local function surface(data,x,y)
    if data.flat then return .5+(y-.5)*math.cos(data.angle) end
    return data.aspect*.5+(y-data.aspect*.5)*math.cos(data.angle)
        -(height(data,x,y)-data.datum)*math.sin(data.angle)/(data.size*yard)
end
-- The tilted charts include terrain from the padded rows beyond their
-- nominal north and south edges. Test those rows in image space. In
-- particular, Booty Bay lies south of the nominal Eastern Kingdoms crop.
function app.onTerrain(data,u,v)
    if not (u>=0 and u<=1) then return false end
    if v>=0 and v<=data.aspect then return true end
    if data.flat then return false end
    local pad=data.pad/data.cells
    if not (v>=-pad and v<=data.aspect+pad) then return false end
    local t=surface(data,u,v)
    return t>=0 and t<=data.aspect
end
local function inverse(data,x,t)
    if data.flat then return .5+(t-.5)/math.cos(data.angle) end
    local a,b=-data.pad/data.cells,data.aspect+data.pad/data.cells
    for i=1,19 do
        local m=(a+b)*.5
        if surface(data,x,m)<t then a=m else b=m end
    end
    return (a+b)*.5
end
local function imagePoint(part,x,y)
    return part.x+part.width*x,part.y+part.width*surface(part.data,x,y)
end

-- Sample the player independently of the cursor. Restricted or absent
-- coordinates must never leave a stale arrow on a different continent.
local player={}
local caves=app.NewCutaways and app.NewCutaways(view,localPoint)
local tram=app.NewTram and app.NewTram(view,book,imagePoint)
local function checkTram()
    player.inTram=nil
    if tram then tram:sampleRider() end
    if tram and GetInstanceInfo then
        local ok,_,_,_,_,_,_,_,id=pcall(GetInstanceInfo)
        player.inTram=ok and readable(id) and id==369
    end
end
local function rider()
    if UnitPosition then
        local ok,n,w,_,id=pcall(UnitPosition,"player")
        if ok and readable(id) and id==369 and readable(n) and readable(w) and (n~=0 or w~=0) then return n,w end
    end
    local zone=C_Map.GetBestMapForUnit("player")
    if not readable(zone) then return end
    local pos=C_Map.GetPlayerMapPosition(zone,"player")
    if not readable(pos) then return end
    local x,y=pos:GetXY()
    if not readable(x) or not readable(y) or not inside(x,y) or x==0 and y==0 then return end
    local id,n,w=world(zone,pos)
    if id==369 and (n~=0 or w~=0) then return n,w end
end
local function projectPosition(zone,pos)
    if not readable(pos) then return end
    local x,y=pos:GetXY()
    if not readable(x) or not readable(y) or not inside(x,y) or (x==0 and y==0) then return end
    local id,n,w=world(zone,pos)
    if not id then return end
    local data
    if atlas then
        if zone==atlas.forge.zone and id==atlas.forge.instance then data=atlas.forge
        elseif id==atlas.west.instance then data=atlas.west
        elseif id==atlas.east.instance then data=atlas.east
        elseif id==atlas.isle.instance then data=atlas.isle end
    elseif id==map.instance then data=map end
    if not data then return end
    local u,v=localPoint(data,n,w)
    if not app.onTerrain(data,u,v) then return end
    return data,u,v,zone,x,y,id,n,w
end
local function sampleUnit(unit)
    local zone=C_Map.GetBestMapForUnit(unit)
    if readable(zone) then return projectPosition(zone,C_Map.GetPlayerMapPosition(zone,unit)) end
end

-- Remember the body even if the map is closed when the player releases.
local corpse={}
do
    local function capture()
        local zone=C_Map.GetBestMapForUnit("player")
        if not readable(zone) then return end
        corpse.zone=zone
        corpse.data,corpse.u,corpse.v=projectPosition(zone,C_Map.GetPlayerMapPosition(zone,"player"))
    end
    local function locate()
        if not (C_DeathInfo and C_DeathInfo.GetCorpseMapPosition) then return end
        local function lookup(id)
            return projectPosition(id,C_DeathInfo.GetCorpseMapPosition(id))
        end
        if corpse.zone then
            local data,u,v=lookup(corpse.zone)
            if data then return data,u,v end
        end
        -- A ghost can be in another zone, including after a UI reload.
        local id=C_Map.GetBestMapForUnit("player")
        for i=1,6 do
            if not readable(id) or id<=0 then break end
            if id~=corpse.zone then
                local data,u,v=lookup(id)
                if data then return data,u,v end
            end
            local info=C_Map.GetMapInfo(id)
            if not readable(info) then break end
            id=info.parentMapID
        end
    end
    function corpse:reset()
        self.zone,self.data,self.nextCheck=nil,nil,nil
    end
    function corpse:update(event)
        if event=="PLAYER_DEAD" then
            self:reset()
            pcall(capture)
        elseif event=="PLAYER_UNGHOST" then
            self:reset()
            return
        end
        if not UnitIsDeadOrGhost then return end
        local dead=UnitIsDeadOrGhost("player")
        if not readable(dead) then return end
        if not dead then self:reset();return end
        local now=GetTime and GetTime()
        if not event and now and self.nextCheck and now<self.nextCheck then return end
        self.nextCheck=now and now+.5
        local ok,data,u,v=pcall(locate)
        if ok and data then
            self.data,self.u,self.v=data,u,v
        elseif not self.data and UnitIsGhost then
            local ghost=UnitIsGhost("player")
            if readable(ghost) and not ghost then pcall(capture) end
        end
    end
end
local function refreshPlayer()
    corpse:update()
    -- Closed-map ship commands can follow an instance change.
    if not frame:IsShown() then checkTram() end
    player.tram,player.caveZ=nil,nil
    if player.inTram then
        player.data,player.instance,player.n,player.w,player.facing,player.zone=nil,nil,nil,nil,nil,nil
        local ok,n,w=pcall(rider)
        if ok and n and w and n>=-160 and n<=150 and w>=-50 and w<=2550 then
            player.tram,player.instance,player.n,player.w=true,369,n,w
        end
        tram:sampleRider(player.n,player.w,GetTime and GetTime())
        return
    end
    local ok,data,u,v,zone,x,y,id,n,w=pcall(sampleUnit,"player")
    if not ok or not data then
        player.data,player.instance,player.n,player.w=nil,nil,nil,nil
        return
    end
    player.data,player.u,player.v,player.zone,player.x,player.y=data,u,v,zone,x,y
    player.instance,player.n,player.w=id,n,w
    if caves and setting("caveCutaways",true)~=false then player.caveZ=caves:playerZ(player,readable) end
    local facingOK,facing=pcall(GetPlayerFacing)
    player.facing=facingOK and readable(facing) and facing or nil
end
-- Coordinate transforms remain available even when a cutaway is
-- offscreen, below its label threshold, or waiting for a cold mask load.
local function partFor(data)
    if cutaway and data==cutaway.data then return cutaway end
    for _,part in ipairs(layers) do
        if data==part.data then return part end
    end
end
local function playerPoint()
    if player.tram and tram:bind(layers) then
        local x,y=tram:project(player.n,player.w)
        return x,y,layers[2]
    end
    local part=partFor(player.data)
    if part then
        local x,y=imagePoint(part,player.u,player.v)
        if player.caveZ and setting("caveCutaways",true)~=false then
            y=caves:adjust(part,player,scale,y,height(part.data,player.u,player.v))
        end
        if onMap(x,y) then return x,y,part end
    end
end
local ferry
local function hidePlayer()
    if ferry then ferry.px=nil end
    arrow:Hide()
    arrowShade:Hide()
    playerDot:Hide()
    if nav then nav:playerAt() end
end
function corpse:draw()
    if self.icon then self.icon:Hide() end
    local part=self.data and partFor(self.data)
    if not part then return end
    local x,y=imagePoint(part,self.u,self.v)
    if not onMap(x,y) then return end
    local dx,dy=(x-cx)*scale,(cy-y)*scale
    if math.abs(dx)>W/2 or math.abs(dy)>H/2 then return end
    if not self.icon then
        self.icon=view:CreateTexture(nil,"OVERLAY",nil,5)
        self.icon:SetTexture("Interface\\AddOns\\BazMap\\Skin\\Assets\\Corpse")
        self.icon:SetSize(36,36)
    end
    self.icon:ClearAllPoints()
    self.icon:SetPoint("CENTER",view,"CENTER",dx,dy)
    self.icon:Show()
    return dx,dy
end
local function drawPlayer()
    local gx,gy=corpse:draw()
    if not setting("showPlayer",true) then hidePlayer();return end
    local x,y=playerPoint()
    if x then
        local dx,dy=(x-cx)*scale,(cy-y)*scale
        if math.abs(dx)<=W/2 and math.abs(dy)<=H/2 then
            if gx and math.abs(dx-gx)<1 and math.abs(dy-gy)<1 then hidePlayer();return end
            local icon=player.facing and arrow or playerDot
            if player.facing then
                arrow:SetRotation(player.facing)
                arrowShade:SetRotation(player.facing)
            end
            icon:ClearAllPoints()
            icon:SetPoint("CENTER",view,"CENTER",dx,dy)
            arrow:SetShown(icon==arrow)
            arrowShade:SetShown(icon==arrow)
            playerDot:SetShown(icon==playerDot)
            if ferry then ferry.px,ferry.py,ferry.clearance=dx,dy,icon:GetWidth()*.55 end
            if nav then nav:playerAt(dx,-dy,icon:GetWidth()*.5) end
            return
        end
    end
    hidePlayer()
end
local function cursor()
    local x,y=GetCursorPosition()
    local s=view:GetEffectiveScale()
    return x/s-view:GetLeft()-W*.5,view:GetTop()-y/s-H*.5
end

-- ARTWORK -8..-6 holds terrain and ocean, -5..-3 the tram, -2..-1
-- the city, and 1 the storm and distant ocean edge. Reserve 2
-- for terrain brightness so exploration lines and all markers stay clear.
-- The lower zoom level is opaque and
-- the finer level fades over it, with 4 pixels of bleed outside every edge.
-- Keep the twelve continent overview textures bound to fixed locations.
-- WoW can load a new ARTWORK zoom level asynchronously. The BORDER layer
-- stays aligned with the camera even when the foreground pool is recycled.
local overview={}
function overview:draw()
    local used=0
    if combined then
        for n=1,2 do
            local part=layers[n]
            local data=part.data
            local side=data.baseSide
            local size=scale*part.width/side
            local x0,y0=W/2+(part.x-cx)*scale,H/2+(part.y-cy)*scale
            for j=0,math.ceil(side*data.aspect)-1 do
                for i=0,math.ceil(side)-1 do
                    used=used+1
                    local tile=self[used]
                    if not tile then
                        tile=view:CreateTexture(nil,"BORDER")
                        if tile.SetSnapToPixelGrid then tile:SetSnapToPixelGrid(false) end
                        if tile.SetTexelSnappingBias then tile:SetTexelSnappingBias(0) end
                        tile:SetTexture("Interface\\AddOns\\BazMapSD\\Tiles\\"..data.files["0_"..i.."_"..j])
                        self[used]=tile
                    end
                    local x,y=x0+i*size,y0+j*size
                    local left,right=max(0,x),min(W,x+size*min(1,side-i))
                    local top,bottom=max(0,y),min(H,y+size*min(1,side*data.aspect-j))
                    if left<right and top<bottom then
                        local f=504/(512*size)
                        tile:SetTexCoord(4/512+(left-x)*f,4/512+(right-x)*f,
                            4/512+(top-y)*f,4/512+(bottom-y)*f)
                        tile:ClearAllPoints()
                        tile:SetPoint("TOPLEFT",view,"TOPLEFT",left,-top)
                        tile:SetSize(right-left,bottom-top)
                        tile:Show()
                    else tile:Hide() end
                end
            end
        end
    end
    for k=used+1,#self do self[k]:Hide() end
end

local pools={{},{},{},{},{},{}}
local floorMask,maskWait
-- Alternate Ironforge tiles omit only the static platform mesh. Both
-- sides of a zoom crossfade must use the same version of the city.
local tramTiles={
    ["0_0_0"]=true,["1_1_0"]=true,["1_1_1"]=true,["2_3_1"]=true,["2_3_2"]=true,
    ["3_6_3"]=true,["3_6_4"]=true,["3_7_3"]=true,["3_7_4"]=true,
}
-- The optional 2048 textures share z5 footprints and proportional gutters.
local hd=app.hd
-- Each tile has 504 usable pixels. Finish the crossfade before stretching it.
local function tileLevels(tilePixels,maxLevel)
    local lod=clamp(math.log(tilePixels/504)/math.log(2)+1,0,maxLevel)
    local level=floor(lod)
    local f=clamp((lod-level-.4)/.6,0,1)
    return level,f*f*(3-2*f)
end
local function pickHD(map,i,j)
    if not hd or not atlas then return end
    local continent=map==atlas.east and "east" or map==atlas.west and "west"
    local row=continent and hd[continent] and hd[continent][j+1]
    if row and row:byte(i+1)==49 then
        return "Interface\\AddOns\\BazMapHD\\Tiles\\"..continent.."_"..i.."_"..j..".blp"
    end
end
-- Session-only tile inspector. Reuse the edges with their terrain texture.
local function showTileEdges(tile,high,opacity,city)
    if not tile.edges then
        tile.edges={}
        for i=1,4 do
            local edge=view:CreateTexture(nil,"ARTWORK",nil,3)
            if city then edge:AddMaskTexture(floorMask) end
            local corner=i<=2 and "TOPLEFT" or "BOTTOMRIGHT"
            edge:SetPoint(corner,tile,corner)
            local opposite=i%2==1 and "TOPRIGHT" or "BOTTOMLEFT"
            edge:SetPoint(opposite,tile,opposite)
            tile.edges[i]=edge
        end
    end
    local pixel=1/view:GetEffectiveScale()
    for i,edge in ipairs(tile.edges) do
        if i==1 or i==4 then edge:SetHeight(pixel) else edge:SetWidth(pixel) end
        if high then edge:SetColorTexture(1,.72,.1,.9*opacity)
        else edge:SetColorTexture(0,.9,1,.9*opacity) end
        edge:Show()
    end
end
local function hideTileEdges(tile)
    if tile.edges then
        for _,edge in ipairs(tile.edges) do edge:Hide() end
    end
end
local function paint(index,level,opacity,part,slot,clipPlatform)
    local pool=pools[slot]
    local map=part.data
    local aspect,baseSide=map.aspect,map.baseSide or 1
    local used=0
    if opacity>0 then
        local useHD=hd and combined and level>map.maxLevel
        if useHD then level=map.maxLevel end
        local side=baseSide*2^level
        local size=scale*part.width/side
        local dx,dy=(cx-part.x)*scale-W/2,(cy-part.y)*scale-H/2
        local prefix="Interface\\AddOns\\BazMapSD\\Tiles\\Tilted\\"
        for j=max(0,floor(dy/size)),min(math.ceil(side*aspect)-1,floor((dy+H)/size)) do
            for i=max(0,floor(dx/size)),min(math.ceil(side)-1,floor((dx+W)/size)) do
                used=used+1
                local tile=pool[used]
                if not tile then
                    tile=view:CreateTexture(nil,"ARTWORK",nil,slot>4 and index-4 or index-8)
                    if slot>4 then tile:AddMaskTexture(floorMask) end
                    if tile.SetSnapToPixelGrid then tile:SetSnapToPixelGrid(false) end
                    if tile.SetTexelSnappingBias then tile:SetTexelSnappingBias(0) end
                    pool[used]=tile
                end
                local z,col,row,u,v,step=level,i,j,4,4,504
                local high=useHD and pickHD(map,i,j)
                -- Sparse detail uses the matching quarter of the preceding zoom.
                if not high and level==map.maxLevel and map.detail[j+1] and map.detail[j+1]:byte(i+1)==48 then
                    z,col,row=level-1,floor(i/2),floor(j/2)
                    step=252
                    u,v=u+(i%2)*step,v+(j%2)*step
                end
                local across,fraction=min(1,side-i),min(1,side*aspect-j)
                tile:SetTexCoord(u/512,(u+step*across)/512,v/512,(v+step*fraction)/512)
                local id=z.."_"..col.."_"..row
                local file=high or map.files and ("Interface\\AddOns\\BazMapSD\\Tiles\\"..map.files[id]) or (prefix..id.."."..map.extension)
                if clipPlatform and tramTiles[id] then
                    file="Interface\\AddOns\\BazMapSD\\Tiles\\forge_tram_"..id..".blp"
                end
                if app.hdArt and atlas and map==atlas.forge and z==3 then
                    local prefixHD=clipPlatform and tramTiles[id] and "forge_tram_" or "forge_"
                    file=app.hdArt..prefixHD..id..".blp"
                end
                if tile.file~=file then tile:SetTexture(file);tile.file=file end
                tile:SetAlpha(opacity)
                tile:ClearAllPoints()
                tile:SetPoint("TOPLEFT",view,"TOPLEFT",i*size-dx,dy-j*size)
                tile:SetSize(size*across,size*fraction)
                tile:Show()
                if pools.inspect then showTileEdges(tile,high or (app.hdArt and atlas and map==atlas.forge and z==3),opacity,slot>4) end
            end
        end
    end
    for i=used+1,#pool do
        local t=pool[i]
        if t.file then hideTileEdges(t); t:Hide(); t:SetTexture(nil); t.file=nil end
    end
    pool.used=used
end
-- Both renders use east/north yards but have different camera pitch.
-- Match the city gate and keep the original proportions of the indoor art.
local function cityLayer(eastPart)
    local data=atlas.forge
    local u,v=localPoint(eastPart.data,-5007,-855)
    local gx,gy=imagePoint(eastPart,u,v)
    local a,b=localPoint(data,-5007,-855)
    local width=eastPart.width*data.size/eastPart.data.size
    return layer(data,gx-width*a,gy-width*surface(data,a,b),width)
end
local function clearCity()
    maskWait=nil
    if floorMask and floorMask:IsShown() then
        floorMask:Hide()
        paint(2,0,0,layers[1],5)
        paint(3,0,0,layers[1],6)
    end
end
local function paintCity(clipPlatform)
    if not cutaway then return clearCity() end
    -- Use the same zoom and opacity at both ends of Deeprun, even when
    -- Ironforge itself is outside the viewport or its mask is still loading.
    local size=scale*cutaway.width
    local fade=clamp((size-132)/168,0,1)
    -- An explicit fit of both stations can be wider than the normal reveal.
    -- Ease back out over one wheel step. Drop the override at city detail.
    if cutaway.fitScale then
        local focus=(scale/cutaway.fitScale*1.26-1)/.26
        if focus<=.00001 or size>=300 then cutaway.fitScale=nil
        else fade=max(fade,min(1,focus)) end
    end
    fade=fade*fade*(3-2*fade)
    cutaway.fade=fade
    if not view.CreateMaskTexture then return clearCity() end
    local x,y=W/2+(cutaway.x-cx)*scale,H/2+(cutaway.y-cy)*scale
    if fade<=0 or x>=W or y>=H or x+size<=0 or y+size<=0 then return clearCity() end
    if not floorMask then floorMask=view:CreateMaskTexture() end
    local mask=clipPlatform and "ForgeTramMask.tga" or "ForgeMask.tga"
    if cutaway.mask~=mask then
        floorMask:SetTexture("Interface\\AddOns\\BazMapSD\\Skin\\Assets\\"..mask,"CLAMPTOBLACKADDITIVE","CLAMPTOBLACKADDITIVE")
        cutaway.mask=mask
    end
    floorMask:ClearAllPoints()
    floorMask:SetPoint("TOPLEFT",view,"TOPLEFT",x,-y)
    floorMask:SetSize(size,size)
    floorMask:Show()
    -- Never draw the unmasked rectangular chart on a cold load.
    if floorMask.IsObjectLoaded and not floorMask:IsObjectLoaded() then
        maskWait=maskWait or 0
        return
    end
    maskWait=nil
    local z,blend=tileLevels(size*view:GetEffectiveScale(),cutaway.data.maxLevel)
    paint(2,z,fade,cutaway,5,clipPlatform)
    paint(3,z+1,fade*blend,cutaway,6,clipPlatform)
    if fade>=.5 then layers[3]=cutaway end
end
-- Hidden textures can defer their first load until Show. Draw a tiny corner
-- of each waiting sheet underneath the opaque map background instead.
local sheets,clock,stormUV,active,previousFrame={},0
local stormMotion
local function warmSheet(sheet)
    sheet:SetDrawLayer("BACKGROUND",-4)
    sheet:ClearAllPoints()
    sheet:SetPoint("TOPLEFT",view,"TOPLEFT",0,0)
    sheet:SetSize(2,2)
    sheet:SetTexCoord(0,2/2048,0,2/2048)
    sheet:Show()
end
local function positionSheet(sheet)
    sheet:ClearAllPoints()
    sheet:SetPoint("TOPLEFT",view,"TOPLEFT",stormUV.left,-stormUV.top)
    sheet:SetSize(stormUV.width,stormUV.height)
end
local function releaseStorm()
    if not stormUV then return end
    for _,sheet in ipairs(sheets) do
        if sheet.bound then
            sheet:Hide()
            sheet:SetTexture(nil)
            sheet.bound=false
        end
    end
    stormUV,active,previousFrame,stormMotion=nil,nil,nil,nil
end
local function animate(dt)
    if not stormUV then return end
    if not stormMotion then
        if previousFrame then return end
        dt=0
    end
    local nextTime=(clock+dt)%6.4
    local n=floor(nextTime*20)%128
    local storm=sheets[1+floor(n/16)]
    if active and storm~=active and storm.IsObjectLoaded and not storm:IsObjectLoaded() then
        -- Hold the previous frame if a slow load reaches the handoff.
        n,storm=floor(clock*20)%128,active
    else
        clock=nextTime
    end
    if n==previousFrame then return end
    previousFrame=n
    if storm~=active then
        if active then warmSheet(active) end
        storm:SetDrawLayer("ARTWORK",1)
        positionSheet(storm)
        active=storm
    end
    local u,v=(n%4)*.25,floor(n%16/4)*.25
    storm:SetTexCoord(u+stormUV[1],u+stormUV[2],v+stormUV[3],v+stormUV[4])
end
local function placeStorm()
    if not combined then releaseStorm();return end
    local size=scale*.276
    local x,y=W/2+(.513-cx)*scale-size/2,H/2+(.54*43/68-cy)*scale-size/2
    local l,r,t,b=max(x,0),min(x+size,W),max(y,0),min(y+size,H)
    previousFrame=nil
    if l>=r or t>=b then releaseStorm();return end
    -- Settings changes redraw the map. Hold the same frame on pause,
    -- dropping all other page references until animation resumes.
    local moving=not not setting("animateStorm",true)
    if moving~=stormMotion then
      stormMotion=moving
      local current=1+floor((floor(clock*20)%128)/16)
      for i=1,8 do
        local sheet=sheets[i]
        if moving or i==current then
            if not sheet then
                sheet=view:CreateTexture(nil,"ARTWORK",nil,1)
                sheet.bound=false
                sheet:Hide()
                if sheet.SetSnapToPixelGrid then sheet:SetSnapToPixelGrid(false) end
                if sheet.SetTexelSnappingBias then sheet:SetTexelSnappingBias(0) end
                sheets[i]=sheet
            end
            if not sheet.bound then
                sheet:SetTexture((app.hdArt or "Interface\\AddOns\\BazMapSD\\Tiles\\").."Storm"..(i-1)..".blp")
                sheet.bound=true
                warmSheet(sheet)
            end
        elseif sheet and sheet.bound then
            sheet:Hide()
            sheet:SetTexture(nil)
            sheet.bound=false
        end
      end
    end
    stormUV={(l-x)/size*.25,(r-x)/size*.25,(t-y)/size*.25,(b-y)/size*.25,
        left=l,top=t,width=r-l,height=b-t}
    if active then positionSheet(active) end
    animate(0)
end
-- The outdoor tiles include solid blue pixels. Paint the sea above both
-- terrain levels but below the Maelstrom and all navigation overlays.
local ocean={}
local oceanEnabled
-- Extend just the deep water. The west sheet contains an opaque offshore
-- strip at x=124..604, y=124..1924. Use its long axis along each edge.
-- Crossfade before the baked falloff so there is no dark line at the join.
local offshore={}
local function fringe(slot,vertical,start,finish,across,span,from,to,fade)
    local sheet=offshore[slot]
    local lo,hi=max(0,min(start,finish)),min(vertical and H or W,max(start,finish))
    if hi<=lo then
        if sheet then sheet:Hide() end
        return
    end
    if not sheet then
        sheet=view:CreateTexture(nil,"ARTWORK",nil,1)
        if sheet.SetSnapToPixelGrid then sheet:SetSnapToPixelGrid(false) end
        if sheet.SetTexelSnappingBias then sheet:SetTexelSnappingBias(0) end
        sheet.bound=false
        offshore[slot]=sheet
    end
    if not sheet.bound then
        sheet:SetTexture((app.hdArt or "Interface\\AddOns\\BazMapSD\\Tiles\\").."Ocean0.blp")
        sheet.bound=true
    end
    local a,b=(lo-start)/(finish-start),(hi-start)/(finish-start)
    local u,v=(from+(to-from)*a)/2048,(from+(to-from)*b)/2048
    local s,t=(124-1800*across/span)/2048,(124+1800*((vertical and W or H)-across)/span)/2048
    sheet:ClearAllPoints()
    if vertical then
        sheet:SetTexCoord(u,s,v,s,u,t,v,t)
        sheet:SetPoint("TOPLEFT",view,"TOPLEFT",0,-lo)
        sheet:SetSize(W,hi-lo)
    else
        sheet:SetTexCoord(u,v,s,t)
        sheet:SetPoint("TOPLEFT",view,"TOPLEFT",lo,0)
        sheet:SetSize(hi-lo,H)
    end
    if fade and (a~=sheet.a or b~=sheet.b) then
        -- A vertical gradient runs from bottom to top in the UI.
        local first,last=vertical and b or a,vertical and a or b
        sheet:SetGradient(vertical and "VERTICAL" or "HORIZONTAL",
            CreateColor(1,1,1,first),CreateColor(1,1,1,last))
        sheet.a,sheet.b=a,b
    end
    sheet:Show()
end
local function extendOcean(slot,vertical,start,join,finish,across,span)
    -- Keep the samples fixed to the chart during ordinary pans. Even a
    -- very wide or tall window must fit inside the clean offshore crop.
    local limit=vertical and H or W
    local edge=max(limit,across+span)
    across=min(0,across)
    span=edge-across
    if start<join then finish=max(limit,finish) else finish=min(0,finish) end
    fringe(slot,vertical,start,join,across,span,124,204,true)
    fringe(slot+1,vertical,join,finish,across,span,204,604,false)
end
local function releaseOcean()
    for _,sheet in pairs(ocean) do
        sheet:Hide()
        sheet:SetTexture(nil)
        sheet.bound=false
    end
    for _,sheet in pairs(offshore) do
        sheet:Hide()
        sheet:SetTexture(nil)
        sheet.bound=false
    end
    oceanEnabled=nil
end
local function placeOcean()
    if not combined then
        if oceanEnabled then releaseOcean() end
        return
    end
    local enabled=setting("oceanDetail",true)
    if enabled~=oceanEnabled then
        if enabled then bg:SetColorTexture(24/255,52/255,82/255,1)
        else releaseOcean();bg:SetColorTexture(49/255,113/255,156/255,1) end
        oceanEnabled=enabled
    end
    if not enabled then return end
    -- Two 51-block sheets, each with four pixels of common bleed.
    -- Crop in UV space so a street zoom never makes an enormous UI region.
    local side=scale*51/68
    local y=H/2+(-4/68-cy)*scale
    local top,bottom=max(0,y),min(H,y+side)
    for n=0,1 do
        local x=W/2+((51*n-17)/68-cx)*scale
        local left,right=max(0,x),min(W,x+side)
        local sheet=ocean[n]
        if left<right and top<bottom then
            if not sheet then
                sheet=view:CreateTexture(nil,"ARTWORK",nil,-6)
                if sheet.SetSnapToPixelGrid then sheet:SetSnapToPixelGrid(false) end
                if sheet.SetTexelSnappingBias then sheet:SetTexelSnappingBias(0) end
                sheet.bound=false
                ocean[n]=sheet
            end
            if not sheet.bound then
                sheet:SetTexture((app.hdArt or "Interface\\AddOns\\BazMapSD\\Tiles\\").."Ocean"..n..".blp")
                sheet.bound=true
            end
            local factor=2040/2048/side
            sheet:SetTexCoord(4/2048+(left-x)*factor,4/2048+(right-x)*factor,
                4/2048+(top-y)*factor,4/2048+(bottom-y)*factor)
            sheet:ClearAllPoints()
            sheet:SetPoint("TOPLEFT",view,"TOPLEFT",left,-top)
            sheet:SetSize(right-left,bottom-top)
            sheet:Show()
        elseif sheet then sheet:Hide() end
    end
    local k=scale/68
    local x0,y0=W/2-cx*scale,H/2-cy*scale
    extendOcean(1,false,x0-9*k,x0-14*k,x0-39*k,y0-9*k,61*k)
    extendOcean(3,false,x0+77*k,x0+82*k,x0+107*k,y0-9*k,61*k)
    extendOcean(5,true,y0+.5*k,y0-2*k,y0-24*k,x0-17*k,102*k)
    extendOcean(7,true,y0+42.5*k,y0+45*k,y0+67*k,x0-17*k,102*k)
end
-- Bounds of visible land and offshore islands in the combined chart.
local west={"Kalimdor","kalimdor",14.75/68,21.5/68,24/68,41/68}
local east={"Eastern Kingdoms","ek",56.8/68,23.75/68,20/68,34/68}
-- Session diagnostics. The shared profiler clock is read only while the
-- player is measuring. Never reset it, even at the beginning of a sample.
local perf={enabled=false}
do
    local panel,top,bottom,compact
    local function clear(t)
        t.seconds,t.frames,t.draws,t.timed,t.ms=0,0,0,0,0
    end
    local interval={}
    local function clock()
        local fn=debugprofilestop or GetTimePreciseSec
        if not fn then return end
        local ok,value=pcall(fn)
        if ok and readable(value) and type(value)=="number" and value>=0 and value<math.huge then
            return debugprofilestop and value or value*1000
        end
    end
    perf.clock=clock
    local function duration(n)
        return n and string.format("%.2f ms",n) or "n/a"
    end
    local function average(t)
        if t.timed>0 then return duration(t.ms/t.timed) end
        return t.draws==0 and "Idle" or "No timer"
    end
    function perf:layout()
        if not panel then
            panel=S.readout(view,246,48,1)
            top=S.text(panel,12,S.gold,"CENTER")
            bottom=S.text(panel,12,S.paper,"CENTER")
            top:SetPoint("TOP",0,-8)
            bottom:SetPoint("BOTTOM",0,8)
        end
        local small=W<660
        if compact~=small then
            compact=small
            panel:SetSize(small and 146 or 246,48)
            panel:ClearAllPoints()
            panel:SetPoint("BOTTOMRIGHT",view,"BOTTOMRIGHT",-12,small and 68 or 12)
            top:SetText("Sampling…")
            bottom:SetText("/bazmap perf")
        end
        panel:Show()
    end
    function perf:reset()
        clear(self)
        clear(interval)
        self.base,self.overlays,self.peak,self.maxTiles,self.stalls=0,0,nil,0,0
        self.openMS,self.tiles=nil,0
        self.shipCalls,self.shipMS,self.shipPeak=0,0,0
        compact=nil
    end
    function perf:countTiles()
        local total=0
        for i=1,#pools do total=total+(pools[i].used or 0) end
        self.tiles=total
        self.maxTiles=max(self.maxTiles,total)
    end
    function perf:record(start,split,finish)
        self.draws=self.draws+1
        interval.draws=interval.draws+1
        self:countTiles()
        if not (start and split and finish and start<=split and split<=finish) then return end
        local ms=finish-start
        self.timed,self.ms=self.timed+1,self.ms+ms
        self.base,self.overlays=self.base+(split-start),self.overlays+(finish-split)
        self.peak=max(self.peak or 0,ms)
        interval.timed,interval.ms=interval.timed+1,interval.ms+ms
    end
    function perf:tick(dt)
        if dt<=0 then return end
        self.seconds,self.frames=self.seconds+dt,self.frames+1
        if dt>.05 then self.stalls=self.stalls+1 end
        interval.seconds,interval.frames=interval.seconds+dt,interval.frames+1
        if interval.seconds<1 then return end
        local fps=interval.frames/interval.seconds
        local rate=interval.draws/interval.seconds
        if compact then
            top:SetText(string.format("%.0f FPS  ·  %.0f/s",fps,rate))
            bottom:SetText(average(interval))
        else
            top:SetText(string.format("%.0f FPS  ·  %.0f redraws/s",fps,rate))
            bottom:SetText(string.format("%s  ·  %d tiles",average(interval),self.tiles))
        end
        clear(interval)
    end
    function perf:report()
        if not self.draws then print("BazMap • Start a sample with /bazmap perf.");return end
        local fps=self.seconds>0 and string.format("%.1f FPS",self.frames/self.seconds) or "Sampling"
        print(string.format("BazMap • %.1f s  ·  %s  ·  %d frames over 50 ms  ·  last open %s",
            self.seconds,fps,self.stalls,duration(self.openMS)))
        print(string.format("BazMap • %d redraws (%d timed)  ·  avg %s  ·  peak %s  ·  up to %d tiles",
            self.draws,self.timed,self.timed>0 and average(self) or "n/a",duration(self.peak),self.maxTiles))
        if self.shipCalls>0 then
            print(string.format("BazMap • Vessel animation  ·  %d ticks  ·  avg %.3f ms  ·  peak %.3f ms",
                self.shipCalls,self.shipMS/self.shipCalls,self.shipPeak))
        end
        if self.timed>0 then
            print("BazMap • Per redraw  ·  terrain and water "..duration(self.base/self.timed)..
                "  ·  overlays "..duration(self.overlays/self.timed))
        end
    end
    function perf:command(arg)
        if arg=="report" then self:report();return end
        if arg=="off" or arg=="" and self.enabled then
            self.enabled=false
            if panel then panel:Hide() end
            self:report()
            return
        end
        if arg~="" and arg~="reset" and arg~="on" then
            print("BazMap • /bazmap perf [on, report, reset, off]")
            return
        end
        if not self.enabled or arg=="reset" then self:reset() end
        self.enabled=true
        if frame:IsShown() then self:layout();self:countTiles()
        else frame:Show() end
    end
end
-- Session diagnostics use the same zoom ratio as saved cameras.
local function zoomValue()
    local floors=nav and nav.floors
    if floors and floors.active then return floors.zoom or 1,true end
    return scale/minimumScale(),false
end
local zoomPanel
local function zoomCommand(arg)
    if arg=="off" or arg=="" and zoomPanel and zoomPanel:IsShown() then
        if zoomPanel then zoomPanel:Hide() end
        return
    end
    if arg~="" and arg~="on" and arg~="report" then
        print("BazMap • /bazmap zoom [on, off, report]")
        return
    end
    if arg=="report" then
        if not frame:IsShown() then print("BazMap • Open the map to report its zoom.");return end
        local value,isFloor=zoomValue()
        print(string.format("BazMap • %s  ·  Zoom %.4fx",isFloor and "Floor" or combined and "Azeroth" or map.name,value)..
            (isFloor and "" or string.format("  ·  Scale %.1f  ·  View %.0f x %.0f",scale,W,H)))
        return
    end
    frame:Show()
    if not zoomPanel then
        zoomPanel=S.readout(view,124,30,15)
        local label=S.text(zoomPanel,12,S.gold,"CENTER")
        label:SetPoint("CENTER")
        local last,offset
        local function update()
            local value,isFloor=zoomValue()
            local n=floor(value*100+.5)
            if n~=last then
                label:SetText(string.format("Zoom  %.2fx",n/100))
                last=n
            end
            local y=isFloor and 12 or (W<660 and 68 or 12)+(perf.enabled and 52 or 0)
            if y~=offset then
                zoomPanel:ClearAllPoints()
                zoomPanel:SetPoint("BOTTOMRIGHT",view,"BOTTOMRIGHT",-12,y)
                offset=y
            end
        end
        zoomPanel:SetScript("OnUpdate",update)
        update()
    end
    zoomPanel:Show()
end
ferry=app.NewFerry and app.NewFerry(view,localPoint,player)
-- Center each axis independently when the viewport spans the entire
-- chart. Only the baked side margins can show beyond the chart then.
local function boundedCenter(x,y)
    if combined then
        if scale<=minimumScale() then return .5,aspect*.5 end
        -- Stay in the original chart. A wide viewport can use the baked
        -- side margins up to the point where the ocean begins to fade.
        local halfX,halfY=W/(2*scale),min(aspect*.5,H/(2*scale))
        local left=min(.5,max(halfX-8.5/68,min(halfX,west[3])))
        local right=max(.5,min(1+8.5/68-halfX,max(1-halfX,east[3])))
        return clamp(x,left,right),clamp(y,halfY,aspect-halfY)
    end
    if following then return x,y end
    local halfX,halfY=min(.5,W/(2*scale)),min(aspect*.5,H/(2*scale))
    return clamp(x,halfX,1-halfX),clamp(y,halfY,aspect-halfY)
end
local function draw()
    local start=perf.enabled and perf.clock()
    if combined then
        local minimum=minimumScale()
        scale,goal=max(scale,minimum),max(goal,minimum)
    end
    cx,cy=boundedCenter(cx,cy)
    local level,blend=tileLevels(scale*view:GetEffectiveScale()/baseSide,map.maxLevel+(hd and combined and 1 or 0))
    layers[3]=nil
    overview:draw()
    for i,part in ipairs(layers) do
        paint(0,level,1,part,2*i-1)
        paint(1,level+1,blend,part,2*i)
    end
    if not layers[2] and pools[3][1] then
        paint(1,0,0,layers[1],3)
        paint(2,0,0,layers[1],4)
    end
    local showTram=tram and combined and nav and (player.inTram or nav:trams()) and not nav:quiet()
        and not (sketch and sketch.active) and not (nav.floors and nav.floors.active) and tram:bind(layers)
    if caves then
        caves:draw(setting("caveCutaways",true)~=false and layers,cx,cy,scale,W,H)
    end
    paintCity(showTram)
    placeOcean()
    placeStorm()
    local split=perf.enabled and perf.clock()
    if nav then nav:draw(layers,cx,cy,scale,W,H,fullscreen) end
    if tram then
        tram:camera(showTram and layers,cx,cy,scale,W,H,setting("shipEstimates",true),oceanEnabled)
    end
    drawPlayer()
    if ferry then
        ferry:camera((combined or map==atlas.isle) and not (sketch and sketch.active) and layers,cx,cy,scale,W,H,
            setting("shipEstimates",true) and not (nav and nav:quiet()))
    end
    pin:Hide()
    if markX then
        pin:ClearAllPoints()
        pin:SetPoint("CENTER",view,"CENTER",(markX-cx)*scale,(cy-markY)*scale)
        pin:Show()
    end
    if perf.enabled then perf:record(start,split,perf.clock()) end
end
local preferredZone
-- Only direct place clicks form a path. A new chart or manual camera move
-- starts a fresh path so going back cannot jump to unrelated terrain.
local steps={}
function steps:push()
    if #self==12 then table.remove(self,1) end
    self[#self+1]={x=cx,y=cy,scale=scale,zone=preferredZone}
end
function steps:clear()
    for i=#self,1,-1 do self[i]=nil end
end
local function mapPoint(dx,dy)
    local x,t=cx+dx/scale,cy+dy/scale
    for i=#layers,1,-1 do
        local part=layers[i]
        local u,v=(x-part.x)/part.width,(t-part.y)/part.width
        local data=part.data
        if u>=0 and u<=1 and v>=0 and v<=data.aspect and (part~=cutaway or data.contains(u,v)) then
            local span=data.size*yard
            return data,(32-data.row)*yard-inverse(data,u,v)*span,(32-data.column)*yard-u*span
        end
    end
end
local function chart(data)
    steps:clear()
    tapX=nil
    if atlas and data==atlas.forge then data=atlas.east end
    combined=atlas and (data==atlas.east or data==atlas.west)
    if combined then
        layers=app.AzerothLayers()
        cutaway=cityLayer(layers[2])
        layers.city=cutaway
        aspect,baseSide=43/68,68/16
        oceanEnabled=nil
    else
        layers={layer(data,0,0,1)}
        cutaway=nil
        aspect,baseSide=data.aspect,data.baseSide or 1
        if atlas then bg:SetColorTexture(.69,.81,.89,1) end
    end
    map=data
    nativeWidth=512*baseSide*2^map.maxLevel
    chartTitle="BazMap  •  "..(combined and "Azeroth" or map.name)
    setRideTitle(rideTitle)
end
chart(map)
local zoomLimits={wide=.75,close=1.5,extra=2}
local function maximumScale()
    return max(nativeWidth*(hd and combined and 4 or 1),W*6)*(zoomLimits[setting("zoomLimit","normal")] or 1)
end
local function placeScale(p)
    return clamp(min(W/p[5],H/p[6]),minimumScale(),maximumScale())
end
-- Recognize an untouched fit without keeping a second camera state that
-- every pan, route, search and player jump would have to invalidate.
local function fittedContinent()
    if not combined or following then return end
    for _,p in ipairs({west,east}) do
        local x,y=boundedCenter(p[3],p[4])
        if cx==x and cy==y and scale==placeScale(p) and scale>minimumScale() then return p end
    end
end
local function reset()
    steps:clear()
    tapX=nil
    pauseFollow()
    if nav then nav:close(true) end
    preferredZone=nil
    cx,cy=.5,aspect*.5
    if not atlas and map.zone==1429 then
        local x,y=project(map,map.zone,.5,.5)
        if onMap(x,y) then cx,cy=x,surface(map,x,y) end
    end
    scale=atlas and minimumScale() or max(W,H/aspect)
    goal=scale
    anchorX,dragX,markX=nil,nil,nil
    draw()
end
-- 81 + 6 + 79 + 6 + 70. Center the outside edges, including both gaps.
local footerButtons={}
local function button(text,offset,width,click)
    local b=S.button(footer,text,width,24,click)
    footerButtons[b]=offset
    return b
end
local function layoutFooter(full)
    local parent=full and UIParent or frame
    local inset=full and 0 or 5
    footer:ClearAllPoints()
    footer:SetPoint("BOTTOMLEFT",parent,"BOTTOMLEFT",inset,inset)
    footer:SetPoint("BOTTOMRIGHT",parent,"BOTTOMRIGHT",-inset,inset)
    footer:SetShown(not full or atlas~=nil)
    -- The 28-unit gold grip shares this corner only in windowed mode.
    if app.mapHelp then
        app.mapHelp:ClearAllPoints()
        app.mapHelp:SetPoint("RIGHT",footer,"RIGHT",full and -9 or -34,-3)
    end
    for b,offset in pairs(footerButtons) do
        b:ClearAllPoints()
        b:SetPoint("LEFT",footer,"CENTER",offset,-3)
    end
end
local sizing,moving=false,false
local function finite(n)
    return type(n)=="number" and n==n and math.abs(n)<math.huge
end
local shade,brightness
local function configureBrightness()
    local value=setting("terrainBrightness",1)
    value=finite(value) and clamp(value,.5,1) or 1
    if brightness==value then return end
    brightness=value
    if value==1 then
        if shade then shade:Hide() end
        return
    end
    if not shade then
        shade=view:CreateTexture(nil,"ARTWORK",nil,2)
        shade:SetAllPoints(view)
    end
    shade:SetColorTexture(0,0,0,1-value)
    shade:Show()
end
-- Position as a fraction of free space keeps either edge pinned across
-- resolution changes. Only a completed drag writes the preferred bounds.
local function windowBounds()
    local t=BazMapDB and BazMapDB.window
    if type(t)=="table" and finite(t.w) and t.w>0 and finite(t.h) and t.h>0
        and finite(t.x) and finite(t.y) then return t end
end
local function saveWindow()
    local x,y=frame:GetCenter()
    if not finite(x) or not finite(y) then return end
    local w,h=frame:GetWidth(),frame:GetHeight()
    local dx,dy=UIParent:GetWidth()-w,UIParent:GetHeight()-h
    local old=windowBounds()
    BazMapDB=BazMapDB or {}
    BazMapDB.window={w=w,h=h,
        x=dx>0 and clamp((x-w/2)/dx,0,1) or old and old.x or .5,
        y=dy>0 and clamp((y-h/2)/dy,0,1) or old and old.y or .5}
end
local function startMove()
    if fullscreen or sizing or moving then return end
    if setting("lockWindow",false) and not app.BazSettings.CanMoveWindow(true, chrome) then return end
    moving=true
    frame:StartMoving()
end
local function finishMove()
    if not moving then return end
    moving=false
    frame:StopMovingOrSizing()
    saveWindow()
end
local function dragRegion(region)
    region:RegisterForDrag("LeftButton")
    region:SetScript("OnDragStart",startMove)
    region:SetScript("OnDragStop",finishMove)
end
-- Only the title strip accepts the window gesture. Leave the portrait
-- and the title buttons outside the hit region.
local titleHit=CreateFrame("Button",nil,chrome)
titleHit:SetPoint("TOPLEFT",chrome,"TOPLEFT",62,0)
titleHit:SetPoint("TOPRIGHT",chrome,"TOPRIGHT",atlas and -92 or -64,0)
titleHit:SetHeight(22)
dragRegion(titleHit)
dragRegion(chrome)
if app.BazHost then dragRegion(chrome.bazIcon.portraitButton) end
app.mapChrome=chrome
if header then dragRegion(header) end
local function frameFlight(plan)
    local part=layers[plan.data==atlas.east and 2 or 1]
    local top,bottom=84,20
    if W<app.footerReadoutWidth and H>=355 and setting("coordinates",true) then bottom=72 end
    scale=clamp(min((W-64)/max(.0001,plan.width*part.width),
        max(30,H-top-bottom)/max(.0001,plan.height*part.width)),minimumScale(),maximumScale())
    cx,cy=part.x+part.width*plan.x,part.y+part.width*plan.y-(top-bottom)/2/scale
    goal=scale
    draw()
    -- Store the actual center after the world edges have clamped it.
    plan.fitX,plan.fitY,plan.fitScale=cx,cy,scale
end
local function resizeView(width,height)
    steps:clear()
    if sketch then sketch:cancel() end
    tapX=nil
    local oldWidth=W
    local focus=oldWidth and fittedContinent()
    local overview=oldWidth and combined and not following and scale==minimumScale()
    W,H=width,height
    if perf.enabled then perf:layout() end
    anchorX,dragX=nil,nil
    if oldWidth then
        local plan=nav and combined and not following and nav:flightPlan()
        if plan and cx==plan.fitX and cy==plan.fitY and scale==plan.fitScale and goal==scale then
            return frameFlight(plan)
        end
        local minimum=minimumScale()
        if focus then cx,cy=focus[3],focus[4]
        elseif overview then cx,cy=.5,aspect*.5 end
        scale=focus and placeScale(focus) or overview and minimum or clamp(scale*W/oldWidth,minimum,maximumScale())
        goal=scale
        if nav then nav:revealEditor() end
        draw()
    end
end
frame:SetScript("OnSizeChanged",function(_,w,h)
    if sizing and not fullscreen and w>12 and h>windowTrim then
        resizeView(w-12,h-windowTrim)
    end
end)

local grip=app.windowHost:CreateWindowResizeGrip(frame,{
    parent=chrome, above=footer,
    canStart=function() return not fullscreen and not moving and not setting("lockWindow",false) end,
    onStart=function()
        anchorX,dragX,goal=nil,nil,scale
        sizing=true
    end,
    onFinish=function()
        sizing=false
        saveWindow()
        resizeView(frame:GetWidth()-12,frame:GetHeight()-windowTrim)
    end,
    tooltip=function()
        return setting("lockWindow",false) and "Window locked in BazMap settings" or "Drag to resize the map"
    end,
})
local function finishSizing() grip:FinishSizing() end
-- The portrait frame disappears in fullscreen. Keep the same stock arrow
-- beside a close button in both layouts, independent of the map canvas.
local windowControl=CreateFrame("Frame",nil,frame,"MaximizeMinimizeButtonFrameTemplate")
-- Keep Forever's title-bar level. Lowering the stock control to the
-- canvas can put its art behind the portrait frame while clicks still work.
windowControl:SetFrameLevel(max(windowControl:GetFrameLevel(),view:GetFrameLevel()+6))
if windowControl.SkipResetOnShow then windowControl:SkipResetOnShow(true) end
local fullClose=CreateFrame("Button",nil,frame,"UIPanelCloseButton")
fullClose:SetFrameLevel(windowControl:GetFrameLevel())
if header then fullClose:SetPoint("RIGHT",header,"RIGHT",-3,3)
else fullClose:SetPoint("TOPRIGHT",UIParent,"TOPRIGHT",-3,-3) end
fullClose:SetScript("OnClick",function() frame:Hide() end)
-- Keep the viewport fixed. Only lift unprotected chat regions that would
-- otherwise fall under the DIALOG map. Never change focus or read messages.
local chatLayer={elapsed=0}
do
    local raised,wanted={},{}
    local below={BACKGROUND=true,LOW=true,MEDIUM=true,HIGH=true,DIALOG=true}
    local function change(f,prior)
        if f.IsForbidden and f:IsForbidden() or f.IsProtected and f:IsProtected() then return end
        local current=f:GetFrameStrata()
        if prior then
            -- The player or a chat addon may have moved it meanwhile.
            if current=="FULLSCREEN" then f:SetFrameStrata(prior) end
            return true
        elseif below[current] and f.SetFrameStrata then
            f:SetFrameStrata("FULLSCREEN")
            raised[f]=current
        end
    end
    local function include(f)
        if type(f)=="table" then wanted[f]=true end
    end
    local function activeBox()
        local get=ChatFrameUtil and ChatFrameUtil.GetActiveWindow or ChatEdit_GetActiveWindow
        if get then
            local f=get()
            if readable(f) and type(f)=="table" then return f end
        end
    end
    function chatLayer:update(shown,dt)
        if not atlas then return end
        if dt then
            if not self.enabled then return end
            self.elapsed=self.elapsed+dt
            if self.elapsed<.1 then return end
        else
            local mode=setting("mapChat","typing")
            self.enabled=shown and mode~="off"
            self.history=shown and fullscreen and mode=="full"
        end
        self.elapsed=0
        local active
        if self.enabled then
            local ok,box=pcall(activeBox)
            if ok then active=box end
        end
        if dt and active==self.active then return end
        self.active=active
        for f in pairs(wanted) do wanted[f]=nil end
        include(active)
        if self.history then
            include(GeneralDockManager)
            for i=1,NUM_CHAT_WINDOWS or 10 do
                local name="ChatFrame"..i
                include(_G[name])
                include(_G[name.."Tab"])
                include(_G[name.."EditBox"])
                include(_G[name.."ButtonFrame"])
            end
        end
        for f,prior in pairs(raised) do
            if not wanted[f] then
                local ok,done=pcall(change,f,prior)
                if (not ok or not done) and InCombatLockdown and InCombatLockdown() then
                    -- An addon may have secured a previously ordinary frame.
                    -- Retry its restore once, even if the map has closed.
                    frame:RegisterEvent("PLAYER_REGEN_ENABLED")
                else raised[f]=nil end
            end
        end
        for f in pairs(wanted) do
            if not raised[f] then pcall(change,f) end
        end
    end
end
local function layout(full)
    finishMove()
    finishSizing()
    fullscreen=full
    if frame:IsShown() then
        BazMapDB=BazMapDB or {}
        BazMapDB.fullscreen=full or nil
    end
    chatLayer:update(frame:IsShown())
    local width,height=UIParent:GetWidth(),UIParent:GetHeight()
    local minW,minH=min(480,width),min(300,height)
    if frame.SetResizeBounds then
        frame:SetResizeBounds(minW,minH,width,height)
    else
        frame:SetMinResize(minW,minH)
        frame:SetMaxResize(width,height)
    end
    local saved=windowBounds()
    local w=clamp(saved and saved.w or floor(width*.90),minW,width)
    local h=clamp(saved and saved.h or floor(height*.86),minH,height)
    local x=saved and clamp(saved.x,0,1) or .5
    local y=saved and clamp(saved.y,0,1) or .5
    frame:ClearAllPoints()
    frame:SetSize(w,h)
    frame:SetPoint("BOTTOMLEFT",UIParent,"BOTTOMLEFT",(width-w)*x,(height-h)*y)
    view:ClearAllPoints()
    chrome:SetShown(not full)
    layoutFooter(full)
    fullClose:SetShown(full or not chrome.CloseButton)
    windowControl:ClearAllPoints()
    local close=full and fullClose or chrome.CloseButton or fullClose
    local eye=app.defaultMapButton
    if eye then
        eye:ClearAllPoints()
        eye:SetPoint("RIGHT",close,"LEFT",0,0)
        eye:SetSize(close:GetWidth(),close:GetHeight())
    end
    windowControl:SetPoint("RIGHT",eye or close,"LEFT",0,0)
    windowControl:SetSize(close:GetWidth(),close:GetHeight())
    -- The stock look methods name the action, not the current window state.
    if full then windowControl:SetMinimizedLook() else windowControl:SetMaximizedLook() end
    if full then
        local bottom=atlas and footerHeight or 0
        view:SetPoint("TOPLEFT",UIParent,"TOPLEFT",0,-headerHeight)
        view:SetPoint("BOTTOMRIGHT",UIParent,"BOTTOMRIGHT",0,bottom)
        resizeView(width,height-headerHeight-bottom)
    else
        view:SetPoint("TOPLEFT",frame,"TOPLEFT",6,-22-headerHeight)
        view:SetPoint("BOTTOMRIGHT",frame,"BOTTOMRIGHT",-6,44)
        resizeView(w-12,h-windowTrim)
    end
end
function app.ResetWindow()
    finishMove()
    finishSizing()
    if BazMapDB then BazMapDB.window=nil end
    if frame:IsShown() then layout(fullscreen) end
end
windowControl:SetOnMaximizedCallback(function() layout(true) end)
windowControl:SetOnMinimizedCallback(function() layout(false) end)
local resetButton=button("Reset",atlas and 51 or -35,70,reset)
local menu,jump
-- Local viewer links use projected map widths on both axes. They work on
-- open water and repaired terrain with no client zone or elevation lookup.
local function copyView(dx,dy)
    if nav.floors and nav.floors.active then
        print("BazMap • Return to the terrain map before copying a view.")
        return
    end
    local u,v=cx+dx/scale,cy+dy/scale
    if not onMap(u,v) then
        print("BazMap • Choose a spot inside the map.")
        return
    end
    local key=combined and "azeroth" or "zephras"
    local version=tostring(app.host and app.host.version or "dev")
    if not version:match("^%d+$") then version="dev" end
    local link=string.format("http://127.0.0.1:8795/#%s/view/%s/%.8f/%.8f/%.3f/%.2f/%.2f/%.8f/%.8f",
        key,version,cx,cy,scale,W,H,u,v)
    local title=string.format("%s  •  %s  •  %.1fx",combined and "Azeroth" or map.name,version,scale/minimumScale())
    nav:report(link,title,dx<0 and "TOPRIGHT" or "TOPLEFT")
end
local function frameTram()
    chart(atlas.east)
    reset()
    if not tram:bind(layers) then return false end
    cx,cy=tram:project(-20.45,1250)
    scale=clamp(min(H*.82/tram.dy,W*.80/(math.abs(tram.dx)+.22*tram.dy+256*tram.unit)),minimumScale(),maximumScale())
    cutaway.fitScale=scale
    goal=scale
    draw()
    return true
end
local function centerPlayer(keepZoom,sampled)
    steps:clear()
    tapX=nil
    if not sampled then refreshPlayer() end
    if player.inTram and not player.tram then return frameTram() end
    if not player.data and not player.tram then drawPlayer();return false end
    if not playerPoint() then
        -- Zephras and Azeroth use different projection scales.
        keepZoom=false
        chart(player.tram and atlas.east or player.data)
        markX,markY=nil,nil
    end
    local x,y,part=playerPoint()
    if not x then return false end
    preferredZone=player.zone
    following=setting("followPlayer",true)
    anchorX,dragX=nil,nil
    cx,cy=x,y
    if not keepZoom then
        -- Frame roughly the same distance in yards on every display and continent.
        local city=player.zone and player.zone>=1453 and player.zone<=1458
        local extent=(player.tram and 440 or atlas and player.data==atlas.forge and 320 or city and 680 or 1250)/setting("openingZoom",1)
        local worldWidth=part.data.size*yard/part.width
        scale=clamp(min(H,W/1.5)*worldWidth/extent,minimumScale(),maximumScale())
    end
    goal=scale
    draw()
    return true
end
-- Save the visible field relative to the fitted chart. A fullscreen overview
-- should remain an overview when it reopens in a much narrower window.
local function rememberView()
    if not atlas or not W or not H or W<=0 or H<=0 then return end
    if type(BazMapCharacter)~="table" then BazMapCharacter={} end
    local focus=fittedContinent()
    BazMapCharacter.camera={version=1,chart=combined and "world" or "isle",
        x=cx,y=cy,zoom=scale/minimumScale(),zone=preferredZone,continent=focus and focus[2]}
end
local function restoreView(mode)
    local c=type(BazMapCharacter)=="table" and BazMapCharacter.camera
    if type(c)~="table" or c.version~=1 or not finite(c.x) or not finite(c.y)
        or not finite(c.zoom) or c.zoom<.99999 or c.zoom>10000 then return end
    local data=c.chart=="world" and atlas.east or c.chart=="forge" and atlas.forge or c.chart=="isle" and atlas.isle
    if not data or c.x<0 or c.x>1 or c.y<0 or c.y>(data==atlas.east and 43/68 or data.aspect) then return end
    chart(data)
    local x0,y0,zoom=c.x,c.y,c.zoom*minimumScale()
    if data==atlas.forge then
        -- Old cameras already include the floor pitch. Apply only the
        -- gate offset and ratio of chart widths, exactly once.
        x0,y0=cutaway.x+x0*cutaway.width,cutaway.y+y0*cutaway.width
        zoom=c.zoom*min(W,H)/cutaway.width
    end
    scale=clamp(zoom,minimumScale(),maximumScale())
    if mode=="zoom" then return centerPlayer(true,true) end
    local focus=c.chart=="world" and (c.continent=="kalimdor" and west or c.continent=="ek" and east)
    if focus then scale,x0,y0=placeScale(focus),focus[3],focus[4] end
    if mode=="visible" then
        local x,y=playerPoint()
        local margin=setting("arrowSize",40)*.5+3
        if not x or math.abs(x-x0)*scale>W/2-margin or math.abs(y-y0)*scale>H/2-margin then return end
    end
    pauseFollow()
    cx,cy,goal=x0,y0,scale
    book:load()
    local region=book.byID[c.zone]
    preferredZone=region and partFor(region.data) and region.id or nil
    draw()
    return true
end
local function zoneFrame(r,part,x,y)
    -- The projected north and south edges vary with terrain elevation.
    -- Sample the rectangle and include the actual character on its boundary.
    local left,top,bottom,right=x,y,y,x
    local pad=r.data.flat and 0 or r.data.pad/r.data.cells
    for i=0,8 do
        for j=0,8 do
            local u,v=book:point(r.id,i/8,j/8)
            local a,d=imagePoint(part,clamp(u,0,1),clamp(v,-pad,r.data.aspect+pad))
            d=clamp(d,part.y,part.y+part.width*r.data.aspect)
            left,top,bottom,right=min(left,a),min(top,d),max(bottom,d),max(right,a)
        end
    end
    local gap=(setting("arrowSize",40) or 40)+16
    local fit=min((W-gap)/max(.0001,right-left),(H-gap)/max(.0001,bottom-top))
    return (left+right)/2,(top+bottom)/2,clamp(fit,minimumScale(),maximumScale())
end
local function fitZone()
    if not player.data then return end
    book:load()
    local r=book.byID[player.zone]
    if not r or r.data~=player.data then return end
    chart(r.data)
    local x,y,part=playerPoint()
    if not x then return end
    pauseFollow()
    preferredZone=r.id
    cx,cy,scale=zoneFrame(r,part,x,y)
    goal=scale
    draw()
    return true
end
local requestedPlan
local function openView()
    checkTram()
    refreshPlayer()
    local mode=setting("openView","player")
    if atlas then
        -- Keep the last outdoor camera beneath a static plan. Inside a
        -- dungeon there may be no point on the surface to center on.
        if requestedPlan and restoreView("last") then return end
        if mode=="zone" and fitZone() then return end
        if (mode=="visible" or mode=="last" or mode=="zoom") and restoreView(mode) then return end
    end
    if mode~="world" and centerPlayer(false,true) then return end
    if atlas then chart(atlas.east) end
    reset()
end
local function showMap(checkInstance,checkCave)
    local plan=checkInstance and nav and app.CurrentPlan and app.CurrentPlan()
    if not plan and checkCave and nav and app.CurrentCave then plan=app.CurrentCave() end
    requestedPlan=plan
    frame:Show()
    requestedPlan=nil
    if plan then return nav:currentPlan(plan) end
end
local function findMe(keepZoom)
    if showMap(true,not keepZoom) then return end
    if menu then menu:Hide() end
    if nav then nav:close(true) end
    if not centerPlayer(keepZoom) then print("BazMap • Player location unavailable on this map.") end
end
if atlas then
    header:EnableMouse(true)
    local maps=button("Maps",-34,79,function(self,which)
        if which=="RightButton" then return copyView(0,0) end
        if GameTooltip:IsOwned(self) then GameTooltip:Hide() end
        if menu:IsShown() then menu:Hide();return end
        nav:close()
        menu:open(self)
    end)
    maps:RegisterForClicks("RightButtonUp","LeftButtonUp")
    maps:SetScript("OnEnter",function(self)
        GameTooltip:SetOwner(self,"ANCHOR_TOP")
        GameTooltip:SetText("Maps")
        GameTooltip:AddLine("Browse continents, zones and cities.",1,1,1)
        GameTooltip:AddLine("Right-click to copy this view for the local web viewer.",1,.82,0,true)
        GameTooltip:AddLine("Ctrl-Shift-click the map to mark a specific spot.",1,1,1,true)
        GameTooltip:Show()
    end)
    maps:SetScript("OnLeave",function() if GameTooltip:IsOwned(maps) then GameTooltip:Hide() end end)
    local locate=button("Find Me",-121,81,function(_,which)
        if which=="RightButton" then return nav:search("hearthstone") end
        findMe(IsShiftKeyDown and IsShiftKeyDown())
    end)
    locate:RegisterForClicks("RightButtonUp","LeftButtonUp")
    locate:SetScript("OnEnter",function(self)
        GameTooltip:SetOwner(self,"ANCHOR_TOP")
        local plan=app.CurrentPlan and app.CurrentPlan() or app.CurrentCave and app.CurrentCave()
        if plan then
            GameTooltip:SetText(plan.name)
            if plan.cavePages then
                GameTooltip:AddLine("Show your cave chart and position when available.",1,.82,0,true)
                GameTooltip:AddLine("Shift-click to stay on the surface map.",1,1,1,true)
            else
                GameTooltip:AddLine("Open a static plan of this instance. No live player position.",1,.82,0,true)
            end
            GameTooltip:AddLine("Right-click to find your Hearthstone destination.",1,1,1,true)
            GameTooltip:Show()
            return
        end
        GameTooltip:SetText(following and "Following your character" or "Center on your character")
        GameTooltip:AddLine("Shift-click to keep this zoom on the same map.",1,.82,0,true)
        GameTooltip:AddLine("Right-click to find your Hearthstone destination.",1,1,1,true)
        if setting("followPlayer",true) then
            GameTooltip:AddLine("Pan to pause following. Click Find Me to resume.",1,1,1,true)
        end
        if player.data then
            local info=C_Map.GetMapInfo(player.zone)
            GameTooltip:AddLine(string.format("%s   %.2f, %.2f",info and info.name or "Player",player.x*100,player.y*100),1,.82,0)
        end
        GameTooltip:Show()
    end)
    locate:SetScript("OnLeave",function() GameTooltip:Hide() end)
    status:SetPoint("RIGHT",locate,"LEFT",-8,0)
    local places={
        {"Azeroth","world"}, west, east,
        {"The Maelstrom","maelstrom",.513,.54*43/68,1/3.95,.226},
        {"Stormwind City","stormwind",(47+7-750/yard)/68,(7+17+(.866*(-10*yard+8750)-20)/yard)/68,.054,.035},
        {"The Drowned City","drowned",(47+7-2765/yard)/68,(7+17+(.866*(-10*yard+13290)+30)/yard)/68,.043,.023},
        {"Elwynn Forest","elwynn",54/68,30/68,8/68,6/68},
        {"Zephras Isle","zephras"}
    }
    jump=function(key)
        if key=="ironforge" then
            frame:Show()
            menu:Hide()
            chart(atlas.east)
            reset()
            preferredZone=atlas.forge.zone
            cx,cy=imagePoint(cutaway,.5,.5)
            scale=clamp(min(W,H)*1.08/cutaway.width,minimumScale(),maximumScale())
            goal=scale
            draw()
            return true
        end
        for _,p in ipairs(places) do
            if p[2]==key then
                frame:Show()
                menu:Hide()
                chart(key=="zephras" and atlas.isle or atlas.east)
                reset()
                if p[3] then
                    cx,cy=p[3],p[4]
                    scale=placeScale(p)
                    goal=scale
                    draw()
                end
                return true
            end
        end
    end
    -- BazLib returns a native menu proxy. The client can close and reuse it
    -- on escape, outside clicks or when another addon opens a menu.
    menu={}
    function menu:IsShown()
        return self.active and self.active:IsShown()
    end
    function menu:Hide()
        if self.active then self.active:Close() end
    end
    local hooked=setmetatable({},{__mode="k"})
    function menu:open(owner)
        local ok,popup=app.windowHost:OpenContextMenu(owner,function(_,root)
            nav:mapMenu(root)
            if app.NewExplorer or sketch then root:CreateDivider() end
            if app.NewExplorer then root:CreateButton("Explore",function() nav:search("explore") end) end
            if sketch then root:CreateButton("Draw",function() sketch:start() end) end
        end)
        if not ok then return end
        self.active=popup
        if popup and not hooked[popup] then
            hooked[popup]=true
            popup:HookScript("OnHide",function(f)
                if menu.active==f then menu.active=nil end
            end)
        end
    end
    if app.NewSketch and view.CreateLine then
        sketch=app.NewSketch(view,draw)
        function sketch:start(pin)
            frame:Show()
            menu:Hide()
            nav:close(true)
            pauseFollow()
            dragX,anchorX,tapX,goal=nil,nil,nil,scale
            self:open(pin)
        end
    end
    nav=app.NewNavigation(view,book,places,{
        sketch=sketch,ferry=ferry,
        header=header,footer=footer,status=status,locate=locate,player=player,cursor=cursor,
        zooming=function() return scale~=goal end,
        setting=setting,image=imagePoint,surface=surface,localPoint=localPoint,draw=draw,jump=jump,pause=pauseFollow,
        unitPoint=sampleUnit,refreshPlayer=refreshPlayer,rideTitle=setRideTitle,
        zone=function()
            return preferredZone or (not combined and map.zone) or (playerPoint() and player.zone)
        end,
        hideMenu=function()
            menu:Hide()
            if sketch and sketch.active then sketch:close();draw() end
        end,
        -- Only pan if a compact viewport has no space on any side of the pin.
        reveal=function(data,width,height,u,v)
            local part=partFor(data)
            if not part then return end
            local x,y=imagePoint(part,u,v)
            local px,py=(x-cx)*scale+W*.5,(y-cy)*scale+H*.5
            if px+width+30<=W or px>=width+30 or py+height+22<=H or py>=height+46 then return end
            local half=min(.5,W/(2*scale))
            local shift=(width+32-W*.5)/scale
            local left,right=x-shift,x+shift
            if left>=half and (px>=W*.5 or right>1-half) then cx=left
            elseif right<=1-half then cx=right
            else return end
            pauseFollow()
            goal,anchorX,dragX=scale,nil,nil
        end,
        fitFlight=function(plan)
            pauseFollow()
            chart(plan.data)
            anchorX,dragX,markX,markY,preferredZone=nil,nil,nil,nil,nil
            frameFlight(plan)
        end,
        go=function(data,u,v,id,extent)
            pauseFollow()
            chart(data)
            local part=partFor(data)
            cx,cy=imagePoint(part,u,v)
            markX,markY,dragX,anchorX=nil,nil,nil,nil
            preferredZone=id
            scale=clamp(min(H,W/1.5)*data.size*yard/(part.width*extent),minimumScale(),maximumScale())
            goal=scale
            draw()
        end,
    })
else
    status:SetPoint("RIGHT",resetButton,"LEFT",-10,0)
end
-- Only adjust this window. A hidden steering cursor can sit over the map
-- even as the player is looking around. Keep open controls fully readable.
local opacity,alpha,untilSpeed,running=1,1,0,false
local function restoreOpacity()
    untilSpeed,running=0,false
    if alpha~=1 then alpha=1;frame:SetAlpha(1) end
end
local function configureOpacity()
    local value=setting("movingOpacity",1)
    opacity=type(value)=="number" and clamp(value,.4,1) or 1
    restoreOpacity()
end
local function isRunning()
    local speed=GetUnitSpeed and GetUnitSpeed("player")
    if readable(speed) and type(speed)=="number" then return speed>0 end
    local active=IsPlayerMoving and IsPlayerMoving()
    return readable(active) and active==true
end
local function updateOpacity(dt)
    if moving or sizing or dragX or (menu and menu:IsShown()) or (nav and nav:reading())
        or (frame:IsMouseOver() and not (IsMouselooking and IsMouselooking())) then
        restoreOpacity()
        return
    end
    untilSpeed=untilSpeed-dt
    if untilSpeed<=0 then
        untilSpeed=.1
        local ok,result=pcall(isRunning)
        running=ok and result
    end
    local target=running and opacity or 1
    if alpha==target then return end
    if alpha>target then alpha=max(target,alpha-2.5*dt)
    else alpha=min(target,alpha+5*dt) end
    frame:SetAlpha(alpha)
end
frame:SetScript("OnHide",function()
    steps:clear()
    if cutaway then cutaway.fitScale=nil end
    clearCity()
    chatLayer:update(false)
    restoreOpacity()
    finishMove()
    finishSizing()
    rememberView()
    if nav then nav:close(true);nav:updateLayers(true);menu:Hide();releaseStorm();releaseOcean() end
    if ferry then ferry:close() end
    if tram then tram:close() end
    if nav and nav.group then nav.group:clear() end
    if nav and nav.quests then nav.quests:clear() end
    if nav and nav.people then nav.people:clear() end
end)
titleHit:SetScript("OnDoubleClick",function(_,which)
    if which=="LeftButton" then layout(true) end
end)
if header then
    header:SetScript("OnDoubleClick",function(_,which)
        if fullscreen and which=="LeftButton" then layout(false) end
    end)
end
local function zoomAt(delta,x,y)
    anchorX,anchorY=x,y
    if following then anchorX,anchorY=0,0 end
    originX,originY=cx+anchorX/scale,cy+anchorY/scale
    if not onMap(originX,originY) then anchorX=nil end
    goal=clamp(goal*1.26^delta,minimumScale(),maximumScale())
    -- Ease back to the whole world on the last outward wheel step.
    if combined and goal==minimumScale() and scale>goal then
        pauseFollow()
        local span=1/goal-1/scale
        anchorX,anchorY=(cx-.5)/span,(cy-aspect/2)/span
        originX,originY=cx+anchorX/scale,cy+anchorY/scale
    end
end
view:SetScript("OnMouseWheel",function(_,delta)
    if sketch and sketch.drawing then return end
    tapX=nil
    steps:clear()
    zoomAt(delta,cursor())
end)
-- Use the same easing as the wheel. Solve for the anchor that finishes
-- with the selected destination at the center, even when its label is offset.
function steps:move(x,y,z,id)
    pauseFollow()
    preferredZone=id
    goal=z
    if math.abs(z-scale)<.25 then
        cx,cy,scale,anchorX=x,y,z,nil
        draw()
        return
    end
    local span=1/scale-1/z
    anchorX,anchorY=(x-cx)/span,(y-cy)/span
    originX,originY=cx+anchorX/scale,cy+anchorY/scale
end
local function zoomPlace(p)
    local x,y,z,id
    if type(p)=="string" then
        local land=p=="ek" and east or west
        x,y,z=land[3],land[4],placeScale(land)
        if z<=scale then return end
    else
        local part=partFor(p.data)
        if not part then return end
        if not p.kind then
            id=p.id
            local u,v=book:point(id,.5,.5)
            x,y,z=zoneFrame(p,part,imagePoint(part,u,v))
            if z<=scale*1.01 then
                if scale<maximumScale() then steps:push() end
                pauseFollow()
                return zoomAt(3,tapX,tapY)
            end
        else
            id=p.region and p.region.id
            if p.kind=="City" and id==1455 then
                x,y=imagePoint(cutaway,.5,.5)
                z=min(W,H)*1.08/cutaway.width
            else
                x,y=imagePoint(part,p.u,p.v)
                local yards=p.kind=="City" and 1400 or p.kind=="District" and 245 or 600
                z=min(H,W/1.5)*p.data.size*yard/(part.width*yards)
            end
            z=min(maximumScale(),max(scale*1.5,z))
        end
    end
    if z>scale then steps:push() end
    steps:move(x,y,z,id)
end
local function cursorZone()
    local data,n,w=mapPoint(cursor())
    if data then
        local ok,r,x,y,estimated,parent,mapX,mapY=pcall(book.locate,book,data,n,w,preferredZone)
        if ok then return r,x,y,estimated,parent,mapX,mapY end
    end
end
view:SetScript("OnMouseDown",function(_,which)
    tapX,tapTarget=nil,nil
    if sketch and sketch.active then
        if which=="RightButton" and panLocked() then sketch:cancel();return end
        anchorX,goal=nil,scale
        if which=="LeftButton" then sketch:begin(cursor())
        elseif which=="RightButton" then
            sketch:cancel()
            sketch.panX,sketch.panY=cursor()
            sketch.panning=true
        end
        return
    end
    if which=="MiddleButton" and setting("middleFind",false) then findMe(true);return end
    if menu then menu:Hide() end
    if nav then
        if which=="LeftButton" and IsShiftKeyDown and IsShiftKeyDown() and IsControlKeyDown and IsControlKeyDown() then
            return copyView(cursor())
        end
        if nav:closeLayers() then return end
        if which=="LeftButton" and nav:selectFlight(cursor()) then return end
        if which=="LeftButton" then
            local target,fromGlow=nav:zoomTarget(cursor())
            -- The cursor can cross a border between hover samples.
            if target and (not fromGlow or cursorZone()==target) then tapTarget=target end
        end
        nav:close()
        if which=="LeftButton" then
            if IsShiftKeyDown and IsShiftKeyDown() then
                pauseFollow()
                dragX,anchorX,goal=nil,nil,scale
                -- An estimated zone name does not change the clicked point.
                local r,x,y=cursorZone()
                nav:drop(r,x,y)
                return
            end
            if nav:click(cursor()) then pauseFollow();return end
        end
    end
    if which=="RightButton" then
        if setting("zoomBack",true)~=false then
            local previous=table.remove(steps)
            if previous then
                steps:move(previous.x,previous.y,previous.scale,previous.zone)
            elseif goal>minimumScale() then
                pauseFollow()
                zoomAt(-3,cursor())
            end
        end
    elseif which=="LeftButton" then
        -- Preserve click gestures and suppress hover while held, but
        -- don't interrupt the last wheel step into or out of the overview.
        if panLocked() and goal~=scale then return end
        goal,anchorX=scale,nil
        dragX,dragY=cursor()
        if tapTarget or setting("clickZoom",false) then tapX,tapY=dragX,dragY end
    end
end)
view:SetScript("OnMouseUp",function(_,which)
    if sketch and sketch.active then
        if which=="RightButton" then sketch.panning=nil
        elseif sketch.drawing then
            local x,y=cursor()
            sketch:move(0,x,y,true)
        end
        return
    end
    if which and which~="LeftButton" then return end
    if tapX and dragX then
        local x,y=cursor()
        if math.abs(x-tapX)<=3 and math.abs(y-tapY)<=3 then
            if tapTarget then zoomPlace(tapTarget)
            else steps:clear();pauseFollow();zoomAt(3,tapX,tapY) end
        end
        tapX=nil
    end
    dragX=nil
end)
local function showCoords(data,zone,n,w)
    if not zone then return end
    local id,pos=C_Map.GetMapPosFromWorldPos(data.instance,CreateVector2D(n,w),zone)
    if id==zone and pos then
        local u,v=pos:GetXY()
        if inside(u,v) then
            status:SetFormattedText("%s   |cffffd100%.2f, %.2f|r",C_Map.GetMapInfo(id).name,u*100,v*100)
            return true
        end
    end
end
local function readout()
    if nav then
        local r,x,y,estimated,parent,mapX,mapY
        if view:IsMouseOver() then
            r,x,y,estimated,parent,mapX,mapY=cursorZone()
            if not dragX and not menu:IsShown() and not (sketch and sketch.active) then nav:hover(cursor()) else nav:hover() end
            if dragX or menu:IsShown() or sizing or scale~=goal then parent=nil end
        else nav:hover() end
        return nav:readout(player,r,x,y,estimated,parent,mapX,mapY)
    end
    if fullscreen then return end
    if view:IsMouseOver() then
        local data,n,w=mapPoint(cursor())
        if data then
            local first,second=data.city,data.zone
            if preferredZone==data.zone then first,second=second,first end
            if showCoords(data,first,n,w) or showCoords(data,second,n,w) then return end
        end
    end
    status:SetText("Drag to pan   •   Scroll to zoom")
end
local elapsed=0
frame:SetScript("OnUpdate",function(_,dt)
    chatLayer:update(true,dt)
    if (sizing or moving) and not IsMouseButtonDown("LeftButton") then finishMove();finishSizing() end
    if opacity<1 then updateOpacity(dt) end
    if nav and nav.flightStamp~=app.flights.stamp then
        -- Only the start and end of a fullscreen ride change header space.
        if nav:updateFlight(fullscreen,W) then draw() end
    end
    if nav and nav.floors and nav.floors.active then
        if nav.floors.live then nav.floors:tick(dt) end
        if perf.enabled then perf:tick(dt) end
        return
    end
    animate(dt)
    if ferry and ferry.enabled then
        local start=perf.enabled and perf.clock()
        ferry:tick(dt)
        if start then
            local stop=perf.clock()
            if stop and stop>=start then
                perf.shipCalls=perf.shipCalls+1
                perf.shipMS=perf.shipMS+stop-start
                perf.shipPeak=max(perf.shipPeak,stop-start)
            end
        end
    end
    if nav and nav.quests then nav.quests:tick(dt) end
    local dirty=false
    if maskWait and maskWait<3 then
        maskWait=maskWait+dt
        if floorMask:IsObjectLoaded() then dirty=true end
    end
    if sketch and sketch.active then
        if sketch.drawing then
            local x,y=cursor()
            sketch:move(dt,x,y,not IsMouseButtonDown("LeftButton"))
        elseif sketch.panning then
            if not panLocked() and IsMouseButtonDown("RightButton") then
                local x,y=cursor()
                if x~=sketch.panX or y~=sketch.panY then
                    cx,cy=cx+(sketch.panX-x)/scale,cy+(sketch.panY-y)/scale
                    sketch.panX,sketch.panY=x,y
                    dirty=true
                end
            else sketch.panning=nil end
        end
    end
    if dragX then
        if IsMouseButtonDown("LeftButton") then
            local x,y=cursor()
            if tapX and math.abs(x-tapX)<=3 and math.abs(y-tapY)<=3 then
                x,y=dragX,dragY
            end
            if x~=dragX or y~=dragY then
                tapX=nil
                if not panLocked() then
                    steps:clear()
                    pauseFollow()
                    cx=cx+(dragX-x)/scale
                    cy=cy+(dragY-y)/scale
                    dirty=true
                end
            end
            dragX,dragY=x,y
        else dragX=nil end
    end
    if scale~=goal then
        scale=scale+(goal-scale)*(1-math.exp(-dt*16))
        if math.abs(goal-scale)<.25 then scale=goal end
        if anchorX then
            cx,cy=originX-anchorX/scale,originY-anchorY/scale
        end
        dirty=true
    end
    if dirty then draw() end
    if nav and nav.group and dt>0 then nav.group:tick(dt) end
    elapsed=elapsed+dt
    if elapsed>=.05 then
        elapsed=elapsed%.05
        refreshPlayer()
        if following and (player.data or player.tram) and not dragX then
            local x,y=playerPoint()
            if not x then
                centerPlayer()
            else
                x,y=boundedCenter(x,y)
            end
            if x and (x~=cx or y~=cy) then
                cx,cy=x,y
                preferredZone=player.zone
                anchorX=nil
                draw()
            end
        end
        drawPlayer()
        readout()
    end
    if tram and tram.active then tram:tick() end
    if perf.enabled then perf:tick(dt) end
end)
frame:RegisterEvent("DISPLAY_SIZE_CHANGED")
frame:RegisterEvent("UI_SCALE_CHANGED")
frame:RegisterEvent("PLAYER_LOGOUT")
frame:RegisterEvent("PLAYER_DEAD")
frame:RegisterEvent("PLAYER_ALIVE")
frame:RegisterEvent("PLAYER_UNGHOST")
if nav then frame:RegisterEvent("PLAYER_ENTERING_WORLD") end
if nav then pcall(frame.RegisterEvent,frame,"HEARTHSTONE_BOUND") end
if nav and nav.group then frame:RegisterEvent("GROUP_ROSTER_UPDATE") end
frame:SetScript("OnEvent",function(_,event)
    if event=="PLAYER_DEAD" or event=="PLAYER_ALIVE" or event=="PLAYER_UNGHOST" then
        corpse:update(event)
        if frame:IsShown() then drawPlayer() end
        return
    end
    if event=="PLAYER_REGEN_ENABLED" then
        frame:UnregisterEvent(event)
        chatLayer:update(frame:IsShown())
        return
    end
    if event=="HEARTHSTONE_BOUND" and nav then
        nav:bound()
        return
    end
    if not frame:IsShown() then return end
    if event=="GROUP_ROSTER_UPDATE" then
        if nav.group and not (nav.floors and nav.floors.active) then
            nav.group:tick(0)
            drawPlayer()
            readout()
        end
        return
    end
    if event=="PLAYER_ENTERING_WORLD" then
        local wasTram=player.inTram
        checkTram()
        refreshPlayer()
        nav:leaveInstance()
        if frame:IsShown() and (player.inTram or wasTram) then
            if not following or not centerPlayer(false,true) then draw() end
        end
        if nav.group then nav.group:tick(0);drawPlayer() end
        return
    end
    if event=="PLAYER_LOGOUT" then rememberView() else layout(fullscreen) end
end)
frame:SetScript("OnShow",function()
    local start=perf.enabled and perf.clock()
    configureOpacity()
    configureBrightness()
    W=nil
    layout(BazMapDB and BazMapDB.fullscreen==true or false)
    markX,markY=nil,nil
    openView()
    readout()
    if perf.enabled then
        local finish=perf.clock()
        perf.openMS=start and finish and finish>=start and finish-start or nil
    end
end)
if atlas then
    local stock=CreateFrame("Button",nil,frame)
    stock:SetFrameLevel(windowControl:GetFrameLevel())
    -- Use the copper sheet directly. The character-select atlas names
    -- aren't reliably available in the in-game UI.
    local function Tile(texture,x,y,width)
        -- Trim the eye's extra shadow so its copper rim matches the X.
        x,y=x+4,y+8
        texture:SetAllPoints(stock)
        texture:SetTexCoord(x/width,(x+117)/width,y/512,(y+119)/512)
    end
    local copper=8064267
    stock:SetNormalTexture(copper)
    stock:SetPushedTexture(copper)
    stock:SetDisabledTexture(copper)
    Tile(stock:GetNormalTexture(),261,131,512)
    Tile(stock:GetPushedTexture(),261,261,512)
    Tile(stock:GetDisabledTexture(),131,261,512)
    stock:SetHighlightTexture(5933889,"ADD")
    Tile(stock:GetHighlightTexture(),391,131,1024)
    app.defaultMapButton=stock
    local function leave()
        if GameTooltip:IsOwned(stock) then GameTooltip:Hide() end
    end
    stock:SetScript("OnEnter",function(self)
        GameTooltip:SetOwner(self,"ANCHOR_LEFT")
        GameTooltip:SetText("Default Map")
        GameTooltip:AddLine("Open the game's world map.",1,1,1)
        GameTooltip:Show()
    end)
    stock:SetScript("OnLeave",leave)
    stock:SetScript("OnHide",leave)
    local hooked
    stock:SetScript("OnClick",function()
        leave()
        if not (WorldMapFrame and WorldMapFrame:IsShown()) then
            local open=ToggleWorldMap or (C_Map and C_Map.OpenWorldMap)
            if not open or not pcall(open) or not (WorldMapFrame and WorldMapFrame:IsShown()) then
                print("BazMap - The default map could not be opened.")
                return
            end
        end
        -- Once the player closes it, a later stock map belongs to its own opener.
        if hooked~=WorldMapFrame then
            hooked=WorldMapFrame
            hooked:HookScript("OnHide",function(self)
                if app.openedDefault==self then app.openedDefault=nil end
            end)
        end
        app.openedDefault=WorldMapFrame
        frame:Hide()
    end)
end
SLASH_BAZMAP1="/bazmap"
local function toggleMap()
    if frame:IsShown() then frame:SetShown(false);return end
    local stock=app.openedDefault
    if stock and stock:IsShown() then
        if not pcall(HideUIPanel,stock) or stock:IsShown() then
            print("BazMap - Close the default map first.")
            return
        end
    end
    app.openedDefault=nil
    showMap(nav and setting("openInstance",false),nav and setting("openCave",false))
end
-- Only offer M as a fallback. Leave saved bindings and other owners alone.
local toggleKey=CreateFrame("Button","BazMapToggleKey",UIParent)
toggleKey:SetSize(1,1)
toggleKey:SetPoint("BOTTOMLEFT",UIParent,"BOTTOMLEFT")
toggleKey:SetAlpha(0)
toggleKey:EnableMouse(false)
toggleKey:RegisterForClicks("LeftButtonUp")
toggleKey:SetScript("OnClick",toggleMap)
local loggedIn,ownsM=false,false
function app.UpdateBinding()
    if not loggedIn then return end
    if InCombatLockdown() then
        toggleKey:RegisterEvent("PLAYER_REGEN_ENABLED")
        return
    end
    toggleKey:UnregisterEvent("PLAYER_REGEN_ENABLED")
    local custom=GetBindingKey and GetBindingKey("BAZMAP_TOGGLE")
    local action=GetBindingAction and GetBindingAction("M",false)
    local want=setting("useMapKey",true)~=false and (not custom or custom=="")
        and (not action or action=="" or action=="TOGGLEWORLDMAP")
    -- Only release our fallback if the saved key actually opens the live map.
    -- Keep the last state while the client is still resolving the instance.
    if want and action=="TOGGLEWORLDMAP" and setting("nativeMatchMap",true)~=false and IsInInstance then
        local ok,inside,kind=pcall(IsInInstance)
        if not ok or not readable(inside) or (inside and not readable(kind)) then return end
        if inside and (kind=="pvp" or kind=="arena") then want=false end
    end
    if ownsM==want then return end
    -- Override changes may themselves cause a binding update.
    ownsM=want
    if want then SetOverrideBindingClick(toggleKey,true,"M","BazMapToggleKey","LeftButton")
    else ClearOverrideBindings(toggleKey) end
end
toggleKey:RegisterEvent("PLAYER_LOGIN")
toggleKey:RegisterEvent("UPDATE_BINDINGS")
toggleKey:RegisterEvent("PLAYER_ENTERING_WORLD")
toggleKey:RegisterEvent("ZONE_CHANGED_NEW_AREA")
toggleKey:SetScript("OnEvent",function(_,event)
    if event=="PLAYER_LOGIN" then loggedIn=true end
    app.UpdateBinding()
end)
local function pinHere()
    if IsInInstance then
        local ok,insideInstance=pcall(IsInInstance)
        if not ok or not readable(insideInstance) or insideInstance then
            print("BazMap • Open a surface map outside the instance to pin your position.")
            return
        end
    end
    refreshPlayer()
    book:load()
    local r=player.data and book.byID[player.zone]
    if not r or r.data~=player.data then
        print("BazMap • Your position is unavailable on this map.")
        return
    end
    local x,y=player.x,player.y
    local label
    if GetSubZoneText then
        local ok,name=pcall(GetSubZoneText)
        if ok and readable(name) and type(name)=="string" and name~=r.name
            and name:find("%S") and not name:find("[|%c]") then label=name end
    end
    frame:Show()
    menu:Hide()
    nav:close()
    markX,markY=nil,nil
    if not centerPlayer(true,true) then return end
    pauseFollow()
    nav:drop(r,x,y,label)
end
function app.MapCommand(msg)
    if msg=="" then toggleMap();return end
    if msg:lower()=="me" then
        findMe()
        return
    end
    if jump and jump(msg:lower()) then return end
    if nav then
        local command=msg:lower()
        if command=="tram" and tram then
            frame:Show()
            menu:Hide()
            nav:close(true)
            nav:showTram()
            if not frameTram() then print("BazMap - Tram entrance coordinates unavailable.") end
            return
        end
        if ferry and (command=="ship" or command:find("^ship%s")) then
            local mode=command:sub(5):match("^%s*(.-)%s*$")
            if app.timetable.command(mode,player,refreshPlayer) then return end
            if mode=="off" or mode=="live" then
                ferry:close()
                if app.host then app.host:Set("shipEstimates",mode=="live")
                else ferry.off=mode=="off" end
                if frame:IsShown() then draw() end
                return
            end
            if mode=="" then mode="auberdine" end
            if mode~="world" and mode~="auberdine" and mode~="stormwind" then
                print("BazMap • /bazmap ship [auberdine | stormwind | world | live | off | next | routes | arrive | depart | times | replay | offset | undo]")
                return
            end
            frame:Show()
            menu:Hide()
            nav:close(true)
            chart(atlas.west)
            local x,y=ferry:start(layers,mode)
            reset()
            if mode~="world" then
                scale=min(maximumScale(),W*48,H*84)
                goal=scale
                cx,cy=x-W*.12/scale,y+H*.12/scale
                draw()
            end
            return
        end
        if command=="tiles" or command:find("^tiles%s") then
            local mode=command:sub(6):match("^%s*(.-)%s*$")
            if mode=="" then pools.inspect=not pools.inspect
            elseif mode=="on" or mode=="off" then pools.inspect=mode=="on"
            else print("BazMap • /bazmap tiles [on | off]");return end
            if pools.inspect then
                print("BazMap • Tile borders on. Cyan = SD, gold = HD.")
                frame:Show()
                draw()
            else
                for _,pool in ipairs(pools) do
                    for _,tile in ipairs(pool) do hideTileEdges(tile) end
                end
                print("BazMap • Tile borders off.")
            end
            return
        end
        if command=="questprobe" and nav.quests then return nav.quests:probeArea() end
        if command=="zoom" or command:find("^zoom%s") then
            return zoomCommand(command:sub(5):match("^%s*(.-)%s*$"))
        end
        if command=="perf" or command:find("^perf%s") then
            perf:command(command:sub(5):match("^%s*(.-)%s*$"))
            return
        end
        if command=="draw" and sketch then return sketch:start() end
        if command=="pin" then pinHere();return end
        if command=="report" then frame:Show();copyView(0,0);return end
        if command=="hearth" or command=="hearthstone" then frame:Show();nav:search("hearthstone");return end
        if command=="pins" then frame:Show();nav:showPins(false);return end
        if command=="layers" or command=="quiet" then
            frame:Show()
            nav:toggleLayers(command=="quiet")
            return
        end
    end
    if nav and (msg:lower()=="nearby" or msg:lower():find("^nearby%s")) then
        frame:Show()
        nav:showPins(false,msg:sub(7):match("^%s*(.*)$"),true)
        return
    end
    if nav and (msg:lower()=="favorites" or msg:lower():find("^favorites%s")) then
        frame:Show()
        nav:showPins(true,msg:sub(10):match("^%s*(.*)$"))
        return
    end
    local search=msg:match("^find%s*(.*)$")
    if app.NewPeople and (msg:lower()=="online" or msg:lower():find("^online%s")) then search=msg end
    if app.NewExplorer and (msg:lower()=="explore" or msg:lower():find("^explore%s")) then search=msg end
    if nav and search then frame:Show();nav:search(search);return end
    local data,id,u,v
    if book then
        book:load()
        local r,x,y=book:coordinates(msg,atlas.east.zone)
        if r then
            data,id=r.data,r.id
            u,v=book:point(id,x,y)
        end
    else
        -- Standalone pilot builds have no regional atlas.
        data=map
        local pair=msg:gsub("^/way%s+","")
        local zone,p=pair:match("^#(%d+)%s+(.+)$")
        local name,x,y=(p or pair):match("^(.-)%s*([%d%.]+)[%s,]+([%d%.]+)")
        id=tonumber(zone) or data.zone
        if name and name~="" then
            local city=data.city and C_Map.GetMapInfo(data.city)
            local main=C_Map.GetMapInfo(data.zone)
            if city and (name:lower()==city.name:lower() or name:lower()=="stormwind") then id=data.city
            elseif not main or name:lower()~=main.name:lower() then id=-1 end
        end
        x,y=tonumber(x),tonumber(y)
        if x and y and x<=100 and y<=100 and (id==data.zone or id==data.city) then
            u,v=project(data,id,x/100,y/100)
        end
    end
    if not u then
        print("BazMap • Try /bazmap Elwynn Forest 42.5 65.1 or /bazmap Stormwind 62 70"); return
    end
    if not app.onTerrain(data,u,v) then print("BazMap • Outside the "..data.name.." preview.");return end
    frame:Show()
    if atlas then
        nav:close(true)
        menu:Hide()
        chart(data)
    end
    pauseFollow()
    preferredZone=id
    local part=partFor(data)
    cx,cy=imagePoint(part,u,v)
    markX,markY=cx,cy
    dragX,anchorX=nil,nil
    scale=min(max(scale,H*3/part.width),maximumScale());goal=scale;draw()
end
SlashCmdList.BAZMAP=app.MapCommand

function app.ApplySettings(resetLayers)
    chatLayer:update(frame:IsShown())
    configureOpacity()
    configureBrightness()
    tapX=nil
    if nav then nav:updateLayers(resetLayers==true) end
    if not setting("followPlayer",true) then pauseFollow() end
    local size=setting("arrowSize",40)
    arrow:SetSize(size,size)
    arrowShade:SetSize(size+5,size+5)
    playerDot:SetSize(size*.45,size*.45)
    if frame:IsShown() then
        local limit=maximumScale()
        if scale>limit then scale,anchorX=limit,nil end
        goal=min(goal,limit)
        draw()
    end
end
