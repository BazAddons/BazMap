local _,app=...
if not app.atlas then return end
-- Boarding points, access and ride estimates from Mapzeroth via BazGPS
-- (Mapzeroth-LICENSE.txt). Each point leads to the next, wrapping at the end.
-- Flight/sailing samples in north,west yards and Feralas moorings from
-- OpenMap Data/Forever/Places.lua (OpenMap-LICENSE.txt). Never infer a
-- continuous track through a loading screen or across separate charts.
local routes={
    {"Boat","AH",{"Booty Bay",1434,.259,.731,95},{"Ratchet",1413,.637,.387,95}},
    {"Zeppelin","H",{"Grom'gol",1434,.313,.301,95},{"Orgrimmar",1411,.507,.128,95}},
    {"Boat","A",{"Menethil Harbor",1437,.0509,.6351,155},{"Theramore",1445,.715,.5635,155}},
    {"Boat","A",{"Rut'theran Village",1438,.5488,.9671,65},{"Auberdine",1439,.3318,.4013,65}},
    {"Zeppelin","H",{"Grom'gol",1434,.316,.292,90},{"Undercity",1420,.619,.591,90}},
    {"Zeppelin","H",{"Orgrimmar",1411,.508,.137,120},{"Undercity",1420,.607,.588,120}},
    {"Boat","A",{"Feathermoon Stronghold",1444,nil,nil,nil,-4197.3,3286.6},{"Forgotten Coast",1444,nil,nil,nil,-4347.8,2444.4}},
    {"Boat","A",{"Auberdine",1439,.3237,.4381,65},{"Menethil Harbor",1437,.0464,.5716,135},{"Southshore",1424,.5053,.6975,75}},
    {"Boat","AH",{"Steamwheedle Port",1446,.6836,.2302,69},{"Powderfuse Port",2548,.8031,.5439,69}},
    {"Airship","A",{"Dalaran",1416,.1262,.5203,115},{"Zephras Isle",2521,.6581,.8341,115}},
    {"Airship","H",{"Skywatcher Plateau",1412,.343,.2576,140},{"Valanaar Harbor",2521,.5791,.8078,140}},
    {"Boat","A",{"Stormwind",1453,.2255,.5613,55},{"Auberdine",1439,.3077,.4101,55}},
    {"Tram","A",{"Stormwind",1453,.6903,.311},{"Ironforge",1455,.7641,.5123}},
}
local tracks={
    { { 1, { -1006, -3842, -935, -3918, -950, -3981, -1092, -4125, -1209, -4534, -1312, -4778, -1449, -4948, -1653, -5107, -1867, -5197 } }, { 0, { -14336, 1558, -14367, 1302, -14338, 1081, -14367, 867, -14343, 635, -14278, 583 } } },
    { { 0, { -12464, 232, -12565, 142, -12678, 177, -12730, 296, -12603, 1010 } }, { 1, { 1132, -5493, 1167, -5201, 1127, -4527, 1223, -4465, 1299, -4508, 1361, -4631 } } },
    { { 0, { -3905, -586, -3831, -529, -3790, -422, -3809, -232, -3999, 44, -4026, 376, -4008, 516 } }, { 1, { -4301, -5732, -4264, -4823, -4201, -4719, -4101, -4692, -4016, -4741 } } },
    { { 1, { 8532, 1024, 8505, 932, 8448, 851, 8348, 803, 8138, 765, 7612, 747, 7304, 650, 6968, 578, 6766, 564, 6655, 589, 6593, 672, 6594, 760 } } },
    { { 0, { -12407, 212, -12366, 34, -12302, -86, -12185, -257, -12008, -391, -11373, -402 } }, { 0, { 2299, -1002, 2298, -207, 2199, 102, 2130, 201, 2063, 235 } } },
    { { 1, { 1318, -4658, 1295, -4556, 1263, -4536, 1224, -4564, 1219, -4625, 1268, -4962, 1260, -5494 } }, { 0, { 3170, 1873, 3050, 1770, 2731, 1578, 2319, 1227, 2124, 1023, 1989, 780, 1950, 600, 1946, 465, 1988, 343, 2062, 293 } } },
    { { 1, { -4197, 3287, -4200, 2900, -4238, 2588, -4267, 2484, -4348, 2444 } } },
    { { 0, { -3709, -575, -3740, -495, -3725, -388, -3628, -292, -3474, -274, -3179, -339, -2988, -429, -2778, -597, -2544, -951, -2041, -1075, -1606, -952, -1307, -802, -1134, -676, -1103, -555, -1160, -341, -1537, -125, -1743, 38 } }, { 1, { 5808, 1312, 5837, 1116, 5904, 961, 5982, 841, 6077, 746, 6190, 703, 6299, 698, 6376, 761, 6406, 823 } } },
    { { 1, { -6933, -4951, -7046, -4972, -7127, -5056, -7298, -5355, -7340, -5490, -7341, -5746 } }, { 0, { -8230, -6340, -8226, -6110, -8159, -5918, -8176, -5843, -8232, -5801 } } },
    { { 0, { 545, 424, 488, 559, 403, 640, 223, 675, -11, 779, -472, 1153 } }, { 2991, { 1202, 482, 1413, 626, 1525, 624, 1742, 480, 1802, 327, 1882, 255, 1983, 254, 2028, 315, 2000, 370, 1926, 429, 1848, 569 } } },
    { { 1, { -802, 367, -1034, 518, -1786, -70 } }, { 2991, { 1123, 536, 1332, 593, 1582, 717, 1924, 946, 1953, 1019 } } },
    { { 1, { 6548, 942, 6448, 1023, 6405, 1116, 6397, 1272, 6485, 1814 } }, { 0, { -8951, 1780, -8948, 1564, -8883, 1423, -8794, 1343, -8711, 1328, -8654, 1344 } } },
}
app.transportTracks=tracks
app.transportRoutes=routes
local abs,fmt=math.abs,string.format
local modes={Boat="boats",Zeppelin="zeppelins",Airship="airships",Tram="trams"}
local icons={Boat="Ships_CargoShip-Map",Zeppelin="vehicle-air-horde",Airship="Ships_CargoShip-Map",Flight="Taxi_Frame_Green"}
local fallback={Boat="INV_Misc_Spyglass_02",Zeppelin="INV_Misc_Spyglass_02",Airship="INV_Misc_Spyglass_02",Tram="INV_Misc_Gear_01"}
icons.Dungeon,icons.Raid="dungeon","raid"
fallback.Dungeon,fallback.Raid="INV_Misc_Key_03","INV_Misc_MonsterSkull_01"
local access={A="Alliance",H="Horde",AH="Both factions"}
local words={boat="Boat",boats="Boat",ferry="Boat",dock="Boat",ship="Boat",
    fp="Flight",fm="Flight",flight="Flight",flights="Flight",flightmaster="Flight",flightmasters="Flight",
    zep="Zeppelin",zeppelin="Zeppelin",zeppelins="Zeppelin",airship="Airship",airships="Airship",
    skycutter="Airship",skycutters="Airship",blimp="Zeppelin",blimps="Zeppelin",
    tram="Tram",trams="Tram",deeprun="Tram",transport="All"}
