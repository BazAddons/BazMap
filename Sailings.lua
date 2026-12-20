-- Interpolate each direction independently in elapsed seconds. Inland
-- runs use the reference curve throughout. A cross-continent run uses an
-- illustrated connection across the map-loading gap on the combined chart.
local _,app=...
local T=app.timetable
if not T then return end
local max,min,sqrt,atan2,pi=math.max,math.min,math.sqrt,math.atan2,math.pi
local lanes={
    ratchet={22,26, 26,30, 36,33, 44,36, 49,39},
    eagle={45,32, 31,22, 24,20},
    princess={57,29, 57,21, 56,15},
    thunder={26,18, 36,14, 45,10, 49,9},
    river={26,36, 36,39, 46,41, 55,41.2, 63,39, 66.7,35, 67,30, 66.5,29},
    -- From the supplied Auberdine to Stormwind loading illustration.
    sw={5.5,10.4, 4.1,8.4, 4,5.6, 5,2.8, 7.5,1.3, 11,1.4, 16,3.1,
        22.8,6.6, 28,10.8, 34,13.2, 40,15.2, 44,18.7, 46,23.8, 47.4,27.8, 49.1,29.65},
}
-- The two Lady Mehley loading screens pass on opposite sides of the
-- Maelstrom. The return to Menethil takes the northern arc.
local theramore={
    [1]={51.48,21.52, 50.22,21.51, 48.21,21.97, 46.32,22.73,
        44.46,23.63, 42.86,24.51, 41.61,25.61, 40.38,26.68,
        38.95,27.55, 36.98,28.08, 34.78,28.32, 32.59,28.38,
        30.38,28.16, 28.15,27.69, 26.14,27.45, 23.83,27.83, 22.21,28.34},
    [2]={21.47,26.05, 23.23,25.54, 24.57,24.73, 25.72,23.42, 27.09,21.55,
        28.21,20.29, 29.73,19.28, 31.72,18.54, 33.82,18.13, 35.89,18.09,
        38.04,18.43, 40.12,19.16, 42.23,19.88, 44.4,20.52, 46.56,21.24,
        48.68,21.73, 49.9,21.82, 51.29,21.75, 52.57,21.61},
}
-- Bravery's two loading illustrations have different headlands and turns.
-- Use chart units keyed by departure stop. Menethil to Southshore has
-- continuous local samples and needs no offshore connection.
local bravery={
    [2]={53.38,19.35, 52.22,20.4, 51.2,20.68, 49.59,20.61, 46.97,19.82, 44.21,18.45,
        40.15,15.73, 33.64,11.31, 26.99,6.17, 19.33,2.38, 14.28,1.12,
        9.54,.62, 6.9,.93, 4.76,2.34, 3.39,4.34, 3.09,5.87, 3.46,7.39,
        4.99,8.93, 6.97,10.34, 8.5,11.8},
    [3]={8.54,12.43, 7.88,12.68, 7.16,12.46, 6.47,11.8, 5.16,9.91, 3.61,8.28, 2.78,6.74,
        2.66,5.87, 3.16,3.58, 4.64,1.9, 6.99,1.08, 9.24,.99, 14.55,1.51,
        20.3,3.22, 27.42,7.09, 34.89,12.48, 40.48,15.89, 44.18,18.32,
        46.69,19.69, 49.82,20.88, 51.41,20.85, 53.2,20.2},
}
local function cubic(a,b,v,w,t,len)
    local c=v*len
    local d=3*(b-a)-2*c-len*w
    local e=2*(a-b)+c+len*w
    return a+t*(c+t*(d+t*e)),(c+t*(2*d+t*3*e))/len
end
local function point(path,time,horizontal)
    local k=path.cursor or 1
    while k>1 and path[k].t>time do k=k-1 end
    while k<#path-1 and path[k+1].t<time do k=k+1 end
    path.cursor=k
    local a,b=path[k],path[k+1]
    local len=b.t-a.t
    local u=min(1,max(0,(time-a.t)/len))
    local x,dx=cubic(a.x,b.x,a.dx,b.dx,u,len)
    if horizontal and a.groundY then
        return x,(cubic(a.groundY,b.groundY,a.groundDY,b.groundDY,u,len))
    end
    local y,dy=cubic(a.y,b.y,a.dy,b.dy,u,len)
    return x,y,dx,dy
