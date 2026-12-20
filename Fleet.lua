local _,app=...
local T=app.timetable
if not T then return end
local min,max=math.min,math.max
-- Horizontal offset in half-label widths, vertical anchor (above,
-- center, below), extra rise and optional clearance beyond the hull.
-- Allocate once, in preference order from centered to outer positions.
local slots={
    {0,1,0},{0,-1,0},
    {-.84,1,0},{-.84,-1,0},{.84,1,0},{.84,-1,0},
    {-1,0,0,4},{1,0,0,4},{-1,0,21,4},{1,0,21,4},{-1,0,-21,4},{1,0,-21,4},
    {-1,1,0,4},{-1,-1,0,4},{1,1,0,4},{1,-1,0,4},
    {-.6,1,19},{-.6,-1,-19},{.6,1,19},{.6,-1,-19},
    {-1,0,12,28},{-1,0,-12,28},{1,0,12,28},{1,0,-12,28},
}
-- Close-up sprites can be wider than the available caption space. Check
-- only the bands touched by the label and allow it beside a narrow bow.
local function boatOverlap(v,x,y,half)
    local bounds=v.outline
    local pixels=256/v.size
    local left=128+(x-half-3-v.x)*pixels
    local right=128+(x+half+3-v.x)*pixels
    if right<=bounds[1] or left>=bounds[3] then return 0 end
    local top=128+256*6/68+(v.y-y-19)*pixels
    local bottom=top+38*pixels
    if bottom<=bounds[2] or top>=bounds[4] then return 0 end
    local area=0
    for row=max(0,math.floor(top/8)),min(31,math.floor(bottom/8)) do
        local i=5+row*2
        local width=min(right,bounds[i+1])-max(left,bounds[i])
        if width>0 then area=area+width*(min(bottom,row*8+8)-max(top,row*8)) end
    end
    return area
end
local function estimate(v,now)
    local r=v.route
    local stop,waiting,elapsed,duration=T.state(r,T.phase(r,now))
    local x,y,bearing,foam=T.position(v.paths,stop,waiting,elapsed,v,now)
    return x,y,bearing,foam,stop,waiting,duration-elapsed
end

