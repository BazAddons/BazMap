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

-- Fetch each zone's POIs once per refresh. Some objectives only have a
-- zone POI, others only a waypoint (including travel to a different zone).
local function collect(zone)
    local log=C_QuestLog
    local rows,seen,maps={},{},{}
    if not log then return rows,"" end
    local function pois(map)
        if not positive(map) or maps[map] then return end
        maps[map]={}
        for _,p in ipairs(query(log.GetQuestsOnMap,map) or {}) do
            local id,x,y=read(p.questID),read(p.x),read(p.y)
            if positive(id) and valid(map,x,y) then maps[map][id]={x=x,y=y} end
        end
    end
    pois(zone)
    local function add(id,title)
        if not positive(id) or seen[id] then return end
        seen[id]=true
        local map,x,y=query(log.GetNextWaypoint,id)
        if not valid(map,x,y) then
            map=query(GetQuestUiMapID,id)
            pois(map)
            local pt=maps[map] and maps[map][id]
            if not pt then map=zone;pt=maps[map] and maps[map][id] end
            if not pt then return end
            x,y=pt.x,pt.y
        end
        rows[#rows+1]={id=id,mapID=map,x=x,y=y,title=title or query(log.GetTitleForQuestID,id),
            complete=query(log.IsComplete,id)==true}
    end
    local count=query(log.GetNumQuestLogEntries)
    if count and log.GetInfo then
        for i=1,count do
            local info=query(log.GetInfo,i)
            if info and not read(info.isHeader) and not read(info.isHidden) then
                add(read(info.questID),read(info.title))
            end
        end
    else
        local gps=module()
        for _,id in ipairs(query(gps and gps.GetCompassQuestIDs) or {}) do add(read(id)) end
    end
    -- A collapsed header can hide a quest from the indexed log.
    for id in pairs(maps[zone] or {}) do
        if not seen[id] and query(log.IsOnQuest,id) then add(id) end
    end
    table.sort(rows,function(a,b) return a.id<b.id end)
    local keys={}
    for i,q in ipairs(rows) do
        -- Only a change to this quest's location or objective stage should
        -- invalidate its geometry. Progress counts change on every kill.
        local stage={}
        for j,objective in ipairs(query(log.GetQuestObjectives,q.id) or {}) do
            stage[j]=read(objective.finished) and "1" or "0"
        end
        q.blobs=query(GetQuestPOIBlobCount,q.id)
        q.areaKey=table.concat({q.id,q.mapID,q.x,q.y,q.complete and 1 or 0,
            q.blobs or "?",table.concat(stage)},"/")
        keys[i]=q.areaKey.."/"..(q.title or "")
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

-- Seed boundary walks on a coarse zone grid, then follow only cells crossed
-- by the outline. Keep coordinates in map space until the contour closes.
local function newTrace(f,q,book,actions,N,dense)
    local stride=N/(dense and 96 or 48)
    local queue,seen,values,edges={},{},{},{}
    local cursor,head,hits,failed=0,1,0,false
    local nearest,hitX,hitY=math.huge
    local function inside(x,y)
        if x<0 or y<0 or x>N or y>N then return false end
        local k=y*(N+1)+x
        if values[k]==nil then
            local ok,id=pcall(f.UpdateMouseOverTooltip,f,x/N,y/N)
            if not ok or (issecretvalue and issecretvalue(id)) or (id and id~=0 and id~=q.id) then
                failed=true
                return false
            end
            values[k]=id==q.id
            if values[k] then
                local d=(x/N-q.x)^2+(y/N-q.y)^2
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
    local zone=book.byID[q.mapID].data
    local vertices={}
    local function point(x,y)
        -- Adjacent marching squares share exactly one half-grid vertex.
        local key=(2*y+1)*(2*N+3)+2*x+1
        if not vertices[key] then
            local u,v=book:point(q.mapID,x/N,y/N)
            vertices[key]={u,actions.surface(zone,u,v)}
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
        end
        return true
    end
    local side=N/stride+1
    return function()
        for i=1,128 do
            if failed then return false,"query failed" end
            if #queue>480 then return false,"outline too complex" end
            if cursor<side*side then
                local x,y=(cursor%side)*stride,math.floor(cursor/side)*stride
                local hit=inside(x,y)
                if hit then hits=hits+1 end
                if x<N then seed(x,y,1,0,hit) end
                if y<N then seed(x,y,0,1,hit) end
                cursor=cursor+1
            elseif cursor<side*side+289 then
                -- Also use the probe's 17x17 grid around the marker. A
                -- narrow or offset patch can fall between zone samples.
                local i=cursor-side*side
                local step=math.max(1,math.floor(N/128+.5))
                local x=math.floor(q.x*N+.5)+(i%17-8)*step
                local y=math.floor(q.y*N+.5)+(math.floor(i/17)-8)*step
                if x>=0 and y>=0 and x<=N and y<=N then
                    local hit=inside(x,y)
                    if x+step<=N then seed(x,y,1,0,hit,step) end
                    if y+step<=N then seed(x,y,0,1,hit,step) end
                end
                cursor=cursor+1
            elseif head<=#queue then
                local cell=queue[head]
                head=head+1
                walk(cell[1],cell[2])
            else
                if #edges<12 or hits==side*side then return false,"no usable boundary" end
                if not smooth() then return false,"open boundary" end
                local bands=app.sliceArea(edges)
                if #bands==0 or #bands>384 then return false,"invalid fill" end
                return {bands=bands,edges=edges,nearest=nearest,hitX=hitX,hitY=hitY}
            end
        end
    end
