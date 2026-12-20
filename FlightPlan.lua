local _,app=...
if not app.atlas then return end
local flights=app.flights
local fmt=string.format
local graph={}
for _,edge in ipairs(app.flightPaths) do
    local src=edge[1]
    graph[src]=graph[src] or {}
    table.insert(graph[src],edge)
end
local function clock(seconds)
    return fmt("%d:%02d",math.floor(seconds/60),seconds%60)
end
local function money(copper)
    local g,s,c=math.floor(copper/10000),math.floor(copper/100)%100,copper%100
    return (g>0 and g.."g " or "")..(s>0 and s.."s " or "")..(c>0 and c.."c" or copper==0 and "Free" or "")
end

-- Route identity comes from the open flight master's slots. Time a complete
-- ordered sequence, never apportion a through flight across its legs.
local function visible(v)
    if not (issecretvalue and issecretvalue(v)) then return v end
end
local build=GetBuildInfo and select(2,GetBuildInfo())
local function enabled()
    return build and app.host and app.host:Get("personalFlightTimes")==true
end
local function countdown()
    return app.host and app.host:Get("flightCountdown")==true
end
local function history()
    local h=type(BazMapCharacter)=="table" and BazMapCharacter.flightTimes
    if type(h)=="table" and h.build==build and type(h.rides)=="table" then return h.rides end
end
local function valid(seconds,base)
    return type(seconds)=="number" and seconds>=math.max(5,base*.4) and seconds<=base*2.5
end
local function samples(rides,key,base)
    local v=rides[key]
    if type(v)~="table" or #v<1 or #v>3 then return end
    for i=1,#v do
        if not valid(v[i],base) or v[i]%1~=0 then return end
    end
    return v
end
local function recent(rides,key,base)
    local v=samples(rides,key,base)
    if not v then return end
    if #v==1 then return v[1],1 end
    if #v==2 then return math.floor((v[1]+v[2]+1)/2),2 end
    local a,b,c=unpack(v)
    return a+b+c-math.min(a,b,c)-math.max(a,b,c),3
end
-- The planner and the active flight use the same fallback order. Only
-- complete through trips can supply a measured time for the whole ride.
local function duration(rides,key,base,legs)
    if not rides then return base end
    local total,n=recent(rides,key,base)
    if total then return total,n end
    local times
    if #legs>1 then
        for i,edge in ipairs(legs) do
            local t=recent(rides,edge[1].."/"..edge[2],edge[4])
            if t then
                times=times or {}
                times[i]=t
                base=base-edge[4]+t
            end
        end
    end
    return base,nil,times
end
local function save(trip,seconds)
    seconds=math.floor(seconds+.5)
    if not valid(seconds,trip.base) or type(BazMapCharacter)~="table" then return end
    local rides=history()
    if not rides then
        rides={}
        BazMapCharacter.flightTimes={build=build,rides=rides}
    end
    local v=samples(rides,trip.key,trip.base) or {}
    rides[trip.key]={seconds,v[1],v[2]}
end
-- Confirm both ends against the route geometry. Never save world positions.
local function near(edge,arrival)
    local zone=visible(C_Map.GetBestMapForUnit("player"))
    if not zone then return false end
    local pos=visible(C_Map.GetPlayerMapPosition(zone,"player"))
    if not pos then return false end
    local x,y=pos:GetXY()
    if not (visible(x) and visible(y) and x>=0 and x<=1 and y>=0 and y<=1 and x+y>0) then return false end
    local world,point=C_Map.GetWorldPosFromMapPos(zone,pos)
    if visible(world)~=edge[3] or not visible(point) then return false end
    local n,w=point:GetXY()
    local path=edge[6]
    local i=arrival and #path-1 or 1
    return visible(n) and visible(w) and (n-path[i])^2+(w-path[i+1])^2<=45^2
end
local window,active,installed
-- Sampled by the same half-second watcher that confirms landing. The map
-- can close and reopen without creating a second timer or restarting it.
function flights:remaining()
    if active and active.start and not active.landed and countdown() then
        local elapsed=math.floor(active.last-active.start)
        local total=enabled() and active.expected or active.base
        if elapsed~=active.elapsed or total~=active.total then
            active.elapsed,active.total=elapsed,total
            active.time=elapsed<total and "~"..clock(total-elapsed).." left" or clock(elapsed).." elapsed"
        end
        return active.name,active.time
    end
end
local function sample(trip)
    if not enabled() then trip.record=false end
    if not (trip.record or countdown()) or trip.character~=BazMapCharacter then return end
    local now=GetTime()
    if now-trip.last>3 or now<trip.last or now-trip.asked>trip.base*2.5+15 then return end
    trip.last=now
    local flying=visible(UnitOnTaxi("player"))
    if flying==true then
        if trip.landed then return end
        trip.start=trip.start or now
    elseif flying~=false then return
    elseif not trip.start then
        if now-trip.asked>10 then return end
    elseif not trip.landed then
        trip.landed=now
    else
        if trip.record and near(trip.arrival,true) then save(trip,trip.landed-trip.start) end
        return
    end
    return true
