-- Project the static Forever observations once per faction. The POI layer
-- reuses textures and only needs to be laid out when the camera changes.
local _,app=...
if not app.atlas then return end
local fmt,abs=string.format,math.abs
local T=app.training
local A=app.ammo
local tracking="Interface\\Minimap\\Tracking\\"
local textures={mailbox=tracking.."Mailbox",repair=tracking.."Repair",innkeeper=tracking.."Innkeeper",
    banker=tracking.."Banker",auctioneer=tracking.."Auctioneer",stablemaster=tracking.."StableMaster",
    vendor="Interface\\GossipFrame\\VendorGossipIcon",spirithealer="Interface\\Icons\\Spell_Holy_Resurrection"}
textures.class=tracking.."Class"
textures.trade=tracking.."Profession"
textures.weapon="Interface\\Icons\\INV_Sword_04"
textures.pet="Interface\\Icons\\Ability_Hunter_BeastTaming"
textures.demon="Interface\\Icons\\Spell_Shadow_SummonImp"
textures.portal="Interface\\Icons\\Spell_Arcane_PortalStormWind"
textures.riding="Interface\\Icons\\Ability_Mount_RidingHorse"
app.serviceTextures=textures
local kinds={mail="mailbox",mailbox="mailbox",mailboxes="mailbox",repair="repair",repairs="repair",
    bank="banker",banks="banker",banker="banker",bankers="banker",
    ah="auctioneer",auction="auctioneer",auctioneer="auctioneer",auctioneers="auctioneer",auctionhouse="auctioneer",
    inn="innkeeper",inns="innkeeper",innkeeper="innkeeper",innkeepers="innkeeper",
    stable="stablemaster",stables="stablemaster",stablemaster="stablemaster",stablemasters="stablemaster",
    vendor="vendor",vendors="vendor",merchant="vendor",merchants="vendor",
    spirit="spirithealer",spirithealer="spirithealer",spirithealers="spirithealer",graveyard="spirithealer"}
local notes={mailbox="~Mail",repair="~Repair",banker="~Bank",auctioneer="~Auction",
    innkeeper="~Inn",stablemaster="~Stable",vendor="~Vendor",spirithealer="~Spirit"}
local titles={mailbox="Mailbox",repair="Repair vendor",banker="Banker",auctioneer="Auctioneer",
    innkeeper="Innkeeper",stablemaster="Stable master",vendor="Vendor",spirithealer="Spirit healer"}
app.serviceLayers={
    {"banker","banks","Banks","Search bank or bank SW for faction-accessible bankers."},
    {"auctioneer","auctions","Auction houses","Search AH or auction house followed by a zone."},
    {"innkeeper","inns","Inns","Search inn or inn Goldshire to find an innkeeper."},
    {"stablemaster","stables","Stable masters","Search stable to find a stable master."},
    {"vendor","vendors","Vendors","Includes repair vendors and innkeepers known to sell goods."},
    {"spirithealer","spiritHealers","Spirit healers","Search spirit for reported graveyards. Coverage is limited."},
}
local function key(s) return s:lower():gsub("[%s%p]","") end
local function distance(a,b)
    return (a.n-b.n)^2+(a.w-b.w)^2