-- The projected hull stays on its route at every zoom. Move only the
-- caption around player, pin and quest markers at crowded piers.
function app.NewFleet(view,localPoint,owner)
    local fleet={ships={}}
    for id=1,11 do
        local split=id==10 or id==11
        local air=split or id==2 or id==5 or id==6
        local v={player=owner.player,route=T.routes[id],air=air,split=split,clock=id*.31,elapsed=0}
        -- East/west poses fill about 94.5 of 128 pixels. Preserve the
        -- measured zeppelin length and use the docked Skyborne ship as
        -- the Skycutter reference (see tools/check_transport_inventory.py).
        if air then v.frameYards=split and 127 or 105 end
        app.AttachVessel(v,view,split and "Cutter" or air and "Zeppelin" or "Ferry")
        fleet.ships[id]=v
    end
    function fleet:close()
        if not self.enabled then return end
        for _,v in ipairs(self.ships) do v:release() end
        self.enabled=false
    end
    function fleet:camera(layers,cx,cy,scale,w,h)
        if not layers or not GetServerTime then
            if self.enabled then self:close() end
            return
        end
        self.enabled=true
        self.cx,self.cy,self.scale,self.w,self.h=cx,cy,scale,w,h
        local isle=layers[1].data==app.atlas.isle
        if self.isle~=isle then
            self.isle=isle
            for i,v in ipairs(self.ships) do
                v.isle=isle
                if not isle or v.split then
                    v.paths=T.paths(v.route,layers,localPoint)
                else v.paths=nil;v:release() end
            end
        end
        self.span=layers[1].data.size*1600/3/layers[1].width
        self:tick(0,true)
    end
    -- Layout runs after all positions are known. The previously placed
    -- labels and every visible hull reserve space, including the player.
    local visible={}
    local function conflict(index,count,x,y,half,ignoreSelf)
        if owner.occupied and owner.occupied(x,y,half,16) then return true end
        if owner.px and math.abs(x-owner.px)<half+owner.clearance and
            math.abs(y-owner.py)<16+owner.clearance then return true end
        for j=1,count do
            local b=visible[j]
            if j<index and math.abs(x-b.labelX)<half+b.halfWidth and math.abs(y-b.labelY)<34 then return true end
            if b.large then
                if (j~=index or not ignoreSelf) and boatOverlap(b,x,y,half)>0 then return true end
            elseif math.abs(x-b.x)<half+b.radius and math.abs(y-b.centerY)<16+b.radius then return true end
        end
        return false
    end
    local function arrange()
        local count=0
        local edgeX,edgeY=fleet.w*.5,fleet.h*.5
        for i=0,#fleet.ships do
            local v=i==0 and owner or fleet.ships[i]
            if v.shown then
                v.reflow=nil
                if v.recenter then v.recenter=v.recenter-fleet.layout end
                v.large=v.size>128 and v.outline
                v.radius=v.size*.32
                v.centerY=v.y+(v.air and .08*v.size or 0)
                if math.abs(v.x)<=edgeX+v.radius and math.abs(v.centerY)<=edgeY+v.radius then
                    count=count+1
                    visible[count]=v
                elseif v.captionVisible then
                    v.label:Hide()
                    v.timer:Hide()
                    if v.leader then v.leader:Hide() end
                    v.captionVisible=nil
                end
            end
        end
        for i=1,count do
            local v=visible[i]
            local half,size=v.halfWidth,v.size
            local high=v.y+size*(v.air and .46 or .43)+20
            local low=v.y-size*(v.air and .42 or .36)-20
            if v.large then
                high=v.y+size*((128-v.outline[2])/256+6/68)+22
                low=v.y+size*((128-v.outline[4])/256+6/68)-22
            end
            local top=v.wakeBelow
            local bestX,bestY,bestSlot,clear
            -- Center above/below first. Allow horizontal offsets or a
            -- side placement at a crowded dock. Keep a clear choice stable.
            local prefer=v.slot
            if prefer and prefer>2 and (v.recenter or 0)<=0 then prefer=nil end
            for try=0,#slots do
                local slot=try
                if try==0 then slot=prefer or 0
                elseif try<=2 and not top then slot=3-try end
                if slot>0 and (try==0 or slot~=prefer) then
                    local spec=slots[slot]
                    local radius=v.radius
                    if v.large and spec[4] then
                        radius=math.abs(v.outline[spec[1]<0 and 1 or 3]-128)*size/256
                    end
                    local x=v.x+spec[1]*(half+(spec[4] and radius+spec[4] or 0))
                    local y=(spec[2]==1 and high or spec[2]==-1 and low or v.centerY)+spec[3]
                    x=max(half-edgeX,min(edgeX-half,x))
                    if math.abs(y)<=edgeY-17 then
                        if not bestSlot then bestX,bestY,bestSlot=x,y,slot end
                        if not conflict(i,count,x,y,half) then
                            bestX,bestY,bestSlot,clear=x,y,slot,true
                            break
                        end
                    end
                end
            end
            -- At maximum zoom the long diagonal of the ship can fill the
            -- entire window. Check the four clear corners before stacking.
            if not clear and v.large then
                local least=math.huge
                for sign=-1,1,2 do
                    local y=sign*(edgeY-17)
                    for side=-1,1,2 do
                        local x=side*(edgeX-half)
                        if not conflict(i,count,x,y,half,true) then
                            local overlap=boatOverlap(v,x,y,half)
                            if overlap<least then
                                least,bestX,bestY,bestSlot=overlap,x,y,0
                                clear=overlap==0
                                if clear then break end
                            end
                        end
                    end
                    if clear then break end
                end
            end
            -- At a screen edge, clamping can squeeze all the choices
            -- into the same gap. Try stacking against a neighbor instead.
            if not clear then
                local x=max(half-edgeX,min(edgeX-half,v.x))
                local nearest=81
                for j=1,i-1 do
                    local b=visible[j]
                    if math.abs(b.labelX-x)<half+b.halfWidth then
                        for offset=-35,35,70 do
                            local y=b.labelY+offset
                            local distance=math.abs(y-v.centerY)
                            if distance<nearest and math.abs(y)<=edgeY-17 and not conflict(i,count,x,y,half) then
                                bestX,bestY,bestSlot,nearest=x,y,0,distance
                            end
                        end
                    end
                end
            end
            -- A dense quest cluster may occupy all near slots. Search
            -- outwards in rows, keeping both text lines on the chart.
            if not clear and bestSlot~=0 then
                for k=1,4 do
                    for side=-1,1 do
                        local x=max(half-edgeX,min(edgeX-half,v.x+side*(half+v.radius+16*k)))
                        for sign=-1,1,2 do
                            local y=v.centerY+sign*(v.radius+18*k)
                            if math.abs(y)<=edgeY-17 and not conflict(i,count,x,y,half) then
                                bestX,bestY,bestSlot,clear=x,y,0,true
                                break
                            end
                        end
                        if clear then break end
                    end
                    if clear then break end
                end
            end
            if not bestSlot then
                bestX=max(half-edgeX,min(edgeX-half,v.x))
                bestY,bestSlot=0,2
            end
            if prefer~=bestSlot then v.recenter=.9 end
            v.slot,v.labelX,v.labelY=bestSlot,bestX,bestY
            v.labelDX,v.labelDY=bestX-v.x,bestY-v.y
            v:pointToLabel()
            local above=bestY>v.centerY
            v:placeLabel(above,bestX-v.x-.018*size,bestY-v.y+.023*size+(above and -16 or 16))
        end
    end
    function fleet:tick(dt,refresh)
        if not self.enabled then return end
        self.layout=(self.layout or 0)+dt
        local dirty=refresh or owner.reflow or self.layout>=.08
        local now=T.now()
        for i,v in ipairs(self.ships) do
            if v.paths then
                v.elapsed=v.elapsed+dt
                v.clock=v.clock+dt
                if refresh or v.shown or v.elapsed>=.1 then
                    v.elapsed=0
                    local x,y,a,foam,stop,waiting,seconds
                    if now then x,y,a,foam,stop,waiting,seconds=estimate(v,now) end
                    if x then
                        x,y=(x-self.cx)*self.scale,(self.cy-y)*self.scale
                        local size=v.air and max(34,self.scale*v.frameYards/self.span)
                            or app.BoatSize(self.scale,self.span)
                        if math.abs(x)<self.w/2+size and math.abs(y)<self.h/2+size then
                            v.mapX,v.mapY=x,y
                            v.x,v.y=x,y
                            local caption,timer=T.caption(v,v.route,stop,waiting,seconds,size,false)
                            v:render(x,y,a,foam,size,caption,self.w,self.h,true,timer)
                            dirty=dirty or v.reflow
                        else v:hide() end
                    else v:hide() end
                end
            end
        end
        if dirty then arrange();self.layout=0 end
    end
    return fleet
end
