-- Surface markers only. A unit's position lives for one successful sample,
-- never in SavedVariables or an addon message.
local _,app=...
if not app.atlas then return end
local abs,min,max=math.abs,math.min,math.max
local function readable(v)
    return not (issecretvalue and issecretvalue(v))
end
local function roster(mode)
    if not UnitExists or not UnitIsUnit or not IsInRaid then return end
    if IsInInstance then
        local inside=IsInInstance()
        if not readable(inside) or inside~=false then return end
    end
    local raid=IsInRaid()
    if not readable(raid) then return end
    if raid then
        if mode~="party" then return "raid",40 end
    elseif mode~="raid" then
        if IsInGroup then
            local grouped=IsInGroup()
            if not readable(grouped) or not grouped then return end
        end
        return "party",4
    end
end
local function identity(unit)
    local exists=UnitExists(unit)
    if not readable(exists) or not exists then return end
    local me=UnitIsUnit(unit,"player")
    if not readable(me) or me then return end
    if UnitIsConnected then
        local online=UnitIsConnected(unit)
        if not readable(online) or not online then return end
    end
    local guid=UnitGUID and UnitGUID(unit)
    if not readable(guid) then return end
    local name=UnitName(unit)
    if not readable(name) or type(name)~="string" or name=="" then return end
    local class,key=UnitClass(unit)
    if not readable(class) or not readable(key) then return end
    return guid or unit,name,class,key
end
local function circle(view)
    local dot=view:CreateTexture(nil,"OVERLAY",nil,0)
    if C_Texture and C_Texture.GetAtlasInfo and C_Texture.GetAtlasInfo("WhiteCircle-RaidBlips") then
        dot:SetAtlas("WhiteCircle-RaidBlips",false)
    else
        dot:SetTexture("Interface\\WorldMap\\WorldMapPartyIcon")
    end
    return dot
end
local function make(view)
    local m={ring=circle(view),dot=circle(view),members={}}
    m.dot:SetPoint("CENTER",m.ring)
    return m