end

-- Limit rendering cost without discarding an entire large polygon.
local function adaptiveTrace(f,q,book,actions)
    local resolution,dense=768,false
    local step=newTrace(f,q,book,actions,resolution,dense)
    return function()
        local mesh,reason=step()
        if mesh==false then
            if (reason=="outline too complex" or reason=="invalid fill") and resolution>96 then
                resolution=resolution/2
            elseif reason=="no usable boundary" and not dense then
                dense=true
            else
                return false,reason
            end
            step=newTrace(f,q,book,actions,resolution,dense)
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
    return function(mesh,part,camera,opacity)
        if not mesh then layer:Hide();return end
        local span=part.width*camera.scale
        local left,top=(part.x-camera.cx)*camera.scale,(part.y-camera.cy)*camera.scale
        layer:SetAlpha(opacity)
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
    local cache,job={}
    local areas,renderers={},{}
    local report="No quest area displayed."
    local function stopSampling()
        job,blobID=nil,nil
        if blob then blob:Hide() end
    end
    local function hideArea()
        report="No quest area displayed."
        stopSampling()
        areas={}
        for _,paint in ipairs(renderers) do paint() end
        self:hoverArea()
    end
    local function createArea()
        local f=CreateFrame("QuestPOIFrame",nil,view)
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
                blob:SetPoint("CENTER",view,"CENTER")
            end
            blob:DrawNone()
            blob:SetMapID(q.mapID)
            blob:Show()
            blob:DrawBlob(q.id,true)
            blobID,blobMap=q.id,q.mapID
        end
        if not probe and (retry or not job or job.key~=q.areaKey) then
            report="Tracing quest "..q.id.."."
            job={key=q.areaKey,q=q,retry=retry,wait=true,step=adaptiveTrace(blob,q,book,actions)}
        end
    end

    -- One invisible sampler for all intersecting zones. Each completed mesh
    -- has its own pooled layer and remains visible while the next is traced.
    local function schedule()
        if blob==false or probe then return end
        if not app.sliceArea then return stopSampling() end
        local best,priority
        for _,a in ipairs(areas) do
            local q=a.q
            if cache[q.areaKey]==nil then
                local rank=q.id==self.focusID and 4 or q.id==self.selected and 3
                    or job and job.key==q.areaKey and 2 or a.onScreen and 1 or 0
                if not best or rank>priority then best,priority=a,rank end
            end
        end
        if not best then stopSampling()
        elseif not actions.zooming() then sampleArea(best) end
    end
    local function drawArea(a)
        local mesh=cache[a.q.areaKey]
        if not mesh then return end
        local ok,visible=pcall(a.paint,mesh,a.part,camera,self.areaOpacity)
        if ok and visible then
            a.mesh=mesh
            report="Traced quest "..a.q.id.." • "..#mesh.bands.." strips • grid "..mesh.resolution
        elseif not ok then
            a.paint()
            cache[a.q.areaKey]=false
            report="Quest area drawing failed: "..tostring(visible)
        end
    end
    local function include(q)
        if q.complete then return end
        local r=book.byID[q.mapID]
        if not r then return end
        local part
        for _,p in ipairs(camera.layers) do if p.data==r.data then part=p;break end end
        local x,y=place(q)
        if not part or not x then return end
        local scale=camera.scale
        local pixels=part.width*scale/(r.data.size*1600/3)
        local w,h=abs(r.dw)*pixels,abs(r.dn)*pixels*math.cos(r.data.angle)
        local dx,dy=(x-camera.cx)*scale,(y-camera.cy)*scale
        local left,top=dx-q.x*w,dy-q.y*h
        local X,Y=camera.W/2,camera.H/2
        if left>X or top>Y or left+w < -X or top+h < -Y then return end
        local i=#areas+1
        renderers[i]=renderers[i] or newAreaLayer(view)
        local a={q=q,part=part,paint=renderers[i],
            onScreen=abs(dx)<=X and abs(dy)<=Y}
        areas[i]=a
        if cache[q.areaKey] then drawArea(a) else a.paint() end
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
        for i=1,priority and 12 or 4 do
            local result,why=step()
            if result~=nil then return result,why end
            if start and clock()-start>=(priority and 1.2 or .5) then break end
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
            print(("BazMap • Quest %d on %d, marker %.2f, %.2f, nearest area %.2f, %.2f"):format(
                q.id,q.mapID,q.x*100,q.y*100,mesh.hitX*100,mesh.hitY*100))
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
        local total=17*17+32*32
        for i=p.index,math.min(total-1,p.index+63) do
            local x,y
            if i<289 then
                x=math.max(0,math.min(1,q.x+(i%17-8)/128))
                y=math.max(0,math.min(1,q.y+(math.floor(i/17)-8)/128))
            else
                x,y=((i-289)%32+.5)/32,(math.floor((i-289)/32)+.5)/32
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
        if not pass and p.frame~=blob and blobID==q.id then
            scanner:Hide()
            probe={q=q,frame=blob,index=0,hits=0}
        else
            stopProbe()
            schedule()
        end
    end
    local events=CreateFrame("Frame")
    for _,event in ipairs({"QUEST_LOG_UPDATE","QUEST_ACCEPTED","QUEST_REMOVED","QUEST_TURNED_IN",
        "QUEST_POI_UPDATE","SUPER_TRACKING_CHANGED","ZONE_CHANGED_NEW_AREA","PLAYER_ENTERING_WORLD"}) do
        pcall(events.RegisterEvent,events,event)
    end
    events:SetScript("OnEvent",function(_,event)
        self.dirty=true
        if event=="QUEST_POI_UPDATE" then self.areaDirty=true end
    end)
    local function scan()
        local zone=actions.player.data and actions.player.zone
        local rows,key=collect(zone)
        self.dirty,self.zone=false,zone
        self.rows=rows
        local changed=self.key~=key or self.areaDirty
        if changed then
            local keep={}
            for _,q in ipairs(rows) do
                local k=q.areaKey
                if cache[k] or not self.areaDirty then keep[k]=cache[k] end
            end
            cache=keep
            self.areaDirty=nil
        end
        self.key=key
        return changed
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
        camera,self.activeQuest=nil,nil
        hideArea()
        self.count,self.dirty=0,true
        clearFrom(1)
        trail:refresh(nil)
    end
    function self:camera(layers,cx,cy,scale,W,H,hits,quiet,services,transport,group,extra)
        if not camera then scan() end
        camera={layers=layers,cx=cx,cy=cy,scale=scale,W=W,H=H}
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
            local u,v=place(q)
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
        areas={}
        if self.activeQuest then include(self.activeQuest) end
        if not quiet then
            for _,q in ipairs(self.rows) do if q.id~=self.selected then include(q) end end
        end
        for i=#areas+1,#renderers do renderers[i]() end
        schedule()
    end
    function self:tick(dt)
        if not camera then return end
        if probe then stepProbe()
        elseif job and job.wait then
            job.wait=nil
            if job.retry then
                -- Refresh after a layout tick before reading the retry.
                blob:DrawNone()
                blob:DrawBlob(job.q.id,true)
            end
        elseif job and blobID and not actions.zooming() then
            local q=job.q
            local ok,result,why=pcall(runTrace,job.step,q.id==self.focusID or q.id==self.selected)
            if not ok then why,result=tostring(result),false end
            -- A distant objective can be legitimate. Confirm it on a fresh
            -- draw at the same size before trusting the client coordinates.
            if result and result.nearest>.10^2 then
                if not job.retry then
                    sampleArea(job,result)
                    return
                end
                local valid,id=pcall(blob.UpdateMouseOverTooltip,blob,job.retry.hitX,job.retry.hitY)
                if not valid or (issecretvalue and issecretvalue(id)) or id~=q.id then
                    result,why=false,"inconsistent area coordinates"
                end
            end
            if result~=nil then
                cache[job.key]=result
                if result then
                    for _,a in ipairs(areas) do if a.q.areaKey==job.key then drawArea(a);break end end
                else
                    report="No custom area • quest "..q.id.." • areas reported "..(q.blobs or "unknown").." • "..why
                end
                job=nil
                schedule()
            end
        end
        self.poll,self.elapsed=self.poll+dt,self.elapsed+dt
        if self.poll>=.15 then
            self.poll=0
            local changed=(self.dirty or self.zone~=(actions.player.data and actions.player.zone)) and scan()
            if changed or selected()~=self.selected then actions.draw() else trail:refresh(camera,false) end
        end
        if self.elapsed>=1/30 then trail:tick(self.elapsed);self.elapsed=0 end
        if self.focus and self.wait then
            self.wait=self.wait+dt
            if self.wait>=1 then self.wait=nil;tooltip(self.focus) end
        end
    end
    return self
end
