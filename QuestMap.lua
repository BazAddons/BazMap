-- Optional bridges. The quest log owns quest state, BazGPS owns navigation.
local _,app=...
local atlas=app.atlas
if not atlas then return end
local abs,sqrt=math.abs,math.sqrt
local function read(v)
    if not (issecretvalue and issecretvalue(v)) then return v end
end
local function query(fn,...)
    if not fn then return end
    local ok,a,b,c=pcall(fn,...)
    if ok then return read(a),read(b),read(c) end
end
local function positive(n) return type(n)=="number" and n>0 and n<math.huge end
local function coord(n) return type(n)=="number" and n>=0 and n<=1 end
local function valid(map,x,y)
    return positive(map) and coord(x) and coord(y) and (x>0 or y>0)
end
local function module()
    return BazGPS and query(BazGPS.GetModule,BazGPS,"GPS")
end
local function selected()
    local gps=module()
    local id=gps and read(gps.questID)
    if positive(id) then return id end
    return C_SuperTrack and query(C_SuperTrack.GetSuperTrackedQuestID)
end
local function canRoute()
    return BazGPS and BazGPS.TrackQuest and (not BazGPS.IsReady or query(BazGPS.IsReady,BazGPS))
end

-- Quest destinations and travel waypoints are separate in Forever. Keep
-- the waypoint pin, but sample DrawBlob on the objective's own map.
local function collect(zone,audit)
    local log=C_QuestLog
    local rows,seen,maps={},{},{}
    if not log then return rows,"" end
    local function pois(map)
        if not positive(map) or maps[map] then return end
        maps[map]={}
        for _,p in ipairs(query(log.GetQuestsOnMap,map) or {}) do
            local id,x,y=read(p.questID),read(p.x),read(p.y)
            if positive(id) and valid(map,x,y) then maps[map][id]={mapID=map,x=x,y=y} end
        end
    end
    pois(zone)
    local function add(id,title,hidden)
        if not positive(id) or seen[id] then return end
        seen[id]=true
        local function skipped(why)
            if audit then
                audit[#audit+1]={id=id,title=title or query(log.GetTitleForQuestID,id),
                    mapID=query(GetQuestUiMapID,id,true),blobs=query(GetQuestPOIBlobCount,id),skip=why}
            end
        end
        if hidden then return skipped("hidden log entry") end
        local destination=query(GetQuestUiMapID,id,true)
        local map,x,y=query(log.GetNextWaypoint,id)
        local localPOI=maps[zone] and maps[zone][id]
        local pin
        if valid(map,x,y) then
            pin={mapID=map,x=x,y=y}
        else
            map=query(GetQuestUiMapID,id)
            pois(map)
            pin=maps[map] and maps[map][id] or localPOI
        end
        if not positive(destination) then destination=localPOI and zone or pin and pin.mapID or map end
        if not positive(destination) then return skipped("no objective map or waypoint") end
        pois(destination)
        local point=maps[destination][id]
        local source=point and "POI" or "map"
        if not point and pin and pin.mapID==destination then point,source=pin,"waypoint" end
        -- DrawBlob only requires a map and quest ID. A missing pin can
        -- still yield real geometry, but it must never create a fake pin.
        rows[#rows+1]={id=id,mapID=destination,x=point and point.x,y=point and point.y,
            pin=pin or point,source=source,title=title or query(log.GetTitleForQuestID,id),
            complete=query(log.IsComplete,id)==true}
    end
    local count,total=query(log.GetNumQuestLogEntries)
    if audit then audit.shown,audit.total=count,total end
    if count and log.GetInfo then
        for i=1,count do
            local info=query(log.GetInfo,i)
            if info and not read(info.isHeader) then
                add(read(info.questID),read(info.title),read(info.isHidden))
            end
        end
    else
        local gps=module()
        for _,id in ipairs(query(gps and gps.GetCompassQuestIDs) or {}) do add(read(id)) end
    end
    -- Recover active quests below collapsed headers without expanding them.
    local function recover(id)
        if positive(id) and not seen[id] and query(log.IsOnQuest,id) then add(id) end
    end
    for id in pairs(maps[zone] or {}) do recover(id) end
    for i=1,query(log.GetNumQuestWatches) or 0 do recover(query(log.GetQuestIDForQuestWatchIndex,i)) end
    table.sort(rows,function(a,b) return a.id<b.id end)
    local keys={}
    for i,q in ipairs(rows) do
        -- Only a change to this quest's location or objective stage should
        -- invalidate its geometry. Progress counts change on every kill.
        local stage={}
        for j,objective in ipairs(query(log.GetQuestObjectives,q.id) or {}) do
            stage[j]=table.concat({read(objective.finished) and 1 or 0,
                read(objective.objectiveType) or read(objective.type) or "",read(objective.numRequired) or ""},":")
        end
        q.blobs=query(GetQuestPOIBlobCount,q.id)
        q.areaKey=table.concat({q.id,q.mapID,q.x or "-",q.y or "-",q.complete and 1 or 0,
            q.blobs or "?",table.concat(stage)},"/")
        local p=q.pin
        keys[i]=q.areaKey.."/"..(q.title or "").."/"..(p and table.concat({p.mapID,p.x,p.y},"/") or "-")
    end
    return rows,table.concat(keys,"|")
end

local function project(layers,book,actions,p)
    if not p then return end
    local id,x,y=read(p.mapID),read(p.x),read(p.y)
    local instance,n,w
    if valid(id,x,y) then
        local r=book.byID[id]
        if r then instance,n,w=r.data.instance,r.n+y*r.dn,r.w+x*r.dw
        else
            local pos
            instance,pos=query(C_Map.GetWorldPosFromMapPos,id,CreateVector2D(x,y))
            if pos then n,w=query(pos.GetXY,pos) end
        end
    elseif p.world then
        instance,n,w=read(p.world.continent),read(p.world.x),read(p.world.y)
    end
    if type(n)~="number" or type(w)~="number" then return end
    for i=#layers,1,-1 do
        local part=layers[i]
        local d=part.data
        if d.instance==instance and (d~=atlas.forge or id==atlas.forge.zone) then
            local u,v=actions.localPoint(d,n,w)
            if app.onTerrain(d,u,v) then return actions.image(part,u,v) end
        end
    end
end

local function native(m,q,active)
    local styles=POIButtonUtil.Style
    if not m.poi then
        m.poi=CreateFrame("Button",nil,m.frame,"POIButtonTemplate")
        m.poi:SetPoint("CENTER")
        m.poi:SetSize(32,32)
        m.poi:EnableMouse(false)
    end
    m.poi:SetQuestID(q.id)
    m.poi:SetStyle(q.complete and styles.QuestComplete or styles.QuestInProgress)
    m.poi:SetSelected(active)
    m.poi:UpdateButtonStyle()
    m.poi:Show()
end
local function paint(m,q,active)
    m.frame.id=q.id
    if m.q and m.q.id==q.id and m.q.complete==q.complete and m.active==active then
        m.q=q
        return
    end
    m.q,m.active=q,active
    if m.disk then m.disk:Hide();m.glyph:Hide() end
    if POIButtonMixin and POIButtonUtil and pcall(native,m,q,active) then return end
    if m.poi then m.poi:Hide() end
    if not m.disk then
        m.disk=m.frame:CreateTexture(nil,"ARTWORK")
        m.glyph=m.frame:CreateTexture(nil,"OVERLAY")
        m.disk:SetPoint("CENTER")
        m.glyph:SetPoint("CENTER")
        m.disk:SetSize(24,24)
    end
    local size=q.complete and 20 or 14
    m.glyph:SetSize(size,size)
    local icon=q.complete and "UI-QuestIcon-TurnIn-Normal" or (active and "Quest-In-Progress-Icon-Brown" or "Quest-In-Progress-Icon-yellow")
    if pcall(m.disk.SetAtlas,m.disk,active and "UI-QuestPoi-QuestNumber-SuperTracked" or "UI-QuestPoi-QuestNumber")
        and pcall(m.glyph.SetAtlas,m.glyph,icon) then m.glyph:Show()
    else m.disk:SetTexture("Interface\\GossipFrame\\ActiveQuestIcon") end
    m.disk:Show()