end
local function watch(trip)
    if active~=trip then return end
    local ok,again=pcall(sample,trip)
    if not ok or not again then active,flights.stamp=nil,nil;return end
    flights.stamp=trip.last
    C_Timer.After(.5,trip.poll)
end
local function observe(slot)
    local map=window
    window,active,flights.stamp=nil,nil,nil
    if not map or not (enabled() or countdown()) or not visible(slot) or not map.slots[slot] then return end
    local hops=visible(GetNumRoutes(slot))
    if type(hops)~="number" or hops<1 or hops>16 or hops%1~=0 then return end
    local origin=map.origin
    local legs={}
    local ids,seen,base,edge={origin},{[origin]=true},0
    for i=1,hops do
        local landing=slot
        if hops>1 then
            local src=visible(TaxiGetNodeSlot(slot,i,true))
            landing=visible(TaxiGetNodeSlot(slot,i,false))
            if map.slots[src]~=origin then return end
        end
        local dest=map.slots[landing]
        if not dest or seen[dest] then return end
        edge=nil
        for _,leg in ipairs(graph[origin] or {}) do
            if leg[2]==dest then edge=leg;break end
        end
        if not edge or i==1 and not near(edge,false) then return end
        legs[i]=edge
        ids[i+1],seen[dest],base,origin=dest,true,base+edge[4],dest
    end
    if origin~=map.slots[slot] then return end
    local now=GetTime()
    local trip={arrival=edge,base=base,asked=now,last=now,key=table.concat(ids,"/"),character=BazMapCharacter}
    trip.record=enabled()
    trip.expected=duration(trip.record and history(),trip.key,base,legs)
    for _,row in ipairs(flights.nodes) do
        if row[1]==origin then
            trip.name=flights:name(row):match("^[^,]+") or row[2]
            break
        end
    end
    trip.poll=function() watch(trip) end
    active=trip
    watch(trip)
end
function flights.openWindow(origin,slots)
    window,active,flights.stamp=nil,nil,nil
    if not (origin and (enabled() or countdown()) and GetTime and C_Timer and C_Timer.After and UnitOnTaxi
        and GetNumRoutes and hooksecurefunc and TakeTaxiNode) then return end
    if not installed then
        -- Observe the user's choice after the stock action. Never take a flight.
        installed=pcall(hooksecurefunc,"TakeTaxiNode",function(slot) pcall(observe,slot) end)
    end
    if installed then window={origin=origin,slots=slots} end
end
local lifecycle=CreateFrame("Frame")
lifecycle:RegisterEvent("PLAYER_LEAVING_WORLD")
lifecycle:RegisterEvent("PLAYER_LOGOUT")
lifecycle:SetScript("OnEvent",function() window,active,flights.stamp=nil,nil,nil end)

-- Traverse only the destinations visible to this faction and class. One
-- walk expands confirmed transfers, the second fills in missing options.
-- A stop can be a destination without being a usable connection.
local function explore(origin,points,known)
    local costs,prev,done={[origin]=0},{},{}
    while true do
        local node,cost
        for id,seconds in pairs(costs) do
            if not done[id] and (not cost or seconds<cost or seconds==cost and id<node) then
                node,cost=id,seconds
            end
        end
        if not node then return prev end
        done[node]=true
        if not known or node==origin or flights:state(node)=="Learned" then
            for _,edge in ipairs(graph[node] or {}) do
                local dest,nextCost=edge[2],cost+edge[4]
                if points[dest] and (not costs[dest] or nextCost<costs[dest]) then
                    prev[dest],costs[dest]=edge,nextCost
                end
            end
        end
    end
end
function flights:plans(origin,points)
    if not points[origin] then return {} end
    local known=explore(origin,points,true)
    local alternatives=explore(origin,points,false)
    local rides=enabled() and history()
    local plans={}
    for dest in pairs(alternatives) do
        local prev=known[dest] and known or alternatives
        local stops,legs={points[dest]},{}
        local seconds,fare=0,0
        local node=dest
        while node~=origin do
            local edge=prev[node]
            node=edge[1]
            table.insert(legs,1,edge)
            table.insert(stops,1,points[node])
            seconds,fare=seconds+edge[4],fare+edge[5]
        end
        local missing=0
        for _,p in ipairs(stops) do
            if self:state(p.flight)~="Learned" then missing=missing+1 end
        end
        local via=#legs-1
        local transfers=via==0 and "Direct" or via==1 and "1 stop" or via.." stops"
        local measured,legTimes
        if rides then
            local ids={}
            for i,p in ipairs(stops) do ids[i]=p.flight end
            seconds,measured,legTimes=duration(rides,table.concat(ids,"/"),seconds,legs)
        end
        local duration=measured and clock(seconds).." Flown" or "~"..clock(seconds)
        plans[dest]={stops=stops,legs=legs,seconds=seconds,fare=fare,missing=missing,
            label=points[origin].short.." to "..points[dest].short,
            measured=measured,legTimes=legTimes,
            duration=duration,summary=fmt("%s   %s   %s",duration,transfers,
                (fare>0 and "~" or "")..money(fare))}
    end
    return plans