end
local function projectPiece(piece,instance,layers,project,heights)
    for _,part in ipairs(layers) do
        local d=part.data
        if d.instance==instance then
            local knots={}
            local span=d.size*1600/3
            local tilt=math.cos(d.angle)
            local offset=d.datum*math.sin(d.angle)/span
            for j=1,#piece,5 do
                local u,v=project(d,piece[j+1],piece[j+2])
                knots[#knots+1]={t=piece[j],x=part.x+part.width*u,
                    y=part.y+part.width*(d.aspect/2+(v-d.aspect/2)*tilt+offset),
                    dx=-piece[j+4]*part.width/span,dy=-piece[j+3]*part.width*tilt/span}
            end
            -- The chart tilts toward the player. Lift the flight track in
            -- map space so a stationary airship stays tied to its platform.
            if heights then
                local lift=part.width*math.sin(d.angle)/span
                for j,p in ipairs(knots) do
                    -- Keep the unlifted spline for horizontal proximity tests.
                    p.groundY,p.groundDY=p.y,p.dy
                    p.y=p.y-heights[j]*lift
                    if j>1 and j<#knots then
                        local speed=(heights[j+1]-heights[j-1])/(knots[j+1].t-knots[j-1].t)
                        p.dy=p.dy-speed*lift
                    end
                end
            end
            return knots,part
        end
    end