end
local function tooltip(m)
    local extras=BazQuest and BazQuest.Tracker and BazQuest.Tracker.QuestExtras
    local tip,q=GameTooltip,m.q
    if not (extras and query(extras.ShowTooltip,extras,m.frame)) then
        tip:SetOwner(m.frame,"ANCHOR_NONE")
        tip:SetText(q.title or ("Quest "..q.id),1,.82,0)
        if q.complete then tip:AddLine("Ready for turn-in",1,.82,0)
        else
            for _,r in ipairs(query(C_QuestLog and C_QuestLog.GetQuestObjectives,q.id) or {}) do
                local text=read(r.text)
                if text then tip:AddLine(text,.93,.93,.93,true) end
            end
        end
    end
    if m.areas then
        for i=2,#m.areas do
            local other=m.areas[i]
            tip:AddLine(other.title or ("Quest "..other.id),1,.82,0,true)
            for _,r in ipairs(query(C_QuestLog and C_QuestLog.GetQuestObjectives,other.id) or {}) do
                local text=read(r.text)
                if text then tip:AddLine(text,.93,.93,.93,true) end
            end
        end
    elseif q.id==selected() then tip:AddLine("Click again to stop tracking",.35,.95,.85)
    elseif canRoute() then tip:AddLine("Click to route with BazGPS",.35,.95,.85)
    elseif C_SuperTrack then tip:AddLine("Click to track this quest",.35,.95,.85) end
    local side=m.dx>0 and "RIGHT" or "LEFT"
    local edge=m.dy>0 and "BOTTOM" or "TOP"
    tip:ClearAllPoints()
    tip:SetPoint(edge..side,m.frame,edge..(side=="LEFT" and "RIGHT" or "LEFT"),side=="LEFT" and 6 or -6,0)
    tip:Show()
end

-- Give BazGPS's world-map renderer private pools and camera coordinates.
-- Never reparent its stock frames or change its active plan or animation.
local function newTrail(view,actions,place)
    local r={frame=view,lines={},badges={},marching={},phase=0}
    local function hide()
        if not r.plan then return end
        for _,pair in ipairs(r.lines) do pair[1]:Hide();pair[2]:Hide() end
        for _,badge in ipairs(r.badges) do badge:Hide() end
        r.beacon:Hide()
        r.plan,r.pieces,r.markers,r.marching=nil,nil,nil,{}
    end
    function r:Project(p)
        local x,y=place(p)
        if x then return x-self.left,y-self.topY end
    end
    function r:Marker(...)
        local count=#self.badges
        self.overlay.Marker(self,...)
        local badge=self.badges[count+1]
        if badge then
            -- Stock hover scripts target the stock map. BazMap handles its
            -- own mouse input, including a quest on top of the destination.
            badge:SetScript("OnEnter",nil)
            badge:SetScript("OnLeave",nil)
            badge:EnableMouse(false)
            if badge.SetMouseMotionEnabled then badge:SetMouseMotionEnabled(false) end
        end
    end
    local function cache(routes,layers)
        local first=layers[1]
        local yards=first.data.size*(1600/3)/first.width
        if not r.beacon then
            r.top=CreateFrame("Frame",nil,view)
            r.top:SetAllPoints(view)
            r.top:EnableMouse(false)
            r.beacon=view:CreateTexture(nil,"ARTWORK",nil,7)
            r.beacon:SetTexture("Interface\\AddOns\\BazGPS\\Routes\\Media\\Ring")
        end
        r.plan,r.base,r.city=routes.plan,first.data,layers[3]~=nil
        r.overlay=routes.MapOverlay
        r.Clip,r.Line=r.overlay.Clip,r.overlay.Line
        r.walked,r.yardsX,r.yardsY={},yards,yards
        r.pieces,r.markers=routes.engine.MapRoute:Pieces(r.plan,0,place)
        for _,piece in ipairs(r.pieces) do
            local along=0
            piece.yards={}
            for i,p in ipairs(piece.points) do
                local x,y=p.x*yards,p.y*yards
                local prev=piece.yards[i-1]
                if prev then along=along+sqrt((x-prev.x)^2+(y-prev.y)^2) end
                piece.yards[i]={x=x,y=y,along=along}
            end
        end
    end
    local function shift(p)
        p.u,p.v=p.u or p.x,p.v or p.y
        p.x,p.y=p.u-r.left,p.v-r.topY
    end
    local function render(c,changed)
        local routes=BazGPS and BazGPS.Routes
        local model=routes and routes.model
        local gps=routes and module()
        if not (gps and routes.point and routes.plan and routes.MapOverlay and routes.MapOverlay.Render
            and routes.engine and routes.engine.MapRoute and gps:GetSetting("routesEnabled")
            and gps:GetSetting("routesMap")~=false) or (model and (model.replan or model.finished)) then
            hide()
            return
        end
        local player=actions.player
        local index=model and model.index or 1
        local anim=gps:GetSetting("routesMapAnimate")~=false
        local combat=InCombatLockdown()
        if r.plan~=routes.plan or r.base~=c.layers[1].data or r.city~=(c.layers[3]~=nil) then
            cache(routes,c.layers)
            changed=true
        end
        local px,py
        if player.data then
            for _,layer in ipairs(c.layers) do
                if player.data==layer.data then px,py=actions.image(layer,player.u,player.v);break end
            end
        end
        if changed then
            r.left,r.topY=c.cx-c.W/(2*c.scale),c.cy-c.H/(2*c.scale)
            for _,piece in ipairs(r.pieces) do for _,p in ipairs(piece.points) do shift(p) end end
            for _,p in ipairs(r.markers) do shift(p) end
        elseif px==r.px and py==r.py and index==r.index and anim==r.anim and combat==r.combat then return end
        r.px,r.py,r.index,r.anim,r.combat=px,py,index,anim,combat
        r.mapID=player.zone or 0
        local viewport={l=0,t=0,r=c.W/c.scale,b=c.H/c.scale,w=c.scale,h=c.scale,scale=1}
        -- Walked() uses the unshifted yard coordinates above.
        r.overlay.Render(r,viewport,index,px,py)
        r.beacon:SetAlpha(.5)
    end
    function r:refresh(c,changed)
        if not c or not pcall(render,c,changed) then hide() end
    end
    function r:tick(dt)
        if not self.plan or not self.anim then return end
        self.phase=(self.phase+dt*.65)%1
        for _,item in ipairs(self.marching) do
            item[1]:SetTexCoord(item[2]-self.phase,item[3]-self.phase,0,1)
        end
        self.beacon:SetAlpha(.45+.2*math.sin(GetTime()*3.25))
    end
    return r
end

-- Zero is a hint, not a guarantee. Only positive coordinate hits can
-- override it. A nil, restricted or unavailable count follows the normal path.
local startingGrid=768
local zeroCheck="no hits (quick zero check)"
local function retryTrace(q,reason)
    return reason~=zeroCheck and (q.blobs~=0 or reason~="no hits")
end