end
local function key(s) return (s:lower():gsub("[%s%p]","")) end
function flights:routes(raw,book,stops,matches)
    local cmd,body=raw:lower():match("^(%S+)%s+(.+)$")
    if cmd~="fp" and cmd~="flight" and cmd~="fm" then return end
    local from,to=(body.." "):match("^(.-)%s+to%s+(.*)$")
    if not from then return end
    from=from:gsub("^from%s+","")
    to=to:gsub("%s+$","")
    local region,finish=book:regionFor(from),book:regionFor(to)
    local start,filter=key(from),key(to)
    local points,origin,score,ambiguous={}
    for _,p in ipairs(stops) do
        if p.flight then
            points[p.flight]=p
            local exact=key(p.short)==start or key(p.english)==start
            local rank=exact and 1 or region==p.r and 2 or (not region and p.index:find(start,1,true)) and 3
            if rank and (not score or rank<score) then
                origin,score,ambiguous=p,rank,false
            elseif rank and rank==score then ambiguous=true end
        end
    end
    if not origin then return "Check departure" end
    if ambiguous then return "Use a specific departure" end
    local plans=self:plans(origin.flight,points)
    local found=false
    for id,route in pairs(plans) do
        local p=points[id]
        local exact=key(p.short)==filter or key(p.english)==filter or finish==p.r
        if filter=="" or exact or (not finish and p.index:find(filter,1,true)) then
            matches[#matches+1]={name=p.short,note=route.duration,rank=exact and -3 or -2,
                plan=route,serial=id,distance=route.seconds}
            found=true
        end
    end
    return found and "From "..origin.short or "No matching flight",origin
end
function flights:itinerary(owner,plan)
    GameTooltip:SetOwner(owner,"ANCHOR_RIGHT")
    GameTooltip:SetText(plan.label)
    GameTooltip:AddLine(plan.summary,1,.82,0)
    for i,p in ipairs(plan.stops) do
        local state=self:state(p.flight)
        local legTime=plan.legTimes and plan.legTimes[i-1]
        local time=""
        if i>1 and not plan.measured then
            time=legTime and "  +"..clock(legTime).." flown" or "  +~"..clock(plan.legs[i-1][4])
        end
        local line=fmt("%d. %s  ·  %s%s",i,p.short,p.r.name,time)
        if state=="Learned" then GameTooltip:AddLine(line,.76,1,.76)
        else GameTooltip:AddLine(line.."  ("..state..")",1,.8,.5) end
    end
    if plan.measured then
        local source=({"Your last flight","Average of your last two flights","Median of your last three flights"})[plan.measured]
        GameTooltip:AddLine(source.." on this route.",.55,1,.58,true)
    elseif plan.legTimes then
        GameTooltip:AddLine("Estimate includes your timed direct flights.",.55,1,.58,true)
    end
    GameTooltip:AddLine("Check the actual route and fare with the flight master.",.78,.78,.78,true)
    GameTooltip:Show()
end

-- Project once for the lifetime of a preview. An Ironforge flight is
-- drawn over Dun Morogh even though its pin normally uses the city floor.
function flights:project(plan,actions)
    if plan.path then return end
    local data=plan.legs[1][3]==0 and app.atlas.east or app.atlas.west
    local path,icons={},{}
    local left,top,right,bottom=math.huge,math.huge,-math.huge,-math.huge
    local function vertex(n,w)
        local u,v=actions.localPoint(data,n,w)
        local t=actions.surface(data,u,v)
        left,top=math.min(left,u),math.min(top,t)
        right,bottom=math.max(right,u),math.max(bottom,t)
        path[#path+1]=u
        path[#path+1]=t
        return u,t
    end
    for i,p in ipairs(plan.stops) do
        local u,t=vertex(p.n,p.w)
        icons[i]={p=p,u=u,t=t}
        local edge=plan.legs[i]
        if edge then
            local samples=edge[6]
            for j=1,#samples,2 do vertex(samples[j],samples[j+1]) end
        end
    end
    plan.data,plan.path,plan.icons=data,path,icons
    plan.x,plan.y=(left+right)/2,(top+bottom)/2
    plan.width,plan.height=right-left,bottom-top
end