end
function app.NewServices(view,book,actions)
    local service,pool,count={}, {},0
    local nearby=app.NewMarkerWindow()
    local radius=10
    local cached,side,active
    local enabled={}
    local width,height,pins,lastX,lastY,lastR
    local directions={{1,0},{-1,0},{0,1},{0,-1},{.71,.71},{-.71,.71},{.71,-.71},{-.71,-.71}}
    local function locations()
        local faction=UnitFactionGroup and UnitFactionGroup("player")
        local code=faction=="Alliance" and "A" or faction=="Horde" and "H" or "AH"
        if cached and side==code then return cached end
        local list={}
        if not book.loaded then return list end
        side,cached,active=code,list,nil
        local function project(id,rows,trainer)
            local r=book.byID[id]
            if r then
                for _,row in ipairs(rows) do
                    local kind,npc,name,access,x,y=unpack(row)
                    local ammo=A and not trainer and kind~="mailbox" and A.stock[npc]
                    if ammo and ammo.map~=id then ammo=nil end
                    if textures[kind] and (access:find(code,1,true) or (trainer or ammo) and access=="?") then
                        local u,v=book:point(id,x,y)
                        if app.onTerrain(r.data,u,v) then
                            local topic=trainer and row[7]
                            list[#list+1]={r=r,u=u,v=v,t=actions.surface(r.data,u,v),kind=kind,id=npc,x=x,y=y,name=name,
                                n=r.n+r.dn*y,w=r.w+r.dw*x,zone=key(r.name),alias=key(name),
                                title=fmt("%s  %.1f, %.1f",r.name,x*100,y*100),
                                topic=topic,weapons=trainer and row[8],unknown=access=="?",
                                ammo=ammo,ammoNote=ammo and ((access=="?" and "?" or "~")..ammo.note),
                                sells=not trainer and (kind=="vendor" or kind=="repair" or row[7]),
                                note=topic and ((access=="?" and "?" or "~")..topic)
                                    or npc==258878 and "~Visiting" or notes[kind]}
                        end
                    end
                end
            end
        end
        for id,rows in pairs(app.ForeverServices or {}) do project(id,rows,false) end
        if A then for id,rows in pairs(A.extra) do project(id,rows,false) end end
        if T then for id,rows in pairs(app.trainers) do project(id,rows,true) end end
        table.sort(list,function(a,b)
            if (not not a.topic)~=(not not b.topic) then return not not a.topic end
            if a.kind~=b.kind then return a.kind<b.kind end
            if a.r.id~=b.r.id then return a.r.id<b.r.id end
            if a.id~=b.id then return a.id<b.id end
            if a.y~=b.y then return a.y<b.y end
            return a.x<b.x
        end)
        return list
    end
    -- A town name is only a clue. Suggest an inn when exactly one known
    -- friendly innkeeper is close to that town's centre on the same map.
    function service:innNear(place)
        local r=place.region
        local center={n=r.n+r.dn*place.y,w=r.w+r.dw*place.x}
        local inn
        for _,p in ipairs(locations()) do
            if p.kind=="innkeeper" and p.r==r and distance(center,p)<=120^2 then
                if inn then return end
                inn=p
            end
        end
        return inn
    end
    -- Rebuild only when the faction or a service filter changes. For a
    -- camera move, walk the visible categories on this chart alone.
    local function enable(kind,key)
        local value=actions.setting(key,false)==true
        if enabled[kind]~=value then enabled[kind]=value;active=nil end
        return value
    end
    local function visibleSites()
        local list=locations()
        if not active then
            active={}
            local shownTrainers={}
            for _,p in ipairs(list) do
                local show=enabled[p.kind]
                if p.topic and type(show)=="string" then show=p.topic==show end
                p.showAmmo=p.ammo and p.ammo[enabled.ammo]
                if (show or p.showAmmo or enabled.vendor and p.sells) and
                    (p.kind=="mailbox" or shownTrainers[p.id]~=p.r) then
                    if p.topic then shownTrainers[p.id]=p.r end
                    local data=p.r.data
                    local sites=active[data]
                    if not sites then sites={};active[data]=sites end
                    sites[#sites+1]=p
                end
            end
        end
        return active
    end
    function service:search(raw,matches)
        local q=key(raw)
        if (#q<3 and q~="ah") or not app.ForeverServices then return end
        local words=raw:lower():gsub("auction%s+house","auctionhouse"):gsub("stable%s+master","stablemaster")
            :gsub("spirit%s+healer","spirithealer")
        local first,rest=words:match("^(%S+)%s+(.+)$")
        local before,last=words:match("^(.+)%s+(%S+)$")
        local kind,filter=kinds[q]
        if kinds[first] then kind,filter=kinds[first],rest
        elseif kinds[last] then kind,filter=kinds[last],before end
        local topic,skill,training,stock
        if A then
            local item,place=A.request(raw)
            if item then stock,filter,kind=item,place,nil end
        end
        if T and not kind and not stock then
            training,filter,topic,skill=T.request(raw)
            if not training then filter=nil end
        end
        local zone=filter and book:regionFor(filter)
        local fragment=filter and key(filter)
        local near
        if filter and not zone then
            for _,p in ipairs(book.places) do
                if p.kind=="Landmark" and key(p.name)==fragment then
                    near={u=p.u,v=p.v,r=p.region}
                    break
                end
            end
        end
        local focus=actions.zone()
        local player=actions.player
        local r=player.data and book.byID[player.zone]
        local here=r and {n=r.n+r.dn*player.y,w=r.w+r.dw*player.x}
        local namedTrainers
        for i,p in ipairs(locations()) do
            local byName=p.kind~="mailbox" and (not kind and not training and not stock or filter and not zone and not near) and p.alias:find(q,1,true)
            if byName and namedTrainers and namedTrainers[p.id]==p.r then byName=nil end
            local category=kind==p.kind or (kind=="vendor" and p.sells)
                or stock and p.ammo and p.ammo[stock]
                or training and p.topic and T.matches(p,training,topic,skill)
            local match=category and (not filter or zone==p.r or
                (not zone and fragment~="" and p.zone:find(fragment,1,true)))
            if near and category and near.r==p.r then
                local yards=p.r.data.size*1600/3
                match=((near.u-p.u)^2+(near.v-p.v)^2)*yards^2<320^2
            end
            if match or byName then
                if byName and p.topic then
                    namedTrainers=namedTrainers or {}
                    namedTrainers[p.id]=p.r
                end
                local d=here and r.data==p.r.data and distance(here,p) or math.huge
                local named=byName or p.kind~="mailbox" and p.kind~="spirithealer" and p.kind~="repair"
                matches[#matches+1]={coordinate=p.r,x=p.x,y=p.y,label=p.name,service=p,
                    name=(named or stock) and p.name.."  ·  "..p.r.name or p.title,
                    note=stock and p.ammoNote or p.unknown and p.ammoNote or p.note,reported=true,
                    rank=p.r.id==focus and 3 or 4,distance=d,serial=i}
            end
        end
    end
    function service:hit(x,y)
        if not x then return end
        for i=1,count do
            local icon=pool[i]
            if icon.opacity>=.45 and abs(x-icon.dx)<=radius and abs(y-icon.dy)<=radius then
                return icon.location,icon.group
            end
        end
    end
    local hovering,shownCount
    function service:tooltip(owner,p,anchor)
        GameTooltip:SetOwner(owner,anchor)
        GameTooltip:SetText(p.name)
        GameTooltip:AddLine(p.topic and T.display(p.kind,p.topic) or titles[p.kind],1,.82,0)
        if p.unknown then GameTooltip:AddLine("Faction access unconfirmed.",1,.82,0) end
        if p.weapons then GameTooltip:AddLine("Recorded skills · "..p.weapons,1,1,1,true) end
        if p.ammo then A.tooltip(p.ammo) end
        if p.id==258878 then GameTooltip:AddLine("Visiting auctioneer. May be absent.",1,.82,0) end
        GameTooltip:AddLine("~ "..p.title,1,1,1)
        GameTooltip:AddLine("Click to review a pin.",.8,.8,.8)
        GameTooltip:Show()
    end
    function service:hover(x,y)
        local p,group=self:hit(x,y)
        local n=group and #group
        if hovering==p and shownCount==n then return end
        hovering,shownCount=p,n
        if not p then
            if GameTooltip:IsOwned(view) then GameTooltip:Hide() end
            return
        end
        if n==1 then return self:tooltip(view,p,"ANCHOR_CURSOR") end
        GameTooltip:SetOwner(view,"ANCHOR_CURSOR")
        GameTooltip:SetText(fmt("%d nearby services",n))
        for i=1,math.min(n,5) do
            local item=group[i]
            local name=item.showAmmo and item.name.."  "..item.ammoNote or item.topic and item.name.."  "..item.note or item.name
            GameTooltip:AddLine(fmt("%s   %.1f, %.1f",name,item.x*100,item.y*100),1,1,1)
        end
        if n>5 then GameTooltip:AddLine(fmt("+ %d more",n-5),1,.82,0) end
        GameTooltip:AddLine("Click to choose a service.",.8,.8,.8)
        GameTooltip:Show()
    end
    -- During grouping, keep each icon in every column touched by its
    -- collision box. Appending in draw order preserves tie breaking.
    -- Later layout passes can move icons, so they use the live pool.
    local columns,floor={},math.floor
    local function indexIcon(icon,x,gap)
        for k=floor((x-gap)/64),floor((x+gap)/64) do
            local col=columns[k]
            if not col then col={n=0};columns[k]=col end
            col.n=col.n+1
            col[col.n]=icon
        end
    end
    local function overlap(candidates,n,x,y,hw,hh,kind)
        local nearest,best
        for i=1,n do
            local other=candidates[i]
            local dx,dy=x-other.dx,y-other.dy
            if abs(dx)<hw+radius+1 and abs(dy)<hh+radius+1 then
                if not kind then return other end
                -- Prefer a nearby repair icon over folding a second vendor
                -- into the first mailbox that happened to be drawn.
                local same=other.location.kind==kind
                local d=dx*dx+dy*dy
                if not nearest or (same and nearest.location.kind~=kind)
                    or (other.location.kind==nearest.location.kind and d<best) then
                    nearest,best=other,d
                end
            end
        end
        return nearest
    end
    function service:overlap(x,y,hw,hh,kind)
        return overlap(pool,count,x,y,hw,hh,kind)
    end
    local function coversPin(x,y,r)
        r=r or radius
        for _,h in ipairs(pins) do
            if abs(x-h.x)<r+13 and y>=h.y-r-27 and y<=h.y+r+4 then return true end
        end
    end
    local function clear(icon,x,y,travel)
        local r=icon.radius
        if abs(x)>=width/2-r-2 or abs(y)>=height/2-r-2 then return end
        if coversPin(x,y,r) or travel:overlap(x,y,r+1,r+1,icon) then return end
        local gap=r+radius+3
        for i=1,count do
            local b=pool[i]
            -- An offset may be released even if the camera doesn't move.
            if b~=icon and (abs(x-b.ax)<gap and abs(y-b.ay)<gap or
                abs(x-b.dx)<gap and abs(y-b.dy)<gap) then return end
        end
        return true
    end
    -- Both service and travel markers reserve their original layout slots
    -- so a moving player can release them without another camera redraw.
    function service:away(icon,ax,ay,x,y,limit,travel)
        for d=12,60,12 do
            local best,bx,by=0
            for _,v in ipairs(directions) do
                local a,b=ax+d*v[1],ay+d*v[2]
                local distance=(x-a)^2+(y-b)^2
                if distance>=limit and distance>best and clear(icon,a,b,travel) then best,bx,by=distance,a,b end
            end
            if bx then return bx,by end
        end
        return ax,ay
    end
    function service:avoidPlayer(x,y,r,travel)
        if count==0 or (x==lastX and y==lastY and r==lastR) then return end
        lastX,lastY,lastR=x,y,r
        local limit=((r or 0)+radius+4)^2
        local changed=self.offset
        self.offset=false
        for i=1,count do
            local icon=pool[i]
            local a,b=icon.ax,icon.ay
            if x and (x-a)^2+(y-b)^2<limit then
                a,b=self:away(icon,a,b,x,y,limit,travel)
            end
            if a~=icon.dx or b~=icon.dy then
                icon.dx,icon.dy=a,b
                icon:ClearAllPoints()
                icon:SetPoint("CENTER",view,"CENTER",a,-b)
                local group=icon.group
                if a~=icon.ax or b~=icon.ay then
                    if not group.line then
                        group.line=view:CreateLine(nil,"ARTWORK",nil,4)
                        group.line:SetThickness(1.5)
                        group.line:SetColorTexture(1,.8,.39,.85)
                    end
                    group.line:SetStartPoint("CENTER",view,icon.ax,-icon.ay)
                    group.line:SetEndPoint("CENTER",view,a,-b)
                    group.line:SetAlpha(icon.opacity)
                    group.line:Show()
                elseif group.line then group.line:Hide() end
            end
            if a~=icon.ax or b~=icon.ay then self.offset=true end
        end
        return changed or self.offset
    end
    function service:draw(layers,cx,cy,scale,W,H,hits,extra,quiet)
        local old=count
        width,height,pins=W,H,hits
        lastX,lastY,lastR,self.offset=nil,nil,nil,false
        count=0
        radius=10+(extra or 0)*.5
        local any=enable("mailbox","mailboxes")
        if A then
            local mode=actions.setting("ammoVendors","off")
            if enabled.ammo~=mode then enabled.ammo,active=mode,nil end
            any=mode=="all" or mode=="arrows" or mode=="bullets" or any
        end
        any=enable("repair","repairs") or any
        for _,layer in ipairs(app.serviceLayers) do
            any=enable(layer[1],layer[2]) or any
        end
        if T then
            local mode=actions.setting("classTrainers","off")
            local class=mode=="all" or mode=="mine" and T.playerClass() or false
            local trade=actions.setting("tradeTrainers","off")
            local subject=trade=="all" or trade~="off" and T.options[2][4][trade] or false
            if enabled.class~=class or enabled.trade~=subject then
                enabled.class,enabled.trade,active=class,subject,nil
            end
            any=any or class or subject
            for _,s in ipairs(T.switches) do any=enable(s[5],s[1]) or any end
        end
        if not quiet and any and app.ForeverServices then
            local zoom=actions.setting("serviceZoom","local")
            local threshold=zoom=="early" and .14 or zoom=="close" and .60 or .30
            local margin=radius+1
            for _,col in pairs(columns) do col.n=0 end
            local function place(p,x,y,opacity)
                if abs(x)>=W/2-margin or abs(y)>=H/2-margin then return end
                if coversPin(x,y) then return end
                local col=columns[floor(x/64)]
                local neighbor=col and overlap(col,col.n,x,y,margin,margin,p.kind)
                if neighbor then
                    local group=neighbor.group
                    group[#group+1]=p
                    return
                end
                count=count+1
                local icon=pool[count]
                if not icon then
                    icon=view:CreateTexture(nil,"OVERLAY",nil,1)
                    icon.group={}
                    pool[count]=icon
                end
                local group=icon.group
                for i=#group,2,-1 do group[i]=nil end
                group[1]=p
                if icon.radius~=radius then icon:SetSize(radius*2,radius*2);icon.radius=radius end
                if icon.opacity~=opacity then icon:SetAlpha(opacity);icon.opacity=opacity end
                local texture=p.showAmmo and p.ammo.texture or textures[p.kind]
                if icon.art~=texture then
                    icon:SetTexture(texture)
                    icon.art=texture
                    app.ink.roundMarker(view,icon,texture:find("Interface\\Icons\\",1,true)==1,"OVERLAY",1)
                end
                app.ink.markerRim(icon,opacity)
                icon.dx,icon.dy,icon.location=x,y,p
                icon.ax,icon.ay=x,y
                indexIcon(icon,x,margin*2)
                icon:ClearAllPoints()
                icon:SetPoint("CENTER",view,"CENTER",x,-y)
                icon:Show()
            end
            local byMap
            for _,part in ipairs(layers) do
                local span=scale*part.width
                local ratio=span/(part.data.size*1600/3)/threshold
                if ratio>.8 then
                    local opacity=math.min(1,(ratio-.8)*5)
                    local left,top=(part.x-cx)*scale,(part.y-cy)*scale
                    byMap=byMap or visibleSites()
                    local sites=byMap[part.data]
                    if sites then
                        for _,p in ipairs(nearby(sites,part.data,left,top,span,W,H)) do
                            place(p,left+span*p.u,top+span*p.t,opacity)
                        end
                    end
                end
            end
        end
        for i=1,math.max(count,old) do
            local icon=pool[i]
            local group=icon.group
            if group.line then group.line:Hide() end
            if i>count then app.ink.markerRim(icon);icon:Hide() end
            if i<=count and #group>1 then
                if not group.badge then
                    local badge=app.ink.text(view,12,app.ink.gold,"RIGHT","OUTLINE")
                    badge:SetDrawLayer("OVERLAY",1)
                    badge:SetPoint("BOTTOMRIGHT",icon,"BOTTOMRIGHT",1,-1)
                    group.badge=badge
                end
                if group.total~=#group then
                    group.total=#group
                    group.badge:SetText(tostring(#group))
                end
                group.badge:SetAlpha(icon.opacity)
                group.badge:Show()
            elseif group.badge then group.badge:Hide() end
        end
        if count==0 then self:hover() end
    end
    return service
end