-- Seed boundary walks on a coarse zone grid, then follow only cells crossed
-- by the outline. Keep coordinates in map space until the contour closes.
local function newTrace(f,q,book,actions,N,dense,meter)
    local cells=dense and 96 or 48
    local stride=N/cells
    local queue,seen,values,edges={},{},{},{}
    local cursor,head,hits,failed=0,1,0,false
    local nearest,hitX,hitY=math.huge
    local quick=q.blobs==0 and N==startingGrid and not dense
    local function inside(x,y)
        if x<0 or y<0 or x>N or y>N then return false end
        local k=y*(N+1)+x
        if values[k]==nil then
            meter.calls=meter.calls+1
            local ok,id=pcall(f.UpdateMouseOverTooltip,f,x/N,y/N)
            if not ok then failed="hit query error";return false end
            if issecretvalue and issecretvalue(id) then failed="restricted hit";return false end
            if id and id~=0 and id~=q.id then failed="different quest returned";return false end
            values[k]=id==q.id
            if values[k] then
                local d=q.x and ((x/N-q.x)^2+(y/N-q.y)^2) or 0
                if d<nearest then nearest,hitX,hitY=d,x/N,y/N end
            end
        end
        return values[k]
    end
    local function push(x,y)
        local k=(y+1)*(N+2)+x+1
        if not seen[k] then
            seen[k]=true
            queue[#queue+1]={x,y}
        end
    end
    local function seed(x,y,dx,dy,hit,step)
        step=step or stride
        if inside(x+dx*step,y+dy*step)==hit then return end
        local lo,hi=0,step
        while hi-lo>1 do
            local mid=math.floor((lo+hi)/2)
            if inside(x+dx*mid,y+dy*mid)==hit then lo=mid else hi=mid end
        end
        push(x+dx*lo,y+dy*lo)
    end
    -- A cheap exception check for a zero count. Sample the objective
    -- neighborhood and a sparse zone grid. An empty automatic pass
    -- costs at most 106 queries on the 768-unit starting grid.
    -- On a hit, seed that exact patch and run the full contour algorithm.
    local function checkZero()
        local function check(x,y)
            if not inside(x,y) then return end
            seed(x,y,1,0,true)
            seed(x,y,0,1,true)
            return true
        end
        -- A manually verified hit still has to match this native frame.
        if meter.seedX and check(math.floor(meter.seedX*N+.5),math.floor(meter.seedY*N+.5)) then return end
        if q.x then
            local x,y=math.floor(q.x*N+.5),math.floor(q.y*N+.5)
            if check(x,y) then return end
            for i=-2,2 do
                for j=-2,2 do
                    if failed or check(x+i*N/96,y+j*N/96) then return end
                end
            end
        end
        for i=0,8 do
            for j=0,8 do
                if failed or check(i*N/8,j*N/8) then return end
            end
        end
    end
    local zone=book.byID[q.mapID].data
    local vertices={}
    local function point(x,y)
        -- Adjacent marching squares share exactly one half-grid vertex.
        local key=(2*y+1)*(2*N+3)+2*x+1
        if not vertices[key] then
            local u,v=book:point(q.mapID,x/N,y/N)
            local node={u,actions.surface(zone,u,v)}
            vertices[key]=node
            -- The leftmost horizontal crossing of an outer loop enters
            -- the fill. A hole exits it. Reuse the cell's cached corner.
            if x%1~=0 then node.column,node.entry=x,not inside(x-.5,y) end
        end
        return vertices[key]
    end
    local function edge(a,b)
        a[#a+1]=b
        b[#b+1]=a
        edges[#edges+1]=a
        edges[#edges+1]=b
        edges[#edges+1]=false
    end
    local function walk(x,y)
        local a,b,c,d=inside(x,y),inside(x+1,y),inside(x+1,y+1),inside(x,y+1)
        local t,r,s,l
        if a~=b then t=point(x+.5,y);push(x,y-1) end
        if b~=c then r=point(x+1,y+.5);push(x+1,y) end
        if c~=d then s=point(x+.5,y+1);push(x,y+1) end
        if d~=a then l=point(x,y+.5);push(x-1,y) end
        if t and r and s and l then
            if a then edge(t,l);edge(r,s) else edge(t,r);edge(s,l) end
        elseif t then edge(t,r or s or l)
        elseif r then edge(r,s or l)
        elseif s then edge(s,l) end
    end
    -- Low-pass each loop independently. Use simultaneous updates so
    -- traversal order never biases the curve. Bound shrinkage at narrow tips.
    local function smooth()
        local u,v=book:point(q.mapID,0,0)
        local U,V=book:point(q.mapID,1,1)
        local dx,dy=abs(U-u)/N,abs(V-v)/N
        for _,node in pairs(vertices) do
            if #node~=4 then return false end
            node.x,node.y=node[1],node[2]
        end
        local parts=0
        for _,first in pairs(vertices) do
            if not first.visited then
                local last,node,left=nil,first
                repeat
                    if node.visited then return false end
                    node.visited=true
                    if node.column and (not left or node.column<left.column) then left=node end
                    last,node=node,node[3]==last and node[4] or node[3]
                until node==first
                if not left then return false end
                if left.entry then parts=parts+1 end
            end
        end
        for pass=1,6 do
            for _,v in pairs(vertices) do
                local a,b=v[3],v[4]
                v.nextX=.5*v[1]+.25*(a[1]+b[1])
                v.nextY=.5*v[2]+.25*(a[2]+b[2])
            end
            for _,v in pairs(vertices) do
                v[1],v[2]=v.nextX,v.nextY
            end
        end
        for _,v in pairs(vertices) do
            v[1]=math.max(v.x-dx,math.min(v.x+dx,v[1]))
            v[2]=math.max(v.y-dy,math.min(v.y+dy,v[2]))
            v[3],v[4],v.x,v.y,v.nextX,v.nextY=nil,nil,nil,nil,nil,nil
            v.visited,v.column,v.entry=nil,nil,nil
        end
        return parts
    end
    local side=cells+1
    local baseline,refine
    return function()
        if quick then
            quick=false
            checkZero()
            if failed then return false,failed end
            if not hitX then return false,zeroCheck end
        end
        for i=1,128 do
            -- A cell can make eleven fresh queries (two 16-unit binary
            -- searches plus the origin). Leave one for hit validation.
            -- Yield between cells, never count a budget stop as a miss.
            if meter.calls+12>meter.limit then return end
            if failed then return baseline or false,failed end
            if #queue>480 then return baseline or false,"outline too complex" end
            if cursor<side*side then
                local x,y=(cursor%side)*stride,math.floor(cursor/side)*stride
                local hit=inside(x,y)
                if hit then hits=hits+1 end
                if x<N then seed(x,y,1,0,hit) end
                if y<N then seed(x,y,0,1,hit) end
                cursor=cursor+1
            elseif q.x and cursor<side*side+289 then
                -- Also use the probe's 17x17 grid around the marker. A
                -- narrow or offset patch can fall between zone samples.
                local i=cursor-side*side
                -- A dense retry must also fill gaps in the local grid.
                local step=math.max(1,math.floor(N/(dense and 256 or 128)+.5))
                local x=math.floor(q.x*N+.5)+(i%17-8)*step
                local y=math.floor(q.y*N+.5)+(math.floor(i/17)-8)*step
                if x>=0 and y>=0 and x<=N and y<=N then
                    local hit=inside(x,y)
                    if x+step<=N then seed(x,y,1,0,hit,step) end
                    if y+step<=N then seed(x,y,0,1,hit,step) end
                end
                cursor=cursor+1
            elseif refine and refine<cells*cells then
                -- The native count is not a polygon count. If it hints at
                -- another patch, sample each coarse cell center once. A
                -- changed diagonal seeds a new walk. Reuse the original
                -- corners and skip every previously visited boundary.
                local x,y=(refine%cells)*stride,math.floor(refine/cells)*stride
                local half=stride/2
                if not inside(x,y) and inside(x+half,y+half) then
                    seed(x,y,1,1,false,half)
                end
                refine=refine+1
            elseif head<=#queue then
                local cell=queue[head]
                head=head+1
                walk(cell[1],cell[2])
            else
                if not hitX then return false,"no hits" end
                if #edges<12 or hits==side*side then return baseline or false,"no usable boundary" end
                local parts=smooth()
                if not parts then return baseline or false,"open boundary" end
                if baseline then
                    if parts==0 then return baseline end
                    parts=parts+baseline.parts
                    for _,edge in ipairs(baseline.edges) do edges[#edges+1]=edge end
                end
                local bands=app.sliceArea(edges)
                if #bands==0 or #bands>384 then return baseline or false,"invalid fill" end
                local mesh={bands=bands,edges=edges,nearest=nearest,hitX=hitX,hitY=hitY,parts=parts}
                if not baseline and not dense and positive(q.blobs) and q.blobs>parts then
                    -- Preserve the first good mesh if the extra pass fails.
                    baseline,refine,vertices,edges=mesh,0,{},{}
                    return
                end
                return mesh
            end
        end
    end
end

-- Limit rendering cost without discarding an entire large polygon.
local function adaptiveTrace(f,q,book,actions,meter)
    local resolution,dense=startingGrid,false
    local step=newTrace(f,q,book,actions,resolution,dense,meter)
    return function()
        local mesh,reason=step()
        if mesh==false then
            if (reason=="outline too complex" or reason=="invalid fill") and resolution>96 then
                resolution=resolution/2
            elseif (reason=="no usable boundary" or reason=="no hits") and not dense then
                dense=true
            else
                return false,reason
            end
            step=newTrace(f,q,book,actions,resolution,dense,meter)
        elseif mesh then
            mesh.resolution=resolution
            return mesh
        end
    end
end

-- A reusable layer below the pins. Only screen transforms change on zoom.
local function newAreaLayer(view)
    local layer=CreateFrame("Frame",nil,view)
    layer:Hide()
    layer:SetAllPoints(view)
    layer:SetFrameLevel(view:GetFrameLevel()+1)
    layer:EnableMouse(false)
    local fill,lines={},{}
    local last,px,py,size,width,height
    return function(mesh,part,camera,opacity)
        if not mesh then layer:Hide();return end
        local span=part.width*camera.scale
        local left,top=(part.x-camera.cx)*camera.scale,(part.y-camera.cy)*camera.scale
        layer:SetAlpha(opacity)
        -- Reopening the same view needs only a Show, even for a complex contour.
        if mesh==last and left==px and top==py and span==size and camera.W==width and camera.H==height then
            layer:Show()
            return layer:IsVisible()
        end
        last=nil
        local used=0
        for _,b in ipairs(mesh.bands) do
            local x,X=left+b[1]*span,left+b[2]*span
            local y,Y=top+b[7]*span,top+b[8]*span
            if x<camera.W/2 and X>-camera.W/2 and y<camera.H/2 and Y>-camera.H/2
                and X-x>.01 and Y-y>.01 then
                used=used+1
                local t=fill[used]
                if not t then
                    t=layer:CreateTexture(nil,"ARTWORK")
                    t:SetColorTexture(.07,.23,1,.48)
                    if t.SetSnapToPixelGrid then t:SetSnapToPixelGrid(false) end
                    if t.SetTexelSnappingBias then t:SetTexelSnappingBias(0) end
                    fill[used]=t
                end
                app.placeAreaBand(t,view,b,span,left,top)
                t:Show()
            end
        end
        if used==0 then layer:Hide();return false end
        for i=used+1,#fill do fill[i]:Hide() end
        local n=0
        for i=1,#mesh.edges,3 do
            local a,b=mesh.edges[i],mesh.edges[i+1]
            n=n+1
            local line=lines[n]
            if not line then
                line=layer:CreateLine(nil,"OVERLAY")
                line:SetThickness(2)
                line:SetColorTexture(.15,.65,1,.85)
                lines[n]=line
            end
            line:SetStartPoint("CENTER",view,left+a[1]*span,-top-a[2]*span)
            line:SetEndPoint("CENTER",view,left+b[1]*span,-top-b[2]*span)
            line:Show()
        end
        for i=n+1,#lines do lines[i]:Hide() end
        last,px,py,size,width,height=mesh,left,top,span,camera.W,camera.H
        layer:Show()
        return layer:IsVisible()
    end
end

function app.NewQuestMap(view,book,actions)
    local self={pool={},count=0,rows={},dirty=true,poll=0,elapsed=0}
    local camera
    local function place(p) return project(camera.layers,book,actions,p) end
    local trail=newTrail(view,actions,place)
    self.trail=trail
    -- Sample in normalized zone coordinates and project only the final mesh.
    local blob,blobID,blobMap
    local probe,scanner
    local cache,misses,job={},{}
    local function miss(q,reason,draw)
        local k=q.areaKey
        local m=misses[k] or {}
        cache[k],misses[k]=false,m
        m.reason,m.draw,m.retry=reason,draw or "called",nil
        local transient=retryTrace(q,reason)
        m.after=transient and GetTime and GetTime()+15
        if transient and reason~="paint error" and not m.delayed then
            self.retryDelay=self.retryDelay or 1.5
        end
    end
    -- DrawBlob has no documented return. A completed call is not proof
    -- of a region. Only coordinate hits can establish that.
    local meters,total={}, {calls=0,peak=0,draws=0}
    local function requestBlob(q)
        local m=meters[q.areaKey] or {calls=0,peak=0,draws=0}
        meters[q.areaKey]=m
        total.draws,m.draws=total.draws+1,m.draws+1
        if not pcall(blob.DrawBlob,blob,q.id,true) then error("DrawBlob error",0) end
    end
    local candidates,areas,renderers,displayed={},{},{},{}
    -- nil means all zones. A missing or restricted player map must never
    -- fall back to the map under the cursor or the last known zone.
    local areaZone
    local function currentOnly() return actions.setting("questAreaScope","all")=="current" end
    local function scopeZone()
        if currentOnly() then
            local id=query(C_Map and C_Map.GetBestMapForUnit,"player")
            return positive(id) and id or 0
        end
    end
    local warm,wake,recent
    local reveal,viewAlpha
    local function revealMap()
        if reveal then view:SetAlpha(viewAlpha);reveal=nil end
    end
    local report="No quest area displayed."
    local function stopSampling()
        job,blobID=nil,nil
        if blob then blob:Hide() end
    end
    local function hideArea(keepJob)
        revealMap()
        report="No quest area displayed."
        if not keepJob then stopSampling() end
        candidates,areas,displayed={},{},{}
        for _,paint in pairs(renderers) do paint() end
        self:hoverArea()
    end
    local function createArea()
        -- Coordinate queries require a visible parent even while M is closed.
        local f=CreateFrame("QuestPOIFrame",nil,UIParent)
        f:Hide()
        f:EnableMouse(false)
        f:SetFrameLevel(view:GetFrameLevel()+1)
        f:SetFillTexture("Interface\\WorldMap\\UI-QuestBlob-Inside")
        f:SetBorderTexture("Interface\\WorldMap\\UI-QuestBlob-Outside")
        -- Forever needs a shown frame for coordinate queries. Suppress
        -- only its artwork, before the first DrawBlob, including probes.
        f:SetFillAlpha(0)
        f:SetBorderAlpha(0)
        f:SetBorderScalar(1)
        return f
    end
    local function sampleArea(a,retry)
        local q=a.q
        if not blob then
            local ok,f=pcall(createArea)
            blob=ok and f or false
            if not blob then return end
        end
        -- Query a complete, centered 3:2 zone. The map viewport can crop
        -- or magnify the terrain independently of this coordinate system.
        if retry or blobID~=q.id or blobMap~=q.mapID or (job and job.key~=q.areaKey) then
            -- Native hit regions can retain the previous draw size. Keep
            -- one coordinate system across retries, quests and window resizes.
            if not blobMap then
                blob:SetSize(1002,668)
                blob:SetPoint("CENTER",UIParent,"CENTER")
            end
            blob:DrawNone()
            blob:SetMapID(q.mapID)
            blob:Show()
            requestBlob(q)
            blobID,blobMap=q.id,q.mapID
        end
        if not probe and (retry or not job or job.key~=q.areaKey) then
            report="Tracing quest "..q.id.."."
            local m=meters[q.areaKey]
            job={key=q.areaKey,q=q,retry=retry,wait=true,meter=m,step=adaptiveTrace(blob,q,book,actions,m)}
        end
    end

    -- One sampler, independent of the camera. Never start a second trace
    -- while a background sample for this same set is still useful.
    local function schedule()
        if blob==false or probe then return end
        if not app.sliceArea then return stopSampling() end
        local best,priority
        for _,a in ipairs(warm or areas) do
            local q=a.q
            local failure=misses[q.areaKey]
            if cache[q.areaKey]==nil or (failure and failure.retry) then
                local rank=job and job.key==q.areaKey and 4 or q.blobs==0 and -1 or q.id==self.focusID and 3
                    or q.id==self.selected and 2 or a.onScreen and 1 or 0
                if not best or rank>priority then best,priority=a,rank end
            end
        end
        if not best then stopSampling()
        elseif warm or not actions.zooming() then
            local ok,err=pcall(sampleArea,best)
            if not ok then
                stopSampling()
                miss(best.q,err=="DrawBlob error" and "draw rejected" or "sampler setup failed",
                    err=="DrawBlob error" and "error" or "not called")
                report="Quest area sampling failed: "..tostring(err)
                return schedule()
            end
        end
    end
    local function drawArea(a)
        local mesh=cache[a.q.areaKey]
        if not mesh then return end
        local ok,visible=pcall(a.paint,mesh,a.part,camera,self.areaOpacity)
        a.clipped=ok and not visible
        if ok and visible then
            a.mesh=mesh
            report="Traced quest "..a.q.id.." • "..#mesh.bands.." strips • grid "..mesh.resolution
        elseif not ok then
            a.paint()
            miss(a.q,"paint error")
            report="Quest area drawing failed: "..tostring(visible)
        end
    end
    -- A camera pass replaces the candidate list. Only carry over meshes
    -- that still belong to it, reprojected with the current camera. New
    -- layers and their hover targets become visible in one Lua callback.
    local function present()
        local ready=true
        if blob~=false and app.sliceArea then
            for _,a in ipairs(areas) do
                if a.q.blobs~=0 and cache[a.q.areaKey]==nil then ready=false;break end
            end
        end
        local keep={}
        for _,a in ipairs(areas) do
            local key=a.q.areaKey
            if cache[key] and (ready or displayed[key]) then
                if not a.mesh then drawArea(a) end
                if a.mesh then keep[key]=true end
            else a.mesh=nil;a.paint() end
        end
        displayed=keep
        if ready then revealMap() end
        return ready
    end
    local function include(q)
        if q.complete then return end
        local r=book.byID[q.mapID]
        if not r then return end
        local part
        for _,p in ipairs(camera.layers) do if p.data==r.data then part=p;break end end
        if not part then return end
        -- Use the map rectangle for culling even if its marker is missing
        -- or falls outside the chart. Actual hits determine the blue area.
        local u,v=book:point(q.mapID,q.x or 0,q.y or 0)
        if not u then return end
        local x,y=actions.image(part,u,v)
        local scale=camera.scale
        local pixels=part.width*scale/(r.data.size*1600/3)
        local w,h=abs(r.dw)*pixels,abs(r.dn)*pixels*math.cos(r.data.angle)
        local dx,dy=(x-camera.cx)*scale,(y-camera.cy)*scale
        local left,top=dx-(q.x or 0)*w,dy-(q.y or 0)*h
        local X,Y=camera.W/2,camera.H/2
        if left>X or top>Y or left+w < -X or top+h < -Y then return end
        candidates[#candidates+1]={q=q,part=part,onScreen=q.x and abs(dx)<=X and abs(dy)<=Y}
    end

    -- Filter only the overlay queue. Keep each visible candidate's original
    -- layer index so removing an earlier zone never shifts or repaints a
    -- retained mesh. Pins, tracking and the camera stay untouched.
    local function filterAreas(scope,opening)
        if areaZone~=scope then self:hoverArea() end
        areaZone=scope
        areas=scope and {} or candidates
        for i,a in ipairs(candidates) do
            if not scope or a.q.mapID==scope then
                renderers[i]=renderers[i] or newAreaLayer(view)
                a.paint=renderers[i]
                if scope then areas[#areas+1]=a end
            else
                a.mesh=nil
                if renderers[i] then renderers[i]() end
            end
        end
        for i,paint in pairs(renderers) do if i>#candidates then paint() end end
        if job and scope and job.q.mapID~=scope then stopSampling() end
        schedule()
        if not present() and opening and job then
            -- Only a cold opening can hold the canvas. Never wait on a
            -- missing contour, zoom animation or the separate map controls.
            reveal,viewAlpha=.08,view:GetAlpha() or 1
            view:SetAlpha(0)
        end
    end

    -- Test the same sloped strips used for drawing, including holes.
    local function contains(a,x,y)
        local p=a.part
        local u=(camera.cx+x/camera.scale-p.x)/p.width
        local v=(camera.cy+y/camera.scale-p.y)/p.width
        for _,b in ipairs(a.mesh.bands) do
            if b[1]>u then break end
            if u<=b[2] and v>=b[7] and v<=b[8] then
                local t=(u-b[1])/(b[2]-b[1])
                if v>=b[3]+t*(b[5]-b[3]) and v<=b[4]+t*(b[6]-b[4]) then return true end
            end
        end
    end
    local owner,hoverKey
    function self:hoverArea(x,y)
        local matches,key
        if x and camera and self.areaOpacity>=.45 then
            for _,a in ipairs(areas) do
                if a.mesh and contains(a,x,y) then
                    matches=matches or {}
                    matches[#matches+1]=a.q
                    key=(key or "").."|"..a.q.areaKey
                end
            end
        end
        if key==hoverKey then return end
        hoverKey=key
        if owner and GameTooltip:IsOwned(owner) then GameTooltip:Hide() end
        if not matches then return end
        owner=owner or CreateFrame("Frame",nil,view)
        owner:EnableMouse(false)
        owner:ClearAllPoints()
        owner:SetPoint("CENTER",view,"CENTER",x,-y)
        owner:SetSize(1,1)
        owner.id=matches[1].id
        tooltip({frame=owner,q=matches[1],dx=x,dy=y,areas=matches})
    end
    local function runTrace(step,priority)
        local clock=debugprofilestop
        local start=clock and clock()
        for i=1,reveal and 32 or priority and 12 or 4 do
            local result,why=step()
            if result~=nil then return result,why end
            if job.meter.calls+12>job.meter.limit then break end
            if start and clock()-start>=((reveal or priority) and 1.2 or .5) then break end
        end
    end
    -- Compare a fully transparent frame with the active sampler.
    local function stopProbe()
        probe=nil
        if scanner then scanner:Hide() end
    end
    local function prepareScanner(q)
        scanner=scanner or createArea()
        scanner:SetSize(1024,682)
        scanner:SetPoint("CENTER",view,"CENTER")
        scanner:SetAlpha(0)
        scanner:SetMapID(q.mapID)
        scanner:Show()
        scanner:DrawNone()
        scanner:DrawBlob(q.id,true)
    end
    function self:probeArea()
        local mesh=self.activeQuest and cache[self.activeQuest.areaKey]
        if mesh then
            local q=self.activeQuest
            local marker=q.x and ("%.2f, %.2f"):format(q.x*100,q.y*100) or "unavailable"
            print(("BazMap • Quest %d on %d, marker %s, nearest area %.2f, %.2f"):format(
                q.id,q.mapID,marker,mesh.hitX*100,mesh.hitY*100))
        else
            print("BazMap • "..report)
        end
        stopProbe()
        local q=self.activeQuest
        if q and camera and blob~=false then
            for _,a in ipairs(areas) do
                if a.q.id==q.id then probe=true;sampleArea(a);probe=nil;break end
            end
        end
        if not camera or not q or q.complete or not blob or blobID~=q.id then
            print("BazMap • Click an unfinished quest marker, then move the cursor away from other markers.")
            return
        end
        if not blob.UpdateMouseOverTooltip then
            print("BazMap • Quest area coordinate queries are unavailable.")
            return
        end
        job=nil
        local isolated=pcall(prepareScanner,q)
        if not isolated and scanner then scanner:Hide() end
        probe={q=q,frame=isolated and scanner or blob,index=0,hits=0,wait=true}
        print("BazMap • Testing quest "..q.id.." on map "..q.mapID..". Keep the map open.")
    end
    local function sample(f,x,y)
        local ok,id=pcall(f.UpdateMouseOverTooltip,f,x,y)
        if not ok or (issecretvalue and issecretvalue(id)) then return end
        if id==nil or id==0 then return false end
        if id==probe.q.id then return true end
    end
    local function stepProbe()
        local p=probe
        local q=p.q
        if not self.activeQuest or self.activeQuest.id~=q.id or self.activeQuest.mapID~=q.mapID
            or (p.frame==blob and blobID~=q.id) then
            stopProbe()
            schedule()
            print("BazMap • Quest area test cancelled because the selection changed.")
            return
        end
        if p.wait then p.wait=false;return end
        -- Dense around the marker, then cover the zone for detached areas.
        local localCount=q.x and 289 or 0
        local total=localCount+32*32
        for i=p.index,math.min(total-1,p.index+63) do
            local x,y
            if i<localCount then
                x=math.max(0,math.min(1,q.x+(i%17-8)/128))
                y=math.max(0,math.min(1,q.y+(math.floor(i/17)-8)/128))
            else
                x,y=((i-localCount)%32+.5)/32,(math.floor((i-localCount)/32)+.5)/32
            end
            local hit=sample(p.frame,x,y)
            if hit==nil then
                p.failed=true
                break
            elseif hit then
                p.hits=p.hits+1
                if not p.ix then p.ix,p.iy=x,y end
            elseif not p.ox then p.ox,p.oy=x,y end
            p.index=i+1
        end
        if not p.failed and p.index<total then return end
        -- Alternate in/out within one frame to rule out cursor movement.
        local pass=not p.failed and p.ix and p.ox
        for i=1,4 do
            pass=pass and sample(p.frame,p.ix,p.iy)==true and sample(p.frame,p.ox,p.oy)==false
        end
        local mode=p.frame==blob and "visible" or "transparent"
        local result=p.failed and "query failed or restricted" or (p.hits.."/"..total.." hits")
        print("BazMap • "..mode.." frame • "..result.." • "..(pass and "PASS" or "inconclusive"))
        -- An explicit /bazmap questprobe can find a detached area even
        -- when the count is zero and the short automatic check missed it.
        local m,t=misses[q.areaKey],meters[q.areaKey]
        if pass and m and t and m.reason==zeroCheck then
            t.seedX,t.seedY,m.retry=p.ix,p.iy,true
        end
        if not pass and p.frame~=blob and blobID==q.id then
            scanner:Hide()
            probe={q=q,frame=blob,index=0,hits=0}
        else
            stopProbe()
            schedule()
        end
    end
    local function traceStep()
        if job.wait then
            job.wait=nil
            if job.retry then
                -- Refresh after a layout tick before reading the retry.
                blob:DrawNone()
                requestBlob(job.q)
            end
            return
        end
        local q=job.q
        local result,why=runTrace(job.step,not warm and (q.id==self.focusID or q.id==self.selected))
        -- A distant objective can be legitimate. Confirm it on a fresh
        -- draw at the same size before trusting the client coordinates.
        if result and (not q.x or result.nearest>.10^2) then
            if not job.retry then sampleArea(job,result);return end
            job.meter.calls=job.meter.calls+1
            if read(blob:UpdateMouseOverTooltip(job.retry.hitX,job.retry.hitY))~=q.id then
                return false,"inconsistent area coordinates"
            end
        end
        return result,why
    end
    local function advanceTrace()
        if not job or not blobID or (not warm and actions.zooming()) then return end
        local m=job.meter
        local before=m.calls
        local priority=not warm and (job.q.id==self.focusID or job.q.id==self.selected)
        -- Work limits, not client limits. Failed queries get a slower pass.
        m.limit=before+(misses[job.key] and 512 or reveal and 3072 or priority and 1536 or 768)
        local ok,result,why=pcall(traceStep)
        local calls=m.calls-before
        m.peak=math.max(m.peak,calls)
        total.peak,total.calls=math.max(total.peak,calls),total.calls+calls
        if not ok then why,result=result=="DrawBlob error" and "draw rejected" or "trace error",false end
        if result==nil then return end
        if result then
            cache[job.key],misses[job.key]=result,nil
        else
            local q=job.q
            miss(q,why,why=="draw rejected" and "error" or "called")
            report="No custom area • quest "..q.id.." • areas reported "..(q.blobs or "unknown").." • "..why
        end
        local checkedZero=job.q.blobs==0
        job=nil
        schedule()
        -- The next native draw was started inside this update and will
        -- already have had a layout pass when we return on the next tick.
        if job and reveal then job.wait=nil end
        -- Unconfirmed zero-count exceptions run after the real queue.
        -- They must not delay the first reveal of known areas.
        if not warm and (not job or (not checkedZero and job.q.blobs==0)) then present() end
    end
    local function scan(zone,opening)
        local rows,key=collect(zone)
        local changed=self.key~=key
        local retry=false
        local signal=opening or self.logDirty or self.areaDirty
        if changed or ((signal or self.dataReady) and next(misses)) then
            local keep,failed,stats={},{},{}
            for _,q in ipairs(rows) do
                local k=q.areaKey
                local m=misses[k]
                keep[k],failed[k],stats[k]=cache[k],m,meters[k]
                -- collect() always re-reads the count. A changed count or stage
                -- gets a fresh key. For an unchanged zero allow one late POI
                -- and one successful data signal, never a timer or reopen.
                local ready=self.dataReady and self.dataReady[q.id]
                if m and ((self.areaDirty and not m.poi) or (ready and not m.data)
                    or (retryTrace(q,m.reason)
                        and ((opening and not m.opened) or (self.logDirty and not m.logged)))
                    or ((signal or ready) and m.after and GetTime()>=m.after)) then
                    m.retry,retry=true,true
                    if ready then m.data=true end
                    if self.areaDirty then m.poi=true end
                    if opening then m.opened=true elseif self.logDirty then m.logged=true end
                end
            end
            cache,misses,meters=keep,failed,stats
        end
        self.logDirty,self.dataReady=nil,nil
        self.dirty,self.areaDirty,self.zone=false,nil,zone
        self.key,self.rows=key,rows
        return changed,retry
    end

    -- Work only after a burst of quest/zone events, or to finish an
    -- interrupted open. A closed viewer's player and camera can be stale.
    local events=CreateFrame("Frame",nil,UIParent)
    local function stopWarm()
        events:SetScript("OnUpdate",nil)
        warm,wake=nil,nil
    end
    local function warmTick(_,dt)
        if camera then stopWarm();return end
        if view:IsVisible() or not actions.setting("questMarkers",true) then
            stopSampling();stopWarm();return
        end
        if wake then
            wake=wake-dt
            if wake>0 then return end
            wake=nil
            local zone=query(C_Map and C_Map.GetBestMapForUnit,"player")
            if not positive(zone) then stopSampling();stopWarm();return end
            if zone~=self.zone then recent=nil end
            scan(zone)
            warm={}
            if #self.rows>0 then book:load() end
            local nearby=not currentOnly() and recent
            for _,q in ipairs(self.rows) do
                local here=q.mapID==zone
                if not q.complete and book.byID[q.mapID] and (here or nearby and nearby[q.mapID]) then
                    warm[#warm+1]={q=q,onScreen=here}
                end
            end
            schedule()
        end
        advanceTrace()
        if not job then stopWarm() end
    end
    local function queueWarm(delay)
        if not wake and blob~=false and app.sliceArea then
            wake=warm and 0 or delay
            events:SetScript("OnUpdate",warmTick)
        end
    end
    function app.RefreshQuestAreas()
        if camera then
            local scope=scopeZone()
            if scope~=areaZone then filterAreas(scope) end
        elseif not view:IsVisible() then
            queueWarm(0)
        end
    end
    for _,event in ipairs({"QUEST_LOG_UPDATE","QUEST_ACCEPTED","QUEST_REMOVED","QUEST_TURNED_IN",
        "QUEST_POI_UPDATE","QUEST_DATA_LOAD_RESULT","SUPER_TRACKING_CHANGED","ZONE_CHANGED_NEW_AREA",
        "ZONE_CHANGED","ZONE_CHANGED_INDOORS","PLAYER_ENTERING_WORLD"}) do
        pcall(events.RegisterEvent,events,event)
    end
    events:SetScript("OnEvent",function(_,event,id,success)
        self.dirty=true
        if event=="QUEST_POI_UPDATE" then self.areaDirty=true end
        if event=="QUEST_LOG_UPDATE" then self.logDirty=true end
        if camera and areaZone and (event=="ZONE_CHANGED_NEW_AREA" or event=="ZONE_CHANGED"
            or event=="ZONE_CHANGED_INDOORS" or event=="PLAYER_ENTERING_WORLD") then
            app.RefreshQuestAreas()
        end
        if event=="QUEST_DATA_LOAD_RESULT" then
            -- A load notification is not a new quest. Coalesce successes by
            -- ID, retaining the miss, retry flags and cumulative counters.
            if read(success) and positive(read(id)) and next(misses) then
                self.dataReady=self.dataReady or {}
                self.dataReady[id]=true
                self.poll=.15
            end
        elseif event=="QUEST_ACCEPTED" or event=="QUEST_REMOVED" or event=="QUEST_TURNED_IN" then
            -- An abandon and immediate reaccept can have identical coordinates.
            for _,q in ipairs(self.rows) do
                if q.id==read(id) then
                    cache[q.areaKey],misses[q.areaKey],meters[q.areaKey],displayed[q.areaKey],self.key=nil,nil,nil,nil,nil
                    if job and job.key==q.areaKey then stopSampling() end
                    break
                end
            end
            self.poll=.15
        end
        if not camera and not view:IsVisible() and event~="SUPER_TRACKING_CHANGED" then queueWarm(.12) end
    end)
    -- A snapshot only. Do not select quests, redraw the native frame, run
    -- hit tests, change the global POI map, or mutate the render queue.
    function app.ReportQuestAreas(arg)
        local filter=tonumber(arg)
        local zone=query(C_Map and C_Map.GetBestMapForUnit,"player")
        local skipped={}
        local rows=collect(zone,skipped)
        local current,eligible,visible,zeros={},0,0,0
        for _,a in ipairs(areas) do
            current[a.q.areaKey]=a
            local m=misses[a.q.areaKey]
            if m and m.reason==zeroCheck and not m.retry then zeros=zeros+1 else eligible=eligible+1 end
            if a.mesh and not reveal then visible=visible+1 end
        end
        local function value(v) return v==nil and "nil" or tostring(v) end
        local function shown(f) return f and f:IsShown() and 1 or 0 end
        local function state(q,k,a,m,mesh)
            if q.skip then return q.skip end
            if q.complete then return "complete" end
            if not actions.setting("questMarkers",true) then return "markers off" end
            if currentOnly() then
                if not positive(zone) then return "player zone unknown" end
                if q.mapID~=zone then return "other zone" end
            end
            if not camera then return view:IsVisible() and "inactive view" or "map closed" end
            if self.opacity==0 or self.areaOpacity==0 then return "zoom or chart fade" end
            if camera.quiet and q.id~=self.selected then return "quiet mode" end
            if not book.byID[q.mapID] then return "unsupported map" end
            if not a then
                for _,r in ipairs(self.rows) do
                    if r.areaKey==k then return "outside viewport or chart" end
                end
                return "awaiting log refresh"
            end
            if blob==false or not app.sliceArea then return "sampler unavailable" end
            if a.mesh then return reveal and "awaiting reveal" or "visible" end
            if job and job.key==k then return "tracing" end
            if m and not m.retry then return m.reason==zeroCheck and "zero reported" or "miss" end
            if not mesh then return "queued" end
            if a.clipped then return "shape outside viewport" end
            return "waiting for group"
        end
        local globalMap=query(C_QuestLog and C_QuestLog.GetMapForQuestPOIs)
        print(("BazMap areas [QB3]  player=%s  POI map=%s  scope=%s  log=%s  listed=%d  pins=%d  visible=%d/%d eligible  zero checks=%d"):format(
            value(zone),value(globalMap),currentOnly() and "current" or "all",value(skipped.total),
            #rows+#skipped,self.count,visible,eligible,zeros))
        print(("Trace session  native frames shown=%d/%d  job=%s  DrawBlob=%d  hit tests=%d  peak/tick=%d"):format(
            shown(blob)+shown(scanner),(blob and 1 or 0)+(scanner and 1 or 0),
            job and job.q.id or "idle",total.draws,total.calls,total.peak))
        local printed=false
        local function line(q)
            if filter and q.id~=filter then return end
            local k=q.areaKey
            local a,m,mesh,t=current[k],misses[k],cache[k],meters[k]
            local tracing=job and job.key==k
            local draw=tracing and "called" or m and m.draw or t and "called" or "-"
            local trace=tracing and "running" or mesh and ("grid "..mesh.resolution.." parts="..mesh.parts) or m and m.reason or "-"
            local name=type(q.title)=="string" and q.title:gsub("|","||") or "(unnamed)"
            local count=GetQuestPOIBlobCount and value(q.blobs) or "API absent"
            print(("%d %s  map=%s (%s) pin=%s blobs=%s  draw=%s x%d  trace=%s  calls=%d peak=%d  [%s]"):format(
                q.id,name,value(q.mapID),q.source or "-",value(q.pin and q.pin.mapID),count,
                draw,t and t.draws or 0,trace,t and t.calls or 0,t and t.peak or 0,state(q,k,a,m,mesh)))
            printed=true
        end
        for _,q in ipairs(rows) do line(q) end
        for _,q in ipairs(skipped) do line(q) end
        if filter and not printed then print("BazMap areas  No readable entry for quest "..filter) end
    end

    function self:overlap(x,y,hw,hh)
        if not x then return end
        for i=1,self.count do
            local m=self.pool[i]
            if abs(x-m.dx)<hw+m.radius and abs(y-m.dy)<hh+m.radius then return m end
        end
    end
    local function hit(x,y)
        if self.opacity and self.opacity>=.45 then return self:overlap(x,y,0,0) end
    end
    function self:hover(x,y)
        local m=hit(x,y)
        if m~=self.focus or (m and self.focusID~=m.q.id) then
            if self.focus and GameTooltip:IsOwned(self.focus.frame) then GameTooltip:Hide() end
            self.focus,self.focusID,self.wait=m,m and m.q.id,0
            if m then schedule() end
        end
        return m
    end
    function self:click(x,y)
        local m=hit(x,y)
        if not m then return end
        self:hover()
        local id=m.q.id
        if id==selected() then
            local gps=module()
            if gps and read(gps.questID)==id and BazGPS.ClearNavigation then
                BazGPS:ClearNavigation(false)
            elseif C_SuperTrack then
                query(C_SuperTrack.SetSuperTrackedQuestID,0)
            end
        elseif not (canRoute() and pcall(BazGPS.TrackQuest,BazGPS,id)) and C_SuperTrack then
            query(C_SuperTrack.SetSuperTrackedQuestID,id)
        end
        self.dirty=true
        actions.draw()
        return true
    end
    local function clearFrom(index)
        for i=index,#self.pool do
            local m=self.pool[i]
            m.frame:Hide()
            if m.leader then m.leader:Hide() end
        end
        if self.focus and (not self.focus.frame:IsShown() or self.focus.q.id~=self.focusID) then self:hover() end
    end
    function self:clear()
        stopProbe()
        local closing=not view:IsVisible()
        if closing and camera then
            recent={}
            for _,a in ipairs(areas) do recent[a.q.mapID]=true end
            if job or self.dirty then queueWarm(0) end
        end
        camera,self.activeQuest=nil,nil
        hideArea(closing and wake)
        self.count,self.dirty=0,true
        clearFrom(1)
        trail:refresh(nil)
    end
    function self:camera(layers,cx,cy,scale,W,H,hits,quiet,services,transport,group,extra)
        local opening=not camera
        local zone=actions.player.data and actions.player.zone
        if opening then stopWarm() end
        local moved=opening or self.zone~=zone
        if moved or self.dirty then scan(zone,opening) end
        camera={layers=layers,cx=cx,cy=cy,scale=scale,W=W,H=H,quiet=quiet}
        trail:refresh(camera,true)
        self.count=0
        self.selected=selected()
        -- Use map units per yard so changing window size or switching
        -- charts keeps the fade tied to the spacing of nearby objectives.
        local part=layers[1]
        local density=scale*part.width/(part.data.size*1600/3)
        local t=math.min(1,math.max(0,(density-.12)/.10))
        self.opacity=t*t*(3-2*t)
        -- The world viewer updates the Ironforge fade even offscreen.
        self.areaOpacity=layers.city and layers.city.fade or self.opacity
        if self.areaOpacity<.45 then self:hoverArea() end
        if self.opacity<.45 and self.focus then self:hover() end
        self.activeQuest=nil
        if self.opacity==0 or not actions.setting("questMarkers",true) then clearFrom(1);hideArea();return end
        local radius=12+extra*.5
        local function blocked(x,y)
            if abs(x)>W*.5-radius or abs(y)>H*.5-radius or self:overlap(x,y,radius,radius) then return true end
            for _,hit in ipairs(hits) do
                if abs(x-hit.x)<12+radius and y>hit.y-27-radius and y<hit.y+4+radius then return true end
            end
        end
        local function show(q,active)
            local u,v=place(q.pin)
            if not u then return end
            local x,y=(u-cx)*scale,(v-cy)*scale
            if abs(x)>W*.5 or abs(y)>H*.5 then return end
            local dx,dy=x,y
            if blocked(x,y) or services:overlap(x,y,radius,radius) or transport:overlap(x,y,radius,radius)
                or (group and group:overlap(x,y,radius,radius)) then
                -- Separate co-located quests with short leaders. Keep a
                -- shared turn-in NPC's actual position visible.
                local found
                for i=0,15 do
                    local a=i*math.pi/4
                    local dist=(radius*2+3)*(i<8 and 1 or 2)
                    local tx,ty=x+math.cos(a)*dist,y+math.sin(a)*dist
                    if not blocked(tx,ty) then
                        dx,dy=tx,ty
                        if not services:overlap(tx,ty,radius,radius) and not transport:overlap(tx,ty,radius,radius)
                            and not (group and group:overlap(tx,ty,radius,radius)) then found=true;break end
                    end
                end
                if not found and blocked(dx,dy) then return end
            end
            self.count=self.count+1
            local m=self.pool[self.count]
            if not m then
                m={frame=CreateFrame("Frame",nil,view)}
                m.frame:SetSize(32,32)
                m.frame:SetFrameLevel(view:GetFrameLevel()+3)
                m.frame:EnableMouse(false)
                self.pool[self.count]=m
            end
            if dx~=x or dy~=y then
                if not m.leader then
                    m.leader=view:CreateLine(nil,"ARTWORK",nil,6)
                    m.leader:SetThickness(1.5)
                    m.leader:SetColorTexture(1,.8,.28,.85)
                end
                m.leader:SetStartPoint("CENTER",view,x,-y)
                m.leader:SetEndPoint("CENTER",view,dx,-dy)
                m.leader:SetAlpha(self.opacity)
                m.leader:Show()
            elseif m.leader then m.leader:Hide() end
            m.dx,m.dy,m.radius=dx,dy,radius
            local s=radius/12
            m.frame:SetAlpha(self.opacity)
            m.frame:SetScale(s)
            m.frame:ClearAllPoints()
            m.frame:SetPoint("CENTER",view,"CENTER",dx/s,-dy/s)
            paint(m,q,active)
            m.frame:Show()
        end
        for _,q in ipairs(self.rows) do if q.id==self.selected then self.activeQuest=q;show(q,true) end end
        if not quiet then
            for _,q in ipairs(self.rows) do if q.id~=self.selected then show(q,false) end end
        end
        clearFrom(self.count+1)
        if self.areaOpacity==0 then hideArea();return end
        candidates={}
        if self.activeQuest then include(self.activeQuest) end
        if not quiet then
            for _,q in ipairs(self.rows) do if q.id~=self.selected then include(q) end end
        end
        local scope=areaZone
        if moved or currentOnly()~=(scope~=nil) then scope=scopeZone() end
        filterAreas(scope,opening)
    end
    function self:tick(dt)
        if not camera then return end
        self.poll,self.elapsed=self.poll+dt,self.elapsed+dt
        local zone=actions.player.data and actions.player.zone
        if self.poll>=.15 or self.zone~=zone or (job and self.dirty) then
            self.poll=0
            local changed,retry
            if areaZone and (self.zone~=zone or areaZone~=zone) then app.RefreshQuestAreas() end
            if self.dirty or self.zone~=zone then changed,retry=scan(zone) end
            if changed or selected()~=self.selected then actions.draw()
            else
                if retry then schedule() end
                trail:refresh(camera,false)
            end
        end
        if self.retryDelay then
            self.retryDelay=self.retryDelay-dt
            if self.retryDelay<=0 then
                self.retryDelay=nil
                for _,a in ipairs(areas) do
                    local m=misses[a.q.areaKey]
                    if m and m.reason~="paint error" and not m.delayed and retryTrace(a.q,m.reason) then
                        m.delayed,m.retry=true,true
                    end
                end
                schedule()
            end
        end
        if probe then stepProbe()
        elseif job then advanceTrace() end
        if reveal then
            reveal=reveal-dt
            if reveal<=0 or actions.zooming() then revealMap() end
        end
        if self.elapsed>=1/30 then trail:tick(self.elapsed);self.elapsed=0 end
        if self.focus and self.wait then
            self.wait=self.wait+dt
            if self.wait>=1 then self.wait=nil;tooltip(self.focus) end
        end
    end
    return self
end
