-- Character exploration is read on demand. No saved progress, login scan,
-- or polling. Only visible rows, requested zones and local fog need reads.
local _,app=...
local zones=app.exploreZones
if not zones then return end
local fmt,abs=string.format,math.abs
local function public(v)
    return not (issecretvalue and issecretvalue(v))
end
local function earned(id)
    if not GetAchievementInfo then return end
    local ok,_,_,_,done,_,_,_,_,_,_,_,_,mine=pcall(GetAchievementInfo,id)
    return ok and public(done) and public(mine) and done==true and mine==true
end
local function exploredAt(id,source)
    local at=C_MapExplorationInfo.GetExploredAreaIDsAtPosition
    if not at or not CreateVector2D then return end
    local ids=at(id,CreateVector2D(source[2]/10000,source[3]/10000))
    if not public(ids) then error("unavailable area IDs") end
    if type(ids)~="table" then return end
    for _,value in ipairs(ids) do
        if not public(value) then error("unavailable area ID") end
        for i=5,#source do if value==source[i] then return true end end
    end
end
local function measure(id)
    local z=zones[id]
    local remaining={}
    if earned(z.achievement) then return remaining end
    local api=C_MapExplorationInfo
    if not api or not api.GetExploredMapTextures then return end
    local list=api.GetExploredMapTextures(id)
    if not public(list) or type(list)~="table" then return end
    -- Forever can substitute newer map art. Prefer exact rectangles, then
    -- assign each unmatched overlay to at most one nearby top-left corner.
    local found={}
    for _,t in ipairs(list) do
        if not public(t) or type(t)~="table" then return end
        local x,y=t.offsetX,t.offsetY
        if not public(x) or not public(y) or type(x)~="number" or type(y)~="number" then return end
        if not public(t.textureWidth) or not public(t.textureHeight) then return end
        local choice,best
        for _,p in ipairs(z) do
            local dx,dy=abs(x-p[4]),abs(y-p[5])
            if dx==0 and dy==0 and t.textureWidth==p[2] and t.textureHeight==p[3] then
                choice=p;break
            end
            local d=dx*dx+dy*dy
            if dx<=8 and dy<=8 and (not best or d<best) then choice,best=p,d end
        end
        if choice then found[choice]=true end
    end
    for _,p in ipairs(z) do
        if not found[p] and not exploredAt(id,app.subzones[p[1]]) then
            remaining[#remaining+1]=p
        end
    end
    return remaining
end
local function areaName(source)
    if C_Map.GetAreaInfo then
        local ok,name=pcall(C_Map.GetAreaInfo,source[5])
        if ok and public(name) and type(name)=="string" and name~="" then return name end
    end
    return source[4]
end
local digits={}
local alphabet="ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"
for i=1,64 do digits[alphabet:byte(i)]=i-1 end
local function decode(s,i)
    return (digits[s:byte(i)]*64+digits[s:byte(i+1)])*1.25/4095-.125
end
-- Slice the same projected loops used by the gold preview. A vertical strip
-- starts at each vertex X. Even/odd pairs handle islands and interior holes.
-- The result stays in chart coordinates as the camera moves.
local min,max=math.min,math.max
local function project(r,piece,book,actions)
    local edges={}
    for loop in piece[6]:gmatch("%S+") do
        local first=#edges+1
        for i=1,#loop,4 do
            local u,v=book:point(r.id,decode(loop,i),decode(loop,i+2))
            edges[#edges+1]={u,actions.surface(r.data,u,v)}
        end
        edges[#edges+1]=edges[first]
        edges[#edges+1]=false
    end
    return edges
end
local function slice(edges)
    local xs,segments,quads={},{},{}
    local prev
    for _,p in ipairs(edges) do
        if prev and p and prev[1]~=p[1] then
            local a,b=prev,p
            if a[1]>b[1] then a,b=b,a end
            segments[#segments+1]={a[1],a[2],b[1],(b[2]-a[2])/(b[1]-a[1])}
            xs[#xs+1]=a[1]
            xs[#xs+1]=b[1]
        end
        prev=p
    end
    table.sort(xs)
    local function topFirst(a,b) return a[1]+a[2]<b[1]+b[2] end
    for i=2,#xs do
        local x,X=xs[i-1],xs[i]
        if X>x then
            local cuts={}
            for _,s in ipairs(segments) do
                if s[1]<=x and s[3]>=X then
                    cuts[#cuts+1]={s[2]+(x-s[1])*s[4],s[2]+(X-s[1])*s[4]}
                end
            end
            table.sort(cuts,topFirst)
            for j=2,#cuts,2 do
                local a,b=cuts[j-1],cuts[j]
                local l,r=min(a[1],b[1]),min(a[2],b[2])
                local L,R=max(a[1],b[1]),max(a[2],b[2])
                quads[#quads+1]={x,X,l,L,r,R,min(l,r),max(L,R)}
            end
        end
    end
    return quads
end
-- Shared by exploration fog and the quest overlay.
app.sliceArea=slice
function app.placeAreaBand(tex,view,q,span,left,top)
    local y,Y=q[7],q[8]
    tex:ClearAllPoints()
    tex:SetPoint("TOPLEFT",view,"CENTER",left+q[1]*span,-top-y*span)
    tex:SetSize((q[2]-q[1])*span,(Y-y)*span)
    tex:SetVertexOffset(1,0,(y-q[3])*span)
    tex:SetVertexOffset(2,0,(Y-q[4])*span)
    tex:SetVertexOffset(3,0,(y-q[5])*span)
    tex:SetVertexOffset(4,0,(Y-q[6])*span)
end
-- Some adjacent discovery outlines overlap. Draw their union so an area
-- covered by two shapes receives exactly the same tint as its neighbors.
local function merged(input)
    if #input<2 then return input end
    table.sort(input,function(a,b) return a[1]<b[1] end)
    local result,active,last={},{},{}
    local function at(q,edge,x)
        return q[edge]+(q[edge+2]-q[edge])*(x-q[1])/(q[2]-q[1])
    end
    local function emit(a,b,x,X)
        local q=last[a]
        if q and q[2]==x and q.bottom==b then
            q[2],q[5],q[6]=X,at(a,3,X),at(b,4,X)
        else
            q={x,X,at(a,3,x),at(b,4,x),at(a,3,X),at(b,4,X),bottom=b}
            result[#result+1]=q
            last[a]=q
        end
        q[7],q[8]=min(q[3],q[5]),max(q[4],q[6])
    end
    local mid
    local function above(a,b) return at(a,3,mid)<at(b,3,mid) end
    local function combine(x,X)
        if X-x<1e-10 then return end
        mid=(x+X)*.5
        table.sort(active,above)
        local a,b=active[1],active[1]
        for j=2,#active do
            local q=active[j]
            if at(q,3,mid)>at(b,4,mid) then
                emit(a,b,x,X)
                a,b=q,q
            elseif at(q,4,mid)>at(b,4,mid) then b=q end
        end
        emit(a,b,x,X)
    end
    local i,x=1,input[1][1]
    while x do
        for j=#active,1,-1 do
            if active[j][2]<=x then table.remove(active,j) end
        end
        while input[i] and input[i][1]<=x do
            active[#active+1]=input[i]
            i=i+1
        end
        local X=input[i] and input[i][1]
        for _,q in ipairs(active) do X=min(X or q[2],q[2]) end
        if #active>0 then
            -- Boundaries can swap order between vertices. Split there too.
            local splits
            for j=2,#active do
                local a=active[j]
                for k=1,j-1 do
                    local b=active[k]
                    if a[7]<b[8] and b[7]<a[8] then
                        for s=3,4 do for t=3,4 do
                            local l,r=at(a,s,x)-at(b,t,x),at(a,s,X)-at(b,t,X)
                            if l*r<0 then
                                splits=splits or {}
                                splits[#splits+1]=x+(X-x)*l/(l-r)
                            end
                        end end
                    end
                end
            end
            if splits then
                table.sort(splits)
                for _,p in ipairs(splits) do combine(x,p);x=p end
            end
            combine(x,X)
        end
        x=X
    end
    for _,q in ipairs(result) do q.bottom=nil end
    return result
end
local tints={night={.05,.065,.105},sepia={.35,.18,.055},blue={.06,.31,.54},violet={.34,.14,.47}}
local function newFog(view,book,actions,remaining)
    local pool,meshes,rects={},{},{}
    local combined=setmetatable({},{__mode="k"})
    local function bands(r,pieces)
        if combined[pieces] then return combined[pieces] end
        local input={}
        for _,piece in ipairs(pieces) do
            local quads=meshes[piece]
            if not quads then
                quads=slice(project(r,piece,book,actions))
                meshes[piece]=quads
            end
            for _,q in ipairs(quads) do input[#input+1]=q end
        end
        local output=#pieces>1 and merged(input) or input
        combined[pieces]=output
        return output
    end
    local used,unsupported=0,false
    local function trim(n)
        for i=n+1,used do pool[i]:Hide() end
        used=n
    end
    local function tile(i,q,span,left,top,tint,alpha)
        local tex=pool[i]
        if not tex then
            tex=view:CreateTexture(nil,"ARTWORK",nil,3)
            tex:Hide()
            if not tex.SetVertexOffset then unsupported=true;return end
            if tex.SetSnapToPixelGrid then tex:SetSnapToPixelGrid(false) end
            if tex.SetTexelSnappingBias then tex:SetTexelSnappingBias(0) end
            pool[i]=tex
        end
        app.placeAreaBand(tex,view,q,span,left,top)
        if tex.fogTint~=tint or tex.fogAlpha~=alpha then
            tex.fogTint,tex.fogAlpha=tint,alpha
            tex:SetColorTexture(tint[1],tint[2],tint[3],alpha)
        end
        tex:Show()
    end
    local function intersects(r,l,t,right,bottom)
        local box=rects[r]
        if not box then
            -- The encoded loops can extend one eighth of a zone outside
            -- its rectangle. Allow additional vertical room for terrain.
            local x,y=book:point(r.id,-.125,-.125)
            local u,v=book:point(r.id,1.125,1.125)
            y=actions.surface(r.data,x,y)
            v=actions.surface(r.data,u,v)
            box={min(x,u),max(x,u),min(y,v)-.04,max(y,v)+.04}
            rects[r]=box
        end
        return box[1]<right and box[2]>l and box[3]<bottom and box[4]>t
    end
    return function(parts,cx,cy,scale,w,h,enabled)
        if not enabled or unsupported then return trim(0) end
        local tint=tints[actions.setting("discoveryTint","night")] or tints.night
        local opacity=tonumber(actions.setting("discoveryOpacity",.45)) or .45
        local n=0
        for _,part in ipairs(parts) do
            local span=part.width*scale
            local yards=max(w,h)*part.data.size*(1600/3)/span
            -- Fade at regional zoom. Never scan a continent at world zoom.
            if yards<5500 then
                local alpha=min(1,max(.1,opacity))*min(1,(5500-yards)/1200)
                local left,top=(part.x-cx)*scale,(part.y-cy)*scale
                local l,right=(-w/2-left)/span,(w/2-left)/span
                local t,bottom=(-h/2-top)/span,(h/2-top)/span
                for id in pairs(zones) do
                    local r=book.byID[id]
                    if r and r.data==part.data and intersects(r,l,t,right,bottom) then
                        local pieces=remaining(id)
                        if pieces then
                            for _,q in ipairs(bands(r,pieces)) do
                                if q[1]<right and q[2]>l and q[7]<bottom and q[8]>t
                                    and (q[2]-q[1])*span>.01 and (q[8]-q[7])*span>.01 then
                                    if n>=512 then
                                        -- Never leave a misleading partial chart on screen.
                                        trim(n);return trim(0)
                                    end
                                    n=n+1
                                    tile(n,q,span,left,top,tint,alpha)
                                    if unsupported then return trim(0) end
                                end
                            end
                        end
                    end
                end
            end
        end
        trim(n)
    end
end
function app.NewExplorer(view,book,actions)
    local self={}
    local cache,lines={},{}
    local region,edges,used=nil,nil,0
    local function remaining(id)
        if cache[id]==nil then
            local ok,rows=pcall(measure,id)
            cache[id]=ok and rows or false
        end
        return cache[id]
    end
    local fog=newFog(view,book,actions,remaining)
    function self:shading()
        return type(BazMapCharacter)=="table" and BazMapCharacter.shadeUnexplored==true
    end
    function self:toggle()
        if type(BazMapCharacter)~="table" then BazMapCharacter={} end
        BazMapCharacter.shadeUnexplored=not self:shading() or nil
        actions.draw()
    end
    function self:status(id)
        local left=remaining(id)
        if not left then return "Unknown" end
        local n=#zones[id]
        return #left==0 and "|cff94db96Done|r" or fmt("%d / %d",n-#left,n)
    end
    function self:search(q,matches)
        self.detail,self.browsing=false,false
        if q~="explore" and not q:find("^explore%s") then return end
        self.browsing=true
        local filter=q:sub(8):match("^%s*(.-)%s*$")
        self.detail=filter~="" and filter~="all"
        local focus=actions.zone()
        local r=filter=="here" and book.byID[focus] or book:regionFor(filter)
        if filter=="here" and not r then return "Choose a zone to explore" end
        if not r then
            for id in pairs(zones) do
                local zone=book.byID[id]
                if zone and (filter=="all" or zone.name:lower():find(filter,1,true)) then
                    matches[#matches+1]={name=zone.name,exploreZone=zone,rank=id==focus and 0 or 1}
                end
            end
            table.sort(matches,function(a,b)
                if a.rank~=b.rank then return a.rank<b.rank end
                return a.name<b.name
            end)
            return #matches>0 and "Exploration  ·  Found / Total" or "Try explore Elwynn"
        end
        local id=r.id
        if not zones[id] then return "No exploration chart here" end
        local left=remaining(id)
        if not left then return "Exploration data unavailable" end
        if #left==0 then return fmt("All %d areas explored",#zones[id]) end
        local player=actions.player
        local metric=actions.setting("useMeters",false)
        for _,piece in ipairs(left) do
            local source=app.subzones[piece[1]]
            local x,y=source[2]/10000,source[3]/10000
            local u,v=book:point(id,x,y)
            local distance
            if player.data==r.data and player.n and player.w then
                distance=math.sqrt((r.n+r.dn*y-player.n)^2+(r.w+r.dw*x-player.w)^2)
            end
            local name=areaName(source)
            local onMap=app.onTerrain(r.data,u,v)
            matches[#matches+1]={name=name,explorePiece=piece,coordinate=r,x=x,y=y,label=name,
                reported=true,distance=distance,offMap=not onMap,
                note=not onMap and "Off map" or piece[6]=="" and "Indoors" or
                    distance and fmt(metric and "~%d m" or "~%d yd",distance*(metric and .9144 or 1)+.5) or "View"}
        end
        table.sort(matches,function(a,b)
            if a.distance~=b.distance then return a.distance<b.distance end
            return a.name<b.name
        end)
        return fmt("%d / %d found   ·   %d left",#zones[id]-#left,#zones[id],#left)
    end
    function self:tooltip(owner,m)
        GameTooltip:SetOwner(owner,"ANCHOR_RIGHT")
        GameTooltip:SetText(m.name)
        if m.exploreZone then
            GameTooltip:AddLine("Select to see remaining areas.",1,.82,0)
            GameTooltip:AddLine("Based on this character's map. Discovery can take time to update.",1,1,1,true)
        else
            GameTooltip:AddLine(fmt("%s   ~%.1f, %.1f",m.coordinate.name,m.x*100,m.y*100),1,.82,0)
            if m.offMap then GameTooltip:AddLine("Outside the available terrain.",1,1,1)
            elseif m.explorePiece[6]=="" then GameTooltip:AddLine("Indoor area. The pin is approximate.",1,1,1)
            else GameTooltip:AddLine("Preview the discovery area and review a pin.",1,1,1,true) end
        end
        GameTooltip:Show()
    end
    function self:select(m)
        region=m.coordinate
        edges=project(region,m.explorePiece,book,actions)
    end
    local function trim(n)
        for i=n+1,used do lines[i]:Hide() end
        used=n
    end
    function self:clear()
        region,edges=nil,nil
        trim(0)
    end
    function self:draw(parts,cx,cy,scale,w,h,quiet)
        fog(parts,cx,cy,scale,w,h,not quiet and self:shading())
        if not region then return end
        local n=0
        for _,part in ipairs(parts) do
            if part.data==region.data and not quiet then
                local span=part.width*scale
                local left,top=(part.x-cx)*scale,(part.y-cy)*scale
                local a,b
                for _,p in ipairs(edges) do
                    if p then
                        local x,y=left+p[1]*span,top+p[2]*span
                        if a and (x-a)^2+(y-b)^2>=.5 and math.min(x,a)<w/2 and math.max(x,a)>-w/2
                            and math.min(y,b)<h/2 and math.max(y,b)>-h/2 then
                            n=n+1
                            local line=lines[n]
                            if not line then
                                line=view:CreateLine(nil,"ARTWORK",nil,3)
                                line:SetColorTexture(1,.82,.34,.90)
                                line:SetThickness(2)
                                lines[n]=line
                            end
                            line:SetStartPoint("CENTER",view,a,-b)
                            line:SetEndPoint("CENTER",view,x,-y)
                            line:Show()
                        end
                        a,b=x,y
                    else a=nil end
                end
            end
        end
        trim(n)
    end
    function self:listen(refresh)
        local listener=CreateFrame("Frame",nil,view)
        for _,e in ipairs({"MAP_EXPLORATION_UPDATED","PLAYER_ENTERING_WORLD","ZONE_CHANGED",
            "ZONE_CHANGED_NEW_AREA","ACHIEVEMENT_EARNED"}) do listener:RegisterEvent(e) end
        listener:SetScript("OnEvent",function()
            if next(cache) then
                cache={}
                refresh()
                if self:shading() and view:IsVisible() then actions.draw() end
            end
        end)
    end
    function self:reset() cache={} end
    return self
end