local aliases={menithil="menethil",theremore="theramore",sw="stormwind",org="orgrimmar",og="orgrimmar",uc="undercity",
    ["if"]="ironforge",stv="stranglethorn",bb="bootybay"}
local short={["Menethil Harbor"]="Menethil",["Feathermoon Stronghold"]="Feathermoon",
    ["Forgotten Coast"]="The Coast",["Steamwheedle Port"]="Steamwheedle",
    ["Skywatcher Plateau"]="Skywatcher",["Rut'theran Village"]="Rut'theran",
    ["Valanaar Harbor"]="Valanaar",["Powderfuse Port"]="Powderfuse"}
local function key(s) return (s:lower():gsub("[%s%p]","")) end
local function contains(point,q)
    return point.index:find(q,1,true)
end
function app.NewTransport(view,book,actions)
    local travel,markers,dots,edges,numbers={},{},{},{},{}
    local nearbyStops,nearbyDoors=app.NewMarkerWindow(),app.NewMarkerWindow()
    travel.entrances=app.NewEntrances and app.NewEntrances(book,actions)
    local count,used=0,0
    local side,cache,hovering,characterClass
    local function stops()
        local faction=UnitFactionGroup and UnitFactionGroup("player")
        local code=faction=="Alliance" and "A" or faction=="Horde" and "H" or "AH"
        local class=app.flights and app.flights:class()
        if cache and side==code and characterClass==class then return cache end
        if not book.loaded then return {} end
        side,cache,characterClass=code,{},class
        for id,route in ipairs(routes) do
            local kind,who=route[1],route[2]
            if who:find(code,1,true) then
                local points={}
                for i=3,#route do
                    local row=route[i]
                    local name,r=row[1],book.byID[row[2]]
                    local p={name=name,kind=kind,route=id,boarding=i-2,access=access[who],seconds=row[5],short=short[name] or name}
                    p.index=key(name).." "..(r and key(r.name) or "")
                    -- Keep existing waypoint names and index the faction dock
                    -- used by the sailing clock, including the shared harbor.
                    if kind=="Airship" and row[2]==2521 and app.timetable then
                        local T=app.timetable
                        p.dock=T.routes[id].stops[T.stopIndex(id,p.boarding)].name
                        p.short=p.dock:gsub(" Dock$","")
                        p.index=p.index.." "..key(p.dock).." valanaarharbor zephrasisle"
                    end
                    points[#points+1]=p
                    if r then
                        local x,y=row[3] or (row[7]-r.w)/r.dw,row[4] or (row[6]-r.n)/r.dn
                        local u,v=book:point(r.id,x,y)
                        if x>=0 and x<=1 and y>=0 and y<=1 and app.onTerrain(r.data,u,v) then
                            p.r,p.x,p.y,p.n,p.w=r,x,y,r.n+r.dn*y,r.w+r.dw*x
                            p.u,p.t=u,actions.surface(r.data,u,v)
                        end
                    end
                end
                for i,p in ipairs(points) do
                    p.next=points[i%#points+1]
                    if #points>2 then p.via=points[(i+1)%#points+1] end
                    p.label=kind.." to "..p.next.name
                    if p.r then cache[#cache+1]=p end
                end
            end
        end
        if app.flights then app.flights:points(book,actions,code,class,cache) end
        return cache
    end
    function travel:routes(raw,matches)
        if raw:lower():match("%s+to%f[%A]") and app.flights and app.flights.routes then
            return app.flights:routes(raw,book,stops(),matches)
        end
    end
    function travel:search(raw,matches)
        if #raw<3 and not words[raw:lower()] then return end
        local kind,from,to,state=nil,{},{},nil
        local filter=from
        local lower=raw:lower()
        local islandDock=lower:find("windshaper",1,true) or lower:find("high order",1,true)
            or lower:find("valanaar",1,true) or lower:find("zephras",1,true)
        for word in lower:gmatch("%S+") do
            if word=="dock" and (islandDock or kind=="Airship") then kind="Airship"
            elseif words[word] then kind=words[word]
            elseif kind=="Flight" and (word=="master" or word=="masters" or word=="path" or word=="paths") then
                -- "flight master" and "flight path" narrow the same list.
            elseif kind=="Flight" and (word=="learned" or word=="unchecked" or word=="distant") then
                state=word
            elseif kind=="Flight" and (word=="missing" or word=="unconfirmed") then
                state="unconfirmed"
            elseif word=="to" then filter=to
            elseif word=="from" then filter=from
            else
                local q=key(word)
                if q~="" then filter[#filter+1]=aliases[q] or q end
            end
        end
        if not kind and #to==0 and #from==0 then return end
        local function accepts(point,terms)
            for _,q in ipairs(terms) do
                if not contains(point,q) then return false end
            end
            return true
        end
        local player,focus=actions.player,actions.zone()
        for i,p in ipairs(stops()) do
            if (not kind or kind=="All" or p.kind==kind) and accepts(p,from) then
                local direct=accepts(p.next or p,to)
                if direct or p.via and accepts(p.via,to) then
                    local d=math.huge
                    if player.data==p.r.data and player.n and player.w then
                        d=(p.n-player.n)^2+(p.w-player.w)^2
                    end
                    local rank=(kind and .1 or 6)+(p.r.id==focus and 0 or .4)+(direct and 0 or .2)
                    if p.flight then
                        local status=app.flights:state(p.flight)
                        if (not state or status:lower()==state or state=="unconfirmed" and status~="Learned")
                            and (#to==0 or kind=="Flight") then
                            matches[#matches+1]={stop=p,coordinate=p.r,x=p.x,y=p.y,reported=true,serial=i,
                                name=p.short,note=kind=="Flight" and status or "Flight",label=p.label,rank=rank,distance=d}
                        end
                    else
                        local dest=direct and p.next or p.via
                        matches[#matches+1]={stop=p,coordinate=p.r,x=p.x,y=p.y,reported=true,serial=i,
                            name=p.short.." to "..dest.short,note=direct and p.kind or "1 stop",
                            label=direct and p.label or p.kind.." via "..p.next.short.." to "..dest.short,
                            rank=rank,distance=d}
                    end
                end
            end
        end
    end
    local clockOwner,clockStop,clockAnchor,clockGroup,clockSecond
    function travel:refreshTime()
        if not clockOwner then return end
        if not GameTooltip:IsOwned(clockOwner) or not GameTooltip:IsShown()
            or (clockOwner==view and (not hovering or hovering.stops~=clockGroup))
            or (clockOwner~=view and (not clockOwner.hovered or not clockOwner.entry or clockOwner.entry.stop~=clockStop)) then
            clockOwner=nil
            return
        end
        if GetServerTime()~=clockSecond then self:tooltip(clockOwner,clockStop,clockAnchor,clockGroup,true) end
    end
    function travel:tooltip(owner,p,anchor,group,refresh)
        clockOwner=nil
        if p.flight then return app.flights:tooltip(owner,p,anchor) end
        if refresh then GameTooltip:ClearLines() else GameTooltip:SetOwner(owner,anchor) end
        GameTooltip:SetText(p.dock or p.name)
        GameTooltip:AddLine(fmt("%s  ·  %s",p.kind=="Tram" and "Deeprun Tram" or p.kind,p.access),1,.82,0)
        local T=app.timetable
        local now=T and T.now()
        local function leg(s)
            local timing,ride
            if now then timing,ride=T.boarding(s.route,s.boarding,now) end
            local time=ride and "  (~"..ride..")" or s.seconds and fmt("  (~%d:%02d)",math.floor(s.seconds/60),s.seconds%60) or ""
            GameTooltip:AddLine("Next stop: "..(s.next.dock or s.next.name)..time,1,1,1)
            if timing then
                GameTooltip:AddLine(timing,1,.82,0)
                local route=T.routes[s.route]
                if route.recent>0 then GameTooltip:AddLine(T.basis(route),.82,.82,.82) end
                clockOwner,clockStop,clockAnchor,clockGroup,clockSecond=owner,p,anchor,group,GetServerTime()
            end
            if s.via then GameTooltip:AddLine("Stay aboard for "..s.via.name..".",.65,.9,1) end
        end
        leg(p)
        if group and #group>1 then
            for i=2,#group do leg(group[i]) end
            GameTooltip:AddLine("Click to choose a departure.",.8,.8,.8)
        else
            GameTooltip:AddLine(fmt("~ %s  %.1f, %.1f",p.r.name,p.x*100,p.y*100),1,.82,0)
            GameTooltip:AddLine("Click to review a departure pin.",.8,.8,.8)
            if p.next.r then GameTooltip:AddLine("Ctrl-click to see the next stop.",.8,.8,.8) end
        end
        GameTooltip:Show()
    end
    local function clear()
        for i=1,used do
            dots[i]:Hide()
            if edges[i] then edges[i]:Hide() end
        end
        used=0
    end
    local function trace(track,loop,layers,cx,cy,scale,W,H,visible,stop)
        if not track then return end
        local function segment(x,y,dx,dy,link)
            local length=math.sqrt(dx*dx+dy*dy)
            if length<.001 then return end
            local first,last=0,1
            -- Restrict work to the visible part even at maximum zoom.
            if dx~=0 then
                local a,b=(-W*.5-x)/dx,(W*.5-x)/dx
                first,last=math.max(first,math.min(a,b)),math.min(last,math.max(a,b))
            end
            if dy~=0 then
                local a,b=(-H*.5-y)/dy,(H*.5-y)/dy
                first,last=math.max(first,math.min(a,b)),math.min(last,math.max(a,b))
            end
            if first<last and (dx~=0 or abs(x)<W*.5) and (dy~=0 or abs(y)<H*.5) then
                local span=(last-first)*length
                local step=link and 14 or 8
                visible[#visible+1]={x+first*dx,y+first*dy,dx/length,dy/length,span,step,link}
                visible.cost=visible.cost+span/step
            end
        end
        local T=app.timetable
        if stop and T and T.traceLeg and T.routes[stop.route] then
            local paths=T.paths(T.routes[stop.route],layers,actions.localPoint)
            local i=T.stopIndex(stop.route,stop.boarding)
            local function emit(x,y,u,v,link)
                segment((x-cx)*scale,(y-cy)*scale,(u-x)*scale,(v-y)*scale,link)
            end
            T.traceLeg(paths[i],scale,emit)
            if stop.via then T.traceLeg(paths[i%#paths+1],scale,emit) end
            return
        end
        local lastX,lastY,startX,startY
        for _,section in ipairs(track) do
            for _,layer in ipairs(layers) do
                local data,coords=layer.data,section[2]
                if data.instance==section[1] then
                    for i=1,#coords,2 do
                        local x,y
                        if section.projected then
                            x,y=layer.x+layer.width*coords[i],layer.y+layer.width*coords[i+1]
                        else
                            local u,v=actions.localPoint(data,coords[i],coords[i+1])
                            x,y=actions.image(layer,u,v)
                        end
                        x,y=(x-cx)*scale,(y-cy)*scale
                        if lastX then segment(lastX,lastY,x-lastX,y-lastY,i==1)
                        else startX,startY=x,y end
                        lastX,lastY=x,y
                    end
                end
            end
        end
        if loop and lastX then segment(lastX,lastY,startX-lastX,startY-lastY,true) end
    end
    local function paint(visible,W,H)
        -- Carry a fraction of a dot interval across short curve samples
        -- and changes of spacing. Bound the whole group to the same pool.
        local spacing=math.max(1,visible.cost/179)
        local carry=0
        for _,line in ipairs(visible) do
            local x,y,dx,dy,length,step,link=unpack(line)
            local interval=step*spacing
            for offset=carry*interval,length-.001,interval do
                local a,b=x+dx*offset,y+dy*offset
                if abs(a)<W*.5-3 and abs(b)<H*.5-3 then
                    used=used+1
                    local dot=dots[used]
                    if not dot then
                        dot=view:CreateTexture(nil,"ARTWORK",nil,5)
                        dot:SetTexture("Interface\\Buttons\\WHITE8X8")
                        dot:SetRotation(math.pi/4)
                        dots[used]=dot
                    end
                    if visible.flight then
                        local edge=edges[used]
                        if not edge then
                            edge=view:CreateTexture(nil,"ARTWORK",nil,4)
                            edge:SetColorTexture(.11,.055,.02,.88)
                            edge:SetSize(7,7)
                            edge:SetRotation(math.pi/4)
                            edge:SetPoint("CENTER",dot,"CENTER",0,0)
                            edges[used]=edge
                        end
                        edge:Show()
                    end
                    local size=visible.flight and 5 or 4
                    if dot.drawSize~=size then
                        dot:SetSize(size,size)
                        dot.drawSize=size
                    end
                    dot:SetVertexColor(1,.84,.23,link and .54 or 1)
                    dot.dx,dot.dy=a,b
                    dot:ClearAllPoints()
                    dot:SetPoint("CENTER",view,"CENTER",a,-b)
                    dot:Show()
                    if used>=180 then return end
                end
            end
            carry=(carry-length/interval)%1
        end
    end
    local layers,cx,cy,scale,W,H
    local radius=13
    -- Use projected UI units per yard, so adjacent charts and resizes agree.
    local function visibility(mode,density)
        if mode=="dim" then
            return .55+.45*math.min(1,density/.14)
        end
        local threshold=mode=="regional" and .08 or mode=="local" and .30
        if not threshold then return 1 end
        return math.min(1,math.max(0,(density/threshold-.7)/.3))
    end
    function travel:hit(x,y)
        if not x then return end
        for i=1,count do
            local m=markers[i]
            if m.zoomAlpha>=.45 and abs(x-m.dx)<=radius and abs(y-m.dy)<=radius then return m end
        end
    end
    -- Layout reuses marker textures and rewrites their stop lists in place.
    local shownStops,shownMixed,hoverX,hoverY={}
    local function sameStops(m)
        if not m or m.mixed~=shownMixed or #m.stops~=#shownStops then return false end
        for i,p in ipairs(shownStops) do
            if m.stops[i]~=p then return false end
        end
        return true
    end
    local function drawRoute(group)
        if not travel.preview and not shownMixed and not group[1].entrance and not group[1].flight
            and actions.setting("transportRoutes",true) then
            local visible={cost=0}
            for _,p in ipairs(group) do trace(tracks[p.route],p.via,layers,cx,cy,scale,W,H,visible,p) end
            paint(visible,W,H)
        end
    end
    function travel:hover(x,y)
        hoverX,hoverY=x,y
        local m=self:hit(x,y)
        if hovering==m and (not m or GameTooltip:IsOwned(view) and GameTooltip:IsShown()) then return end
        if not self.preview then clear() end
        if hovering and GameTooltip:IsOwned(view) then GameTooltip:Hide() end
        hovering=m
        if not m then return end
        local group=m.stops
        shownMixed=m.mixed
        for i=1,math.max(#shownStops,#group) do shownStops[i]=group[i] end
        if m.mixed then
            GameTooltip:SetOwner(view,"ANCHOR_CURSOR")
            GameTooltip:SetText(fmt(group[1].entrance and "%d destinations" or "%d travel options",#group))
            for i=1,math.min(#group,5) do
                local s=group[i]
                local label=(s.flight or s.entrance) and s.short or s.short.." to "..s.next.short
                GameTooltip:AddLine(s.kind.."  ·  "..label,1,1,1)
            end
            if #group>5 then GameTooltip:AddLine(fmt("+ %d more",#group-5),1,.82,0) end
            GameTooltip:AddLine("Click to choose a destination.",.8,.8,.8)
            GameTooltip:Show()
            return
        end
        if group[1].entrance then return self.entrances:tooltip(view,group[1],"ANCHOR_CURSOR") end
        self:tooltip(view,group[1],"ANCHOR_CURSOR",group)
        drawRoute(group)
    end
    function travel:visit(p)
        local dest=p.next
        if dest and dest.r and IsControlKeyDown and IsControlKeyDown() then
            local u,v=book:point(dest.r.id,dest.x,dest.y)
            actions.go(dest.r.data,u,v,dest.r.id,dest.r.data==app.atlas.forge and 245 or 600)
            return dest
        end
    end
    local tripLeft,tripRight,tripBottom
    local function underTrip(x,y,r)
        return tripLeft and x>tripLeft-r and x<tripRight+r and y<tripBottom+r
    end
    function travel:overlap(x,y,hw,hh,avoid)
        if avoid and underTrip(x,y,hw) then return true end
        for i=1,count do
            local m=markers[i]
            if m~=avoid then
                if abs(x-m.dx)<hw+radius+1 and abs(y-m.dy)<hh+radius+1 then return m end
                if avoid and abs(x-m.baseX)<hw+radius+1 and abs(y-m.baseY)<hh+radius+1 then return m end
            end
        end
    end
    function travel:onPath(x,y,hw,hh)
        for i=1,used do
            local dot=dots[i]
            if abs(x-dot.dx)<hw+6 and abs(y-dot.dy)<hh+6 then return true end
        end
    end
    -- Work in screen space. A detour changes only the clickable icon. Paths,
    -- navigation and drafts always keep the original boarding coordinates.
    local function obstacle(x,y,hits,services,known)
        if underTrip(x,y,radius) then
            return tripLeft-radius-1,tripRight+radius+1,-H/2,tripBottom+radius+1
        end
        -- 'false' means this spot has already cleared transport markers.
        local m=known
        if known==nil then m=travel:overlap(x,y,radius,radius) end
        m=m or services:overlap(x,y,radius,radius)
        if m then
            local gap=radius+m.radius+3
            return m.dx-gap,m.dx+gap,m.dy-gap,m.dy+gap
        end
        for _,h in ipairs(hits) do
            if abs(x-h.x)<radius+13 and y>=h.y-radius-27 and y<=h.y+radius+4 then
                return h.x-radius-15,h.x+radius+15,h.y-radius-30,h.y+radius+7
            end
        end
    end
    local function inside(x,y)
        return abs(x)<W/2-radius-1 and abs(y)<H/2-radius-1
    end
    local offsets={{1,0},{-1,0},{0,-1},{0,1},{1,-1},{-1,-1},{1,1},{-1,1}}
    local function position(x,y,hits,services,planned,near)
        local left,right,top,bottom=obstacle(x,y,hits,services,near or false)
        if not left then return x,y end
        local best,a,b
        local step=radius*2+4
        for i=1,4 do
            local u=i==1 and left or i==2 and right or x
            local v=i==3 and top or i==4 and bottom or y
            local d=(u-x)^2+(v-y)^2
            if (not best or d<best) and d<=2*step*step and inside(u,v) and not obstacle(u,v,hits,services) then
                best,a,b=d,u,v
            end
        end
        if best and best<=step*step then return a,b end
        for i,delta in ipairs(offsets) do
            if i>4 and best then return a,b end
            local u,v=x+delta[1]*step,y+delta[2]*step
            if inside(u,v) and not obstacle(u,v,hits,services) then return u,v end
        end
        -- Leave ordinary icons within one diagonal of their anchor. A
        -- numbered preview gets a second ring in a dense city.
        if not best and planned then
            for _,delta in ipairs(offsets) do
                local u,v=x+delta[1]*step*1.6,y+delta[2]*step*1.6
                if inside(u,v) and not obstacle(u,v,hits,services) then return u,v end
            end
        end
        return a,b
    end
    local function leader(m,visible)
        if not visible then
            for _,line in ipairs(m.lines) do line:Hide() end
            return
        end
        if not m.lines[1] then
            for i=1,2 do
                local line=view:CreateLine(nil,"ARTWORK",nil,5+i)
                line:SetThickness(i==1 and 3 or 1)
                if i==1 then line:SetColorTexture(.08,.04,.01,.92)
                else line:SetColorTexture(1,.81,.38,1) end
                m.lines[i]=line
            end
        end
        for _,line in ipairs(m.lines) do
            line:SetAlpha(m.opacity)
            line:SetStartPoint("CENTER",view,m.ax,-m.ay)
            line:SetEndPoint("CENTER",view,m.dx,-m.dy)
            line:Show()
        end
    end
    local function place(p,x,y,hits,services,planned,compact,alpha)
        if abs(x)>=W/2 or abs(y)>=H/2 then return end
        local ax,ay=x,y
        if not inside(x,y) then
            x=math.max(-W/2+radius+2,math.min(W/2-radius-2,x))
            y=math.max(-H/2+radius+2,math.min(H/2-radius-2,y))
        end
        if not p.flight then
            for i=1,count do
                local m=markers[i]
                local first=m.stops[1]
                if p.entrance then
                    for _,other in ipairs(m.stops) do
                        if other.entrance==p.entrance then
                            m.stops[#m.stops+1]=p
                            m.mixed=true
                            return
                        end
                    end
                elseif first.name==p.name and first.kind==p.kind and abs(ax-m.ax)<radius*2+1 and abs(ay-m.ay)<radius*2+1 then
                    m.stops[#m.stops+1]=p
                    return
                end
            end
        end
        local near=travel:overlap(x,y,radius,radius)
        local group=near and not near.planned and not planned
        if group and compact then x=nil
        else x,y=position(x,y,hits,services,planned,near) end
        if not x then
            if group then
                near.stops[#near.stops+1]=p
                near.mixed=true
            end
            return
        end
        count=count+1
        local m=markers[count]
        if not m then
            m=view:CreateTexture(nil,"OVERLAY",nil,-1)
            m.stops,m.lines={},{}
            markers[count]=m
        end
        if m.mode~=p.kind then
            m.artScale=1
            local atlas=icons[p.kind]
            if atlas and C_Texture and C_Texture.GetAtlasInfo and C_Texture.GetAtlasInfo(atlas) then
                app.ink.roundMarker(view,m,false)
                m:SetAtlas(atlas,false)
                -- Scale both entrance spirals without changing click or spacing radii.
                if p.kind=="Dungeon" or p.kind=="Raid" then m.artScale=1.5 end
            else
                m:SetTexture(p.flight and "Interface\\TaxiFrame\\UI-Taxi-Icon-Green" or "Interface\\Icons\\"..fallback[p.kind])
                m:SetTexCoord(0,1,0,1)
                app.ink.roundMarker(view,m,not p.flight,"OVERLAY",-1)
            end
            m.mode=p.kind
            m.radius=nil
        end
        if m.radius~=radius then
            local size=radius*2*m.artScale
            m:SetSize(size,size)
            m.radius=radius
        end
        local faded=p.flight and app.flights:state(p.flight)~="Learned" or false
        if m.faded~=faded then
            m:SetDesaturated(faded)
            m.faded=faded
        end
        m.zoomAlpha=alpha or 1
        local opacity=m.zoomAlpha*(faded and .85 or 1)
        if m.opacity~=opacity then m:SetAlpha(opacity);m.opacity=opacity end
        m.dx,m.dy,m.ax,m.ay=x,y,ax,ay
        m.baseX,m.baseY=x,y
        m.planned,m.mixed=planned,false
        leader(m,(x-ax)^2+(y-ay)^2>radius*radius)
        for i=#m.stops,2,-1 do m.stops[i]=nil end
        m.stops[1]=p
        m:ClearAllPoints()
        m:SetPoint("CENTER",view,"CENTER",x,-y)
        app.ink.markerRim(m,opacity)
        m:Show()
        return m
    end
    local enabled,badges={},{}
    local lastX,lastY,lastR
    function travel:avoidPlayer(x,y,r,services)
        if count==0 or (x==lastX and y==lastY and r==lastR) then return end
        lastX,lastY,lastR=x,y,r
        local limit=((r or 0)+radius+4)^2
        local changed=self.offset
        self.offset=false
        for i=1,count do
            local m=markers[i]
            local a,b=m.baseX,m.baseY
            if x and (x-a)^2+(y-b)^2<limit then
                a,b=services:away(m,a,b,x,y,limit,self)
            end
            if a~=m.dx or b~=m.dy then
                m.dx,m.dy=a,b
                m:ClearAllPoints()
                m:SetPoint("CENTER",view,"CENTER",a,-b)
                leader(m,(a-m.ax)^2+(b-m.ay)^2>radius*radius)
            end
            if a~=m.baseX or b~=m.baseY then self.offset=true end
        end
        return changed or self.offset
    end
    function travel:draw(parts,a,b,s,w,h,hits,services,plan,extra,quiet,left,width,bottom)
        if hovering and not self.preview then clear() end
        tripLeft,tripRight,tripBottom=left,left and left+width,bottom
        lastX,lastY,lastR,self.offset=nil,nil,nil,false
        if self.preview then
            clear()
            -- Offscreen or crowded stops leave gaps in the route indices.
            for _,number in pairs(numbers) do number:Hide() end
        end
        self.preview=plan
        radius=13+(extra or 0)*.5
        local old=count
        count=0
        layers,cx,cy,scale,W,H=parts,a,b,s,w,h
        local filter=actions.setting("flightMasters","off")
        enabled.Flight=filter=="all" or filter=="learned" or filter=="unconfirmed"
        local doors=self.entrances and actions.setting("entrances","off")
        enabled.Dungeon=doors=="all" or doors=="dungeons"
        enabled.Raid=doors=="all" or doors=="raids"
        local any=enabled.Flight or enabled.Dungeon or enabled.Raid
        for kind,option in pairs(modes) do
            enabled[kind]=actions.setting(option,false)
            if enabled[kind] then any=true end
        end
        if plan then
            local visible={cost=0,flight=true}
            trace({{plan.data.instance,plan.path,projected=true}},false,layers,cx,cy,scale,W,H,visible)
            paint(visible,W,H)
            for _,part in ipairs(parts) do
                if part.data==plan.data then
                    for index,icon in ipairs(plan.icons) do
                        local marker=place(icon.p,(part.x-cx+part.width*icon.u)*scale,(part.y-cy+part.width*icon.t)*scale,hits,services,true)
                        if marker then
                            local number=numbers[index]
                            if not number then
                                number=app.ink.text(view,14,app.ink.paper,"CENTER","OUTLINE")
                                number:SetShadowColor(0,0,0,1)
                                number:SetShadowOffset(1,-1)
                                number:SetText(tostring(index))
                                numbers[index]=number
                            end
                            number:ClearAllPoints()
                            number:SetPoint("CENTER",marker,"CENTER",0,0)
                            number:Show()
                        end
                    end
                end
            end
        end
        if any and not quiet then
            local zoom=actions.setting("travelZoom","all")
            local points,doors
            for _,part in ipairs(parts) do
                local span=scale*part.width
                local alpha=visibility(zoom,span/(part.data.size*1600/3))
                if alpha>0 then
                    local left,top=(part.x-cx)*scale,(part.y-cy)*scale
                    -- At world scale a one-icon nudge could cross an entire
                    -- zone. Offer a chooser when one icon spans about 1,000 yd.
                    local compact=span*1000<2*radius*part.data.size*1600/3
                    points=points or stops()
                    for _,p in ipairs(nearbyStops(points,part.data,left,top,span,W,H)) do
                        if enabled[p.kind] and not (plan and p.flight) and (not p.flight or filter=="all"
                            or (filter=="learned")==(app.flights:state(p.flight)=="Learned")) then
                            place(p,left+span*p.u,top+span*p.t,hits,services,false,compact,alpha)
                        end
                    end
                    if enabled.Dungeon or enabled.Raid then
                        doors=doors or self.entrances:list()
                        for _,p in ipairs(nearbyDoors(doors,part.data,left,top,span,W,H)) do
                            if enabled[p.kind] then
                                place(p,left+span*p.u,top+span*p.t,hits,services,false,compact,alpha)
                            end
                        end
                    end
                end
            end
        end
        for i=1,math.max(old,count) do
            local m,badge=markers[i],badges[i]
            if i>count then
                app.ink.markerRim(m)
                m:Hide()
                leader(m,false)
            end
            local n=i<=count and not m.planned and #m.stops or 0
            if n>1 then
                if not badge then
                    badge=app.ink.text(view,13,app.ink.gold,"RIGHT","OUTLINE")
                    badge:SetDrawLayer("OVERLAY",0)
                    badges[i]=badge
                end
                -- Keep the count anchored to the interactive area, even
                -- when this pooled texture switches between marker types.
                if badge.anchorRadius~=m.radius then
                    badge:ClearAllPoints()
                    badge:SetPoint("BOTTOMRIGHT",m,"CENTER",m.radius+1,-m.radius-1)
                    badge.anchorRadius=m.radius
                end
                if m.clusterSize~=n then badge:SetText(tostring(n)) end
                -- Keep counts readable once the group can be clicked.
                badge:SetAlpha(math.min(1,m.zoomAlpha/.45))
                badge:Show()
            elseif badge then badge:Hide() end
            m.clusterSize=n
        end
        if hovering then
            local m=self:hit(hoverX,hoverY)
            if sameStops(m) then
                if clockOwner==view then clockGroup=m.stops end
                hovering=m
                drawRoute(m.stops)
            else
                self:hover()
            end
        end
    end
    return travel
end

-- Use the client's own Subway minimap tiles without shipping copies.
-- The playable instance is shorter than the surface route. Its two stops
-- are the origins for local distances, with repeated tunnel spans in between.
function app.NewTram(view,book,image)
    local tram={tiles={},trains={},joins={},shadows={}}
    local shade="Interface\\AddOns\\BazMapSD\\Skin\\Assets\\TramShade.tga"
    local file=(app.hdArt or "Interface\\AddOns\\BazMapSD\\Skin\\Assets\\").."Deeprun.tga"
    function tram:bind(parts)
        if not parts or not parts.city or not parts[2] then return end
        if self.part==parts[2] then return true end
        book:load()
        local sw,iron=routes[13][3],routes[13][4]
        local u,v=book:point(sw[2],sw[3],sw[4])
        local i,j=book:point(iron[2],iron[3],iron[4])
        if not u or not i then return end
        self.ironX,self.ironY=image(parts.city,i,j)
        local gateX,gateY=image(parts[2],u,v)
        local yard=parts[2].width/(parts[2].data.size*1600/3)
        -- Center on the existing straight01 platform in Ironforge group 98,
        -- east of the Tinker Town portal. Stormwind's station is underground
        -- behind the ridge. Keep the clickable marker at the outdoor door.
        local a,b=image(parts.city,(1385-750)/720,(4844-4480)/720)
        if gateY<=b then return end
        self.unit=yard*.55
        local dx,dy=gateX-a,gateY-b
        local span=math.sqrt(dx*dx+dy*dy)
        self.cos,self.sin=dy/span,-dx/span
        -- Reserve one entrance passage beyond the end of the platform.
        self.length=span/self.unit-100
        self.x,self.y=a,b
        self.dx,self.dy=-self.sin*self.length*self.unit,self.cos*self.length*self.unit
        self.gateX,self.gateY=gateX,gateY
        if self.length<500 or self.length*.55>10000 then self.part=nil;return end
        self.part=parts[2]
        return true
    end
    local function distance(self,w)
        if w<206 then return w-9 end
        if w>2294 then return self.length+w-2491 end
        return 197+(w-206)*(self.length-394)/2088
    end
    local function point(self,n,d)
        local r=-20.45-n
        return self.x+(self.cos*r-self.sin*d)*self.unit,self.y+(self.sin*r+self.cos*d)*self.unit
    end
    function tram:project(n,w)
        if not self.part or not n or not w or not (n>=-160 and n<=150 and w>=-50 and w<=2550) then return end
        -- The two short entry groups leave the instance at right angles
        -- to the tracks. Route walkers through the projected doorways too.
        if n>30 and (w<60 or w>2440) then
            local iron=w<60
            local d=w-(iron and 9 or 2491)
            local x,y=point(self,30,distance(self,w))
            local gx,gy=self.ironX,self.ironY
            local f=math.min(1,(n-30)/76)
            if not iron then
                gx,gy=self.gateX,self.gateY
                if n<41 then
                    local a,b=point(self,-20.45-d,self.length+40)
                    f=(n-30)/11
                    return x+(a-x)*f,y+(b-y)*f
                end
                x,y=point(self,-20.45-d,self.length+40)
                f=math.min(1,(n-41)/67)
            end
            return x+f*(gx-x),y+f*(gy-y)
        end
        return point(self,n,distance(self,w))
    end
    local function release(tex)
        if tex and tex:IsShown() then tex:Hide();tex:SetTexture(nil) end
    end
    function tram:close()
        if not self.rendering then return end
        self.active,self.rendering=false,false
        for _,t in pairs(self.tiles) do release(t) end
        for _,t in pairs(self.trains) do release(t) end
        for _,t in pairs(self.joins) do release(t) end
        for _,t in pairs(self.shadows) do release(t) end
        release(self.water)
        if self.label then self.label:Hide() end
    end
    -- A rigid rotation keeps ties perpendicular to both rails. Partial spans
    -- crop the repeating atlas at the water boundary instead of stretching it.
    local function quad(self,pool,i,x,y,width,length,c,s,row,top,layer)
        x,y=(x-self.cx)*self.scale,(self.cy-y)*self.scale
        local hw,hh=width*self.unit*self.scale*.5,length*self.unit*self.scale*.5
        local tex=pool[i]
        if math.abs(x)>self.w+hw*math.abs(c)+hh*math.abs(s) or math.abs(y)>self.h+hh*math.abs(c)+hw*math.abs(s) then
            release(tex)
            return
        end
        if not tex then
            tex=view:CreateTexture(nil,"ARTWORK",nil,layer)
            if tex.SetSnapToPixelGrid then tex:SetSnapToPixelGrid(false);tex:SetTexelSnappingBias(0) end
            tex:Hide()
            pool[i]=tex
        end
        if row==3 then
            if not tex:IsShown() then tex:SetTexture(file) end
            if self.unit*self.scale<.48 then
                tex:SetTexCoord(1/256,61/256,.75025,.99975)
            else
                tex:SetTexCoord(.25,.75,.75025,.99975)
            end
        else
            if not tex:IsShown() or tex.tileID~=row then
                tex:SetTexture(row)
                tex.tileID=row
            end
            if row==shade then
                if top then tex:SetTexCoord(0,1,.499,.501)
                else tex:SetTexCoord(0,1,0,1) end
            elseif row==211786 or row==211777 then
                tex:SetTexCoord(0,width/128,26/64,61/64)
            else
                tex:SetTexCoord(0,width/128,top/256,(top+length*2)/256)
            end
        end
        tex:SetSize(hw*2,hh*2)
        tex:ClearAllPoints()
        tex:SetPoint("CENTER",view,"CENTER",x,y)
        local a,b=hw*(1-c),hh*(1-c)
        tex:SetVertexOffset(1,a+s*hh, s*hw-b)
        tex:SetVertexOffset(2,a-s*hh, s*hw+b)
        tex:SetVertexOffset(3,-a+s*hh,-s*hw-b)
        tex:SetVertexOffset(4,-a-s*hh,-s*hw+b)
        tex:SetAlpha(self.alpha)
        tex:Show()
        return true
    end
    local function strip(self,pool,i,n,d,width,length,row,top)
        local x,y=point(self,n,d)
        return quad(self,pool,i,x,y,width,length,self.cos,self.sin,row,top,row==3 and -3 or -4)
    end
    local function entrances(self)
        local ix,iy=self.ironX,self.ironY
        local c,s=math.cos(.14),math.sin(.14)
        quad(self,self.joins,1,ix+32*c*self.unit,iy+32*s*self.unit,64,17.5,c,s,211777,nil,-4)
        local x,y=point(self,-20.45,self.length+69)
        quad(self,self.joins,2,x,y,62,17.5,-self.sin,self.cos,211786,nil,-4)
    end
    -- A continuous dark bed behind the two tracks. Repeat only the
    -- cross-section to avoid doubling the feather at every tile seam.
    local function shadows(self)
        local i=0
        local function draw(d,width,length,repeatBand)
            i=i+1
            local x,y=point(self,-20.45,d)
            quad(self,self.shadows,i,x,y,width,length,self.cos,self.sin,shade,repeatBand,-5)
        end
        local d=0
        while d<self.length do
            local h=math.min(600,self.length-d)
            draw(d+h*.5,258,h,true)
            d=d+h
        end
        draw(0,362,305)
        draw(self.length,362,305)
        draw(self.length+70,106,153)
        self.shadowCount=i
    end
    -- Sparse reference points from Azeroth Tripview 1.16.3, TRAM_N/S.
    -- Dwell is explicit. These are estimates, never used to position a rider.
    local knots={{0,8.4,2492.8},{1,35,2466.2},{4,175.8,2325.7},{5,220.4,2281.2},
        {54,2292.4,209.2},{55,2332.2,169.3},{59.067,2490.7,9.8},{71.167,2490.7,9.8},
        {76,2304.1,197.5},{77,2262,239.6},{125,232.2,2269.3},{126,188.9,2312.7},
        {129.8,8.4,2492.8},{143.333,8.4,2492.8}}
    function tram:positions(now)
        local t=(now%app.timetable.wrap)%143.333
        local i=2
        while t>knots[i][1] do i=i+1 end
        local a,b=knots[i-1],knots[i]
        local f=(t-a[1])/(b[1]-a[1])
        return a[2]+f*(b[2]-a[2]),a[3]+f*(b[3]-a[3])
    end
    -- The tunnel stretches instance yards, but the cars retain their length.
    -- Confirm rail-speed motion before aligning the occupied train to the
    -- rider. Standing on a platform or walking through the tunnel is not a ride.
    function tram:sampleRider(n,w,now)
        local track
        if n and w and now then
            if math.abs(n-4.5)<=12 then track=1
            elseif math.abs(n+45.4)<=12 then track=2 end
        end
        if not track or track~=self.sampleTrack or now-self.sampleTime>1 then
            self.sampleTrack,self.sampleTime,self.sampleW=track,now,w
            self.occupied,self.riderW=nil,nil
            return
        end
        local dt=now-self.sampleTime
        if dt>=.15 then
            local speed=math.abs(w-self.sampleW)/dt
            self.sampleTime,self.sampleW=now,w
            if speed>=16 and speed<=80 then
                self.occupied,self.movingAt=track,now
            elseif speed>80 or self.occupied and now-self.movingAt>.6 then
                self.occupied=nil
            end
        end
        self.riderW=self.occupied and w or nil
    end
    function tram:tick()
        local now=self.active and app.timetable.now()
        if not now then
            release(self.trains[1]);release(self.trains[2])
            self.last=nil
            return
        end
        local a,b=self:positions(now)
        if self.occupied==1 then a=self.riderW end
        if self.occupied==2 then b=self.riderW end
        if self.last==a and self.lastOther==b then return end
        self.last,self.lastOther=a,b
        local width=self.unit*self.scale<.48 and 56 or 48
        strip(self,self.trains,1,4.5,distance(self,a),width,96,3)
        strip(self,self.trains,2,-45.4,distance(self,b),width,96,3)
    end
    -- The underground instance and the outdoor coast use different scales.
    -- Reuse the actual ocean alpha over just the inlet, above the train layer.
    local function cover(self,enabled)
        if not enabled then release(self.water);return end
        local a,b=self:project(-20.45,740)
        local c,d=self:project(-20.45,2110)
        local pad=150*self.unit
        local l=math.max(math.min(a,c)-pad,self.cx-self.w/self.scale)
        local r=math.min(math.max(a,c)+pad,self.cx+self.w/self.scale)
        local t=math.max(b-pad,self.cy-self.h/self.scale)
        local f=math.min(d+pad,self.cy+self.h/self.scale)
        if l>=r or t>=f then release(self.water);return end
        if not self.water then
            self.water=view:CreateTexture(nil,"ARTWORK",nil,6)
            if self.water.SetSnapToPixelGrid then self.water:SetSnapToPixelGrid(false) end
            if self.water.SetTexelSnappingBias then self.water:SetTexelSnappingBias(0) end
            self.water:Hide()
        end
        local water=self.water
        if not water:IsShown() then water:SetTexture((app.hdArt or "Interface\\AddOns\\BazMapSD\\Tiles\\").."Ocean1.blp") end
        local k=2040/2048/51
        water:SetTexCoord(4/2048+(l*68-34)*k,4/2048+(r*68-34)*k,
                          4/2048+(t*68+4)*k,4/2048+(f*68+4)*k)
        water:ClearAllPoints()
        water:SetPoint("TOPLEFT",view,"CENTER",(l-self.cx)*self.scale,(self.cy-t)*self.scale)
        water:SetSize((r-l)*self.scale,(f-t)*self.scale)
        water:SetAlpha(.72*self.alpha)
        water:Show()
    end
    function tram:camera(parts,cx,cy,scale,w,h,estimates,ocean)
        local fade=parts and parts.city and parts.city.fade or 0
        if fade<=0 or not self:bind(parts) then self:close();return end
        self.rendering=true
        self.cx,self.cy,self.scale,self.w,self.h=cx,cy,scale,w*.5,h*.5
        self.alpha=fade
        -- Each 256 px tile covers 128 instance yards. The short end of a
        -- minimap group is bottom-aligned in its topmost tile. Keep each
        -- half track centered 25 yards from the axis, even at cropped edges.
        local visible,i,d=false,0,-48.5
        local function place(id,width,height,top)
            i=i+1
            if strip(self,self.tiles,i,-20.45,d+height*.5,width,height,id,top or 0) then visible=true end
            d=d+height
        end
        local previous=self.shadowCount or 0
        shadows(self)
        entrances(self)
        place(511982,124.5,104.5,47)
        place(211787,124.5,128)
        local function fill(limit,id,width)
            while limit-d>.001 do
                place(id,width,math.min(128,limit-d))
            end
        end
        local function ramp(limit,id)
            while limit-d>360 do
                local x,y=point(self,-20.45,d+110)
                local k=self.shadowCount+1
                self.shadowCount=k
                quad(self,self.shadows,k,x,y,350,300,self.cos,self.sin,shade,nil,-5)
                place(id+1,124.5,91.5,73)
                place(id,124.5,128)
                place(211757,74.5,128)
            end
            fill(limit,211757,74.5)
        end
        ramp(self.length*.51,211780)
        place(211765,89.5,76.5,103)
        fill(self.length*.79-128,211763,89.5)
        place(211761,89.5,128)
        ramp(self.length-183.5,211774)
        place(211779,124.5,104.5,47)
        place(211778,124.5,128)
        for k=self.shadowCount+1,previous do release(self.shadows[k]) end
        for j=i+1,self.count or 0 do release(self.tiles[j]) end
        self.count=i
        self.active=visible and estimates and app.timetable~=nil
        self.last=nil
        self:tick()
        cover(self,visible and ocean)
        if self.label then self.label:Hide() end
        if not visible then return end
        local x,y=self:project(-20.45,1250)
        local left,top=(x-cx+128*self.unit/self.cos)*scale+8,(cy-y)*scale
        if left+160>self.w or left< -self.w or math.abs(top)>self.h-28 then return end
        if not self.label then self.label=app.ink.text(view,13,app.ink.gold,"LEFT","OUTLINE") end
        self.label:ClearAllPoints()
        self.label:SetPoint("LEFT",view,"CENTER",left,top)
        self.label:SetAlpha(fade)
        self.label:SetText(self.last and "Deeprun Tram\n|cffffffffEstimated positions|r" or "Deeprun Tram\n|cffffffffProjected route|r")
        self.label:Show()
    end
    return tram
end