end
local function bridge(code,stop,leg)
    local a,b=leg.first,leg.last
    local directed=code=="bravery" and bravery or code=="theramore" and theramore
    local lane=directed and directed[stop] or lanes[code] or {}
    -- Travel at harbor speed through the last outbound sample. The exact
    -- loading screen varies by client. Allow another 1.5 seconds beyond
    -- the estimated transfer before accelerating across the world chart.
    -- Rut'theran has only a short local gap, not an ocean crossing.
    local lastOut=a[#a]
    local start,finish=lastOut.t-2,b[1].t+2
    if code~="tree" then
        leg.loading=(lastOut.t+b[1].t)*.5
        start,finish=leg.loading+1.5,b[1].t+11
        local dt=start-lastOut.t
        a[#a+1]={x=lastOut.x+lastOut.dx*dt,y=lastOut.y+lastOut.dy*dt,
            t=start,dx=lastOut.dx,dy=lastOut.dy}
    end
    local x,y,dx,dy=point(a,start)
    local X,Y,DX,DY=point(b,finish)
    local path={{x=x,y=y,t=0,dx=dx,dy=dy}}
    local function add(u,v)
        local prev=path[#path]
        local len=sqrt((prev.x-u)^2+(prev.y-v)^2)
        if len>.00001 then path[#path+1]={x=u,y=v,t=prev.t+len} end
    end
    if code=="princess" and stop==2 then
        add(56/68,14/68)
        add(53/68,20/68)
        add(49/68,26/68)
        add(48/68,32/68)
        add(49/68,35/68)
    elseif stop==1 or directed then
        for i=1,#lane,2 do add(lane[i]/68,lane[i+1]/68) end
    else
        local from=#lane-1
        if code=="ratchet" then
            add(51.25/68,40.4/68)
        elseif code=="river" then
            add(66.55/68,31.7/68)
            from=from-4
        elseif code=="sw" then
            add(48/68,27/68)
            from=from-4
        end
        for i=from,1,-2 do add(lane[i]/68,lane[i+1]/68) end
    end
    add(X,Y)
    local last=path[#path]
    -- Ocean crossings compress a continent of travel into a few seconds.
    -- Use distance along the lane as the spline parameter. Ease the clock
    -- separately so both heading and velocity meet the harbor track.
    local entry,exit=sqrt(dx*dx+dy*dy),sqrt(DX*DX+DY*DY)
    path[1].dx,path[1].dy=dx/entry,dy/entry
    last.dx,last.dy=DX/exit,DY/exit
    leg.entry,leg.exit,leg.distance=entry,exit,last.t
    for i=2,#path-1 do
        local prev,p,nextPoint=path[i-1],path[i],path[i+1]
        local dt=nextPoint.t-prev.t
        p.dx,p.dy=(nextPoint.x-prev.x)/dt,(nextPoint.y-prev.y)/dt
    end
    leg.join,leg.start,leg.finish=path,start,finish
end

function T.paths(r,layers,project)
    -- The chart owns its projection. Hover works without animation and
    -- reuses its knots when both are active. A chart change replaces layers.
    if layers.pathProject~=project then
        layers.pathProject,layers.sailings=project,{}
    end
    if layers.sailings[r] then return layers.sailings[r] end
    local paths={}
    if app.transportRoutes[r.id][1]=="Boat" then
        paths.yards=layers[1].data.size*1600/3/layers[1].width
    end
    for i,pieces in ipairs(app.sailingCurves[r.code]) do
        local origin,dest=r.stops[i],r.stops[i%#r.stops+1]
        local heights=not layers.horizontal and app.sailingElevation[r.code] and app.sailingElevation[r.code][i]
        local first=projectPiece(pieces[1],origin.instance,layers,project,heights and heights[1])
        local last,arrival
        if pieces[2] then
            last,arrival=projectPiece(pieces[2],dest.instance,layers,project,heights and heights[2])
        end
        local leg={first=first,last=last,arrival=arrival,total=(dest.arrive-origin.depart)%r.period}
        if first and last then
            bridge(r.code,i,leg)
        elseif pieces[2] then
            -- Only one side of the transfer belongs to this chart.
            leg.transfer=(pieces[1][#pieces[1]-4]+pieces[2][1])*.5
        end
        paths[i]=leg
    end
    layers.sailings[r]=paths
    return paths
end
-- Sample the same Hermite pieces for dock hover. Only the illustrated
-- transfer gets faint dots. A different chart has no connecting segment.
function T.traceLeg(leg,scale,emit)
    local function section(path,first,last,link)
        if not path then return end
        first=first or path[1].t
        last=last or path[#path].t
        local x,y=point(path,first)
        for j=2,#path do
            local a,b=path[j-1],path[j]
            local lo,hi=max(first,a.t),min(last,b.t)
            if hi>lo then
                -- Subdivide long spans at closer zooms without oversampling
                -- the short knots at a pier on a continent-wide overview.
                local pixels=(math.abs(b.x-a.x)+math.abs(b.y-a.y))*scale
                local count=min(48,math.ceil(sqrt(pixels/10))+1)
                for k=1,count do
                    local u,v=point(path,lo+(hi-lo)*k/count)
                    emit(x,y,u,v,link)
                    x,y=u,v
                end
            end
        end
    end
    section(leg.first,nil,leg.start or leg.transfer,false)
    section(leg.join,nil,nil,true)
    section(leg.last,leg.finish or leg.transfer,nil,false)
end

local function sample(leg,time)
    if leg.transfer then
        if time<leg.transfer then
            if leg.first then return point(leg.first,time) end
        elseif leg.last then return point(leg.last,time) end
        return
    end
    if not leg.join or time<=leg.start then return point(leg.first,time) end
    if time>=leg.finish then return point(leg.last,time) end
    local len=leg.finish-leg.start
    local distance=cubic(0,leg.distance,leg.entry,leg.exit,(time-leg.start)/len,len)
    return point(leg.join,distance)
end
local function heading(dx,dy) return atan2(-dy/.8660254,dx) end
-- The 139-yard sprite trails foam out to (.35 + .85) sprite widths.
-- Let the stern clear the departure pier before the wake builds. On
-- approach only the bow projects toward the destination. Undo map tilt
-- before comparing either distance so the fade is independent of heading.
local function pierFade(x,y,p,yards,clear)
    local dx,dy=(x-p.x)*yards,(y-p.y)*yards/.8660254
    local d2=dx*dx+dy*dy
    if d2<=clear*clear then return 0 end
    if d2>=(clear+70)^2 then return 1 end
    local u=(sqrt(d2)-clear)/70
    return u*u*(3-2*u)
end
local function delta(part,x,y,player)
    local d=part.data
    local span=d.size*1600/3
    local east=(player.u-(x-part.x)/part.width)*span
    local north=((y-part.y)/part.width-d.aspect/2)*span-d.datum*math.sin(d.angle)
    return east,north/math.cos(d.angle)-(player.v-d.aspect/2)*span
end

-- A rider can load into the destination while the illustrated crossing
-- is still running. Select the actual inbound curve near that estimate.
-- Never use the player as the ship center or change the route clock.
local function nearArrival(leg,age,player)
    -- The transfer lies between samples. After the midpoint, point()
    -- holds the first inbound knot until its timestamp (at most 0.5 s).
    -- Comparing with the rounded knot time can miss the first local frame.
    if not leg.loading or age<leg.loading or age>=leg.finish then return false end
    local part=leg.arrival
    if not player or player.data~=part.data or player.instance~=part.data.instance then return false end
    local x,y=point(leg.last,age,true)
    local east,north=delta(part,x,y,player)
    return east*east+north*north<=80*80
end
function T.position(paths,i,waiting,age,vessel,now)
    local leg=paths[i]
    local inbound=false
    if vessel and leg.loading then
        -- Hold only through this crossing if a location read drops out.
        inbound=not waiting and age>=leg.loading and age<leg.finish and
            ((vessel.landing==leg and now and now<vessel.untilLanding) or nearArrival(leg,age,vessel.player))
        if inbound and now then
            vessel.landing,vessel.untilLanding=leg,now+leg.finish-age
        else
            vessel.landing,vessel.untilLanding=nil,nil
        end
    end
    if waiting then
        if not leg.first then return end
        local origin=leg.first[1]
        local _,_,vx,vy=sample(leg,.25)
        local direction=heading(vx,vy)
        if age<6 then
            local prev=paths[(i-2)%#paths+1]
            local _,_,dx,dy=sample(prev,prev.total-.25)
            local rotation=(direction-heading(dx,dy)+pi)%(2*pi)-pi
            local f=age/6
            direction=direction-rotation*(1-f*f*(3-2*f))
        end
        return origin.x,origin.y,direction,0
    end
    local x,y,dx,dy
    if inbound then x,y,dx,dy=point(leg.last,age)
    else x,y,dx,dy=sample(leg,age) end
    if not x then return end
    if age<.25 or age>leg.total-.25 then
        local _,_,vx,vy=sample(leg,min(leg.total-.25,max(.25,age)))
        dx,dy=vx,vy
    end
    local fade=min(1,age/8,(leg.total-age)/6)
    if paths.yards then
        local pier=paths[i%#paths+1].first[1]
        fade=min(fade,pierFade(x,y,leg.first[1],paths.yards,170),pierFade(x,y,pier,paths.yards,90))
    end
    return x,y,heading(dx,dy),fade
end

-- Compare two positions in horizontal yards, independent of camera scale,
-- sprite padding and the minimum size used at overview zoom.
function T.vesselOffset(r,now,player,layers,project)
    local i,waiting,age=T.state(r,T.phase(r,now))
    local origin,dest=r.stops[i],r.stops[i%#r.stops+1]
    if player.instance~=origin.instance and (waiting or player.instance~=dest.instance) then return end
    local paths=T.paths(r,layers,project)
    local leg=paths[i]
    local instance=origin.instance
    local vessel
    if not waiting and leg.transfer then
        -- Separate charts have no sea bridge. Use only timed local knots.
        if age>=leg.transfer then
            if not leg.last or age<leg.last[1].t then return end
            instance=dest.instance
        elseif not leg.first or age>leg.first[#leg.first].t then return end
    elseif not waiting and leg.join then
        -- Exclude extrapolated travel and the illustrated loading gap.
        local last=leg.loading and leg.first[#leg.first-1].t or leg.start
        if age>=leg.finish then instance=dest.instance
        elseif age>last then
            if not nearArrival(leg,age,player) then return end
            instance,vessel=dest.instance,{player=player}
        end
    end
    if instance~=player.instance then return end
    for _,part in ipairs(layers) do
        local d=part.data
        if d.instance==instance and d==player.data then
            local x,y,a=T.position(paths,i,waiting,age,vessel)
            local east,north=delta(part,x,y,player)
            local c,s=math.cos(a),math.sin(a)
            return math.sqrt(east*east+north*north),east*c+north*s,east*s-north*c,
                waiting and origin.name or dest.name,waiting
        end
    end
end