end
local offsets={{1,0},{-1,0},{0,-1},{0,1},{.71,-.71},{-.71,-.71},{.71,.71},{-.71,.71}}
function app.NewGroup(view,book,actions,services,travel)
    local self={pool={},count=0}
    local members,seen={},{}
    local size,elapsed,interval=0,0,0
    local mode,parts,cx,cy,scale,w,h,hits
    local px,py,pr,dirty,hover,revision,tipVersion
    local tipMembers,tipCount={},0
    local radius=8
    revision=0
    local function sample(unit)
        local guid,name,class,key=identity(unit)
        if not guid or seen[guid] then return end
        local data,u,v,zone=actions.unitPoint(unit)
        if not data then return end
        local t=actions.surface(data,u,v)
        if t~=t or t<0 or t>data.aspect then return end
        seen[guid]=true
        size=size+1
        local p=members[size]
        if not p then p={};members[size]=p end
        if p.name~=name or p.key~=key or p.zone~=zone or p.class~=class then
            p.name,p.class,p.key,p.zone=name,class,key,zone
            p.color=RAID_CLASS_COLORS and RAID_CLASS_COLORS[key] or app.ink.paper
            revision=revision+1
            dirty=true
        end
        if p.data~=data or p.u~=u or p.t~=t then
            p.data,p.u,p.t=data,u,t
            dirty=true
        end
    end
    function self:tick(dt)
        if not mode then return end
        elapsed=elapsed+dt
        if dt>0 and elapsed<interval then return end
        elapsed=0
        local old=size
        size=0
        for k in pairs(seen) do seen[k]=nil end
        local ok,prefix,limit=pcall(roster,mode)
        interval=prefix=="party" and .18 or .32
        local r=prefix=="raid" and 6 or 8
        if r~=radius then radius=r;dirty=true end
        if ok and prefix then
            for i=1,limit do pcall(sample,prefix..i) end
        end
        if size~=old then
            for i=size+1,old do members[i]=nil end
            dirty=true
            revision=revision+1
        end
    end
    function self:clear()
        self:hover()
        for i=1,self.count do
            local m=self.pool[i]
            m.ring:Hide();m.dot:Hide()
            if m.badge then m.badge:Hide() end
            if m.line then m.line:Hide() end
            for k=#m.members,1,-1 do m.members[k]=nil end
        end
        for k in pairs(seen) do seen[k]=nil end
        for i=size,1,-1 do members[i]=nil end
        mode,parts,hits,dirty=nil,nil,nil,nil
        size,self.count=0,0
    end
    function self:camera(layers,a,b,s,width,height,pins,quiet)
        local option=actions.setting("groupMembers","off")
        if quiet or option~="both" and option~="party" and option~="raid" then
            if mode then self:clear() end
            return
        end
        parts,cx,cy,scale,w,h,hits=layers,a,b,s,width,height,pins
        if option~=mode then mode=option;self:tick(0) end
        dirty=true
    end
    local function occupied(x,y)
        -- Reserve room for a two-digit badge before grouping nearby dots.
        if abs(x)>w/2-11 or abs(y)>h/2-11 then return true end
        if px and (x-px)^2+(y-py)^2<(pr+13)^2 then return true end
        for _,p in ipairs(hits) do
            if abs(x-p.x)<23 and y>=p.y-38 and y<=p.y+15 then return true end
        end
        return services:overlap(x,y,11,11) or travel:overlap(x,y,11,11)
    end
    function self:overlap(x,y,halfW,halfH,reserve)
        for i=1,self.count do
            local m=self.pool[i]
            local extent=reserve or m.radius
            if abs(x-m.x)<halfW+extent and abs(y-m.y)<halfH+extent then return m end
        end
    end
    local function place(p,x,y)
        if abs(x)>w/2 or abs(y)>h/2 then return end
        local ax,ay=x,y
        if occupied(x,y) then
            local found
            for d=radius*2+2,52,radius*2 do
                for _,v in ipairs(offsets) do
                    local a,b=ax+d*v[1],ay+d*v[2]
                    if not occupied(a,b) then x,y,found=a,b,true;break end
                end
                if found then break end
            end
            if not found then return end
        end
        local m=self:overlap(x,y,12,12,11)
        if m then
            m.members[#m.members+1]=p
            return
        end
        self.count=self.count+1
        m=self.pool[self.count]
        if not m then m=make(view);self.pool[self.count]=m end
        m.members[1]=p
        if m.x~=x or m.y~=y then
            m.x,m.y=x,y
            m.ring:ClearAllPoints()
            m.ring:SetPoint("CENTER",view,"CENTER",x,-y)
        end
        if x~=ax or y~=ay then
            if not m.line then
                m.line=view:CreateLine(nil,"ARTWORK",nil,4)
                m.line:SetThickness(1.5)
                m.line:SetColorTexture(1,.8,.39,.9)
            end
            m.line:SetStartPoint("CENTER",view,ax,-ay)
            m.line:SetEndPoint("CENTER",view,x,-y)
            m.line:Show()
        elseif m.line then m.line:Hide() end
    end
    function self:layout(x,y,r)
        if not mode then return end
        if not dirty and (size==0 or x==px and y==py and r==pr) then return end
        px,py,pr,dirty=x,y,r,nil
        local old=self.count
        self.count=0
        for i=1,old do
            local group=self.pool[i].members
            for k=#group,1,-1 do group[k]=nil end
        end
        for i=1,size do
            local p=members[i]
            for _,part in ipairs(parts) do
                if part.data==p.data then
                    place(p,(part.x+part.width*p.u-cx)*scale,(part.y+part.width*p.t-cy)*scale)
                    break
                end
            end
        end
        for i=1,max(self.count,old) do
            local m=self.pool[i]
            local n=#m.members
            if n==0 then
                m.ring:Hide();m.dot:Hide()
                if m.line then m.line:Hide() end
            else
                local r=n>1 and 11 or radius
                local c=m.members[1].color
                if m.radius~=r or m.color~=c then
                    m.ring:SetSize(r*2,r*2)
                    m.dot:SetSize(r*2-4,r*2-4)
                    local color=n>1 and m.ring or m.dot
                    local ink=n>1 and m.dot or m.ring
                    color:SetVertexColor(c.r or c[1],c.g or c[2],c.b or c[3],1)
                    ink:SetVertexColor(.07,.045,.02,1)
                    m.color,m.radius=c,r
                end
                m.ring:Show()
                m.dot:Show()
            end
            if n>1 then
                if not m.badge then
                    m.badge=app.ink.text(view,12,app.ink.gold,"CENTER","OUTLINE")
                    m.badge:SetPoint("CENTER",m.ring,"CENTER",0,0)
                    m.badge:SetDrawLayer("OVERLAY",0)
                end
                if m.lastCount~=n then m.badge:SetText(tostring(n));m.lastCount=n end
                m.badge:Show()
            elseif m.badge then m.badge:Hide() end
        end
        -- Keep an open tooltip stable when the camera or another unit moves.
        -- A changing cluster can reuse the same marker without a roster event.
        if hover and tipVersion==revision then
            local group=hover.members
            if #group~=tipCount then tipVersion=nil end
            for i,p in ipairs(tipMembers) do
                if group[i]~=p then tipVersion=nil;break end
            end
        end
        return old>0 or self.count>0
    end
    function self:hover(x,y)
        local m=x and self:overlap(x,y,1,1)
        if hover==m and (not m or tipVersion==revision) then return m end
        if hover and GameTooltip:IsOwned(view) then GameTooltip:Hide() end
        for i=#tipMembers,1,-1 do tipMembers[i]=nil end
        hover,tipVersion=m,revision
        if not m then return end
        local group=m.members
        tipCount=#group
        GameTooltip:SetOwner(view,"ANCHOR_CURSOR")
        GameTooltip:SetText(#group==1 and group[1].name or #group.." group members")
        for i=1,min(#group,10) do
            local p=group[i]
            tipMembers[i]=p
            local c=p.color
            local region=book.byID[p.zone]
            local label=#group>1 and p.name or p.class or "Group member"
            GameTooltip:AddLine(label..(region and "  ·  "..region.name or ""),c.r or c[1],c.g or c[2],c.b or c[3])
        end
        if #group>10 then GameTooltip:AddLine("+ "..(#group-10).." more",1,.82,0) end
        GameTooltip:Show()
        return m
    end
    return self
end
