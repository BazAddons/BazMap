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
        keys[i]=table.concat({q.id,q.mapID,q.x,q.y,q.complete and 1 or 0,q.title or ""},"/")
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
    if canRoute() then tip:AddLine("Click to route with BazGPS",.35,.95,.85)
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

function app.NewQuestMap(view,book,actions)
    local self={pool={},count=0,rows={},dirty=true,poll=0,elapsed=0}
    local camera
    local function place(p) return project(camera.layers,book,actions,p) end
    local trail=newTrail(view,actions,place)
    self.trail=trail
    local events=CreateFrame("Frame")
    for _,event in ipairs({"QUEST_LOG_UPDATE","QUEST_ACCEPTED","QUEST_REMOVED","QUEST_TURNED_IN",
        "QUEST_POI_UPDATE","SUPER_TRACKING_CHANGED","ZONE_CHANGED_NEW_AREA","PLAYER_ENTERING_WORLD"}) do
        pcall(events.RegisterEvent,events,event)
    end
    events:SetScript("OnEvent",function() self.dirty=true end)
    local function scan()
        local zone=actions.player.data and actions.player.zone
        local rows,key=collect(zone)
        self.dirty,self.zone=false,zone
        self.rows=rows
        local changed=self.key~=key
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
        end
        return m
    end
    function self:click(x,y)
        local m=hit(x,y)
        if not m then return end
        self:hover()
        local id=m.q.id
        if not (canRoute() and pcall(BazGPS.TrackQuest,BazGPS,id)) and C_SuperTrack then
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
        camera=nil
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
        if self.opacity<.45 and self.focus then self:hover() end
        if self.opacity==0 or not actions.setting("questMarkers",true) then clearFrom(1);return end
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
        for _,q in ipairs(self.rows) do if q.id==self.selected then show(q,true) end end
        if not quiet then
            for _,q in ipairs(self.rows) do if q.id~=self.selected then show(q,false) end end
        end
        clearFrom(self.count+1)
    end
    function self:tick(dt)
        if not camera then return end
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
