-- Local, manual observations. Reading an estimate never creates a sample.
local _,app=...
local T=app.timetable
if not T then return end
local abs,fmt=math.abs,string.format
local events={arrive="arrival",depart="departure"}
local function say(s,...) print("BazMap • "..fmt(s,...)) end
local function realm()
    return GetRealmName and GetRealmName()
end
local function records(write)
    local key=realm()
    if not key or key=="" then return end
    if write then
        BazMapCharacter=BazMapCharacter or {}
        BazMapCharacter.transport=BazMapCharacter.transport or {}
        BazMapCharacter.transport[key]=BazMapCharacter.transport[key] or {}
    end
    local db=BazMapCharacter and BazMapCharacter.transport
    return db and db[key]
end
local function valid(e,r)
    return type(e)=="table" and e.route==r.code and r.stops[e.pier] and
        events[e.event] and type(e.at)=="number" and e.at>0 and e.at<1e11 and
        (e.source==nil or e.source=="manual")
end
local function signed(r,seconds)
    return (seconds+r.period/2)%r.period-r.period/2
end
local function errorAt(r,pier,event,t)
    return signed(r,t%T.wrap-r.stops[pier][event])
end

-- Only use earlier entries in a replay. Never fit the event being scored.
local function adjustment(r,now,log,limit)
    if not log or limit==0 then return 0,0,0 end
    local samples={}
    for i=limit,1,-1 do
        local e=log[i]
        if valid(e,r) and e.at<=now and now-e.at<=21600 and
            math.floor(e.at/T.wrap)==math.floor(now/T.wrap) then
            samples[#samples+1]=errorAt(r,e.pier,e.event,e.at)
            if #samples==7 then break end
        end
    end
    local n=#samples
    if n<2 then return 0,0,n end
    table.sort(samples)
    -- Duplicate on a second cycle so a cluster can straddle +/- half a period.
    for i=1,n do samples[n+i]=samples[i]+r.period end
    local best,start,span=0,1,math.huge
    for i=1,n do
        local j=i
        while j+1<i+n and samples[j+1]-samples[i]<=5 do j=j+1 end
        local width=samples[j]-samples[i]
        if j-i+1>best or (j-i+1==best and width<span) then
            best,start,span=j-i+1,i,width
        end
    end
    if best<=n/2 or best<2 then return 0,0,n end
    local middle=start+(best-1)/2
    local delta=(samples[math.floor(middle)]+samples[math.ceil(middle)])/2
    return signed(r,delta),best,n
end
local cache={}
function T.correction(r,now)
    local second=math.floor(now)
    local log=records()
    if r.second==second and r.cache==cache and r.log==log then return r.delta end
    r.delta,r.count,r.recent=adjustment(r,now,log,log and #log or 0)
    r.cache,r.second,r.log=cache,second,log
    return r.delta
end
function T.basis(r)
    if r.count>0 then
        return fmt("Adjusted from %d of %d recent observations",r.count,r.recent)
    elseif r.recent==1 then
        return "Reference schedule • one recent observation"
    elseif r.recent>1 then
        return "Reference schedule • observations disagree"
    end
    return "Reference schedule"
end
local function nearest(player,only)
    local best,second,route,pier=math.huge,math.huge
    for _,r in ipairs(T.routes) do
        if not only or only==r then
            for k,p in ipairs(r.stops) do
                if p.instance==player.instance and player.n and player.w then
                    local d=math.sqrt((p.n-player.n)^2+(p.w-player.w)^2)
                    if d<best then
                        second,best,route,pier=best,d,r,k
                    elseif d<second then second=d end
                end
            end
        end
    end
    if best<=90 and second-best>=20 then return route,pier end
end
local function measure(summary,key,at,previous,expected,from,consecutive,period)
    if not previous or at<=previous or math.floor(previous/T.wrap)~=math.floor(at/T.wrap) then return end
    local elapsed=at-previous
    if abs(elapsed-expected)>math.min(30,.4*expected) then
        -- A different berth delay can be real. Surface consecutive pairs for
        -- review separately from the averages. Skip gaps and missed cycles.
        if consecutive and elapsed>=12 and elapsed<period/2 then
            local list=summary.review
            list[#list+1]={pier=from,kind=key:sub(1,4),elapsed=elapsed,expected=expected}
        end
        return
    end
    local s=summary[key] or {n=0,total=0}
    s.n,s.total=s.n+1,s.total+at-previous
    summary[key]=s
end
function T.stats(r)
    local s,last={n=0,review={}},{}
    for _,e in ipairs(records() or {}) do
        if valid(e,r) then
            local k=e.pier
            local key=e.event..k
            local p=r.stops[k]
            local prior=s.last
            s.n,s.last=s.n+1,e
            if e.event=="arrive" then
                local from=(k-2)%#r.stops+1
                measure(s,"ride"..from,e.at,last["depart"..from],(p.arrive-r.stops[from].depart)%r.period,
                    from,prior and prior.event=="depart" and prior.pier==from,r.period)
            else
                measure(s,"wait"..k,e.at,last["arrive"..k],(p.depart-p.arrive)%r.period,
                    k,prior and prior.event=="arrive" and prior.pier==k,r.period)
            end
            measure(s,"cycle",e.at,last[key],r.period)
            last[key]=e.at
        end
    end
    return s
end
local function average(s)
    return s and fmt("%.1fs (%d)",s.total/s.n,s.n) or "—"
end
local function report(r,now)
    local s=T.stats(r)
    local i,moored,t,duration=T.state(r,T.phase(r,now))
    say("%s estimated • %s %s in %ds",r.code,moored and "leaves" or "arrives at",
        r.stops[moored and i or i%#r.stops+1].name,math.ceil(duration-t))
    say("%d observations • cycle %s • adjustment %+.1fs",s.n,average(s.cycle),r.delta)
    say("%s",T.basis(r))
    for k,p in ipairs(r.stops) do
        say("%d %s • docked %s • ride to %s %s",k,p.name,average(s["wait"..k]),
            r.stops[k%#r.stops+1].name,average(s["ride"..k]))
    end
    if #s.review>0 then
        say("Outside expected range • %d excluded from averages",#s.review)
        for i=math.max(1,#s.review-2),#s.review do
            local row=s.review[i]
            local label=row.kind=="wait" and "Docked at" or "Ride from"
            say("%s %s • recorded %.1fs • expected %.1fs",label,r.stops[row.pier].name,row.elapsed,row.expected)
        end
    end
    if s.last then
        local e=s.last
        local err=type(e.error)=="number" and fmt(" • prediction error %+.1fs",e.error) or ""
        say("Last recorded %s at %s • server %d%s",events[e.event],r.stops[e.pier].name,e.at,err)
    end
end
-- Score the schedule that could have been predicted from the retained
-- history at each observation. Reading this report never changes the clock,
-- calibration cache or raw log. Both errors use exactly the same events.
function T.replay(r,pier)
    local log=records() or {}
    local result={rows={},n=0,adjusted=0,reference=0,corrected=0,worst=0}
    for index,e in ipairs(log) do
        if valid(e,r) and (not pier or e.pier==pier) then
            local delta,count=adjustment(r,e.at,log,index-1)
            local raw=errorAt(r,e.pier,e.event,e.at)
            local err=signed(r,raw-delta)
            result.n=result.n+1
            if count>0 then
                result.adjusted=result.adjusted+1
                result.reference=result.reference+abs(raw)
                result.corrected=result.corrected+abs(err)
                result.worst=math.max(result.worst,abs(err))
            end
            result.rows[result.n]={pier=e.pier,event=e.event,at=e.at,raw=raw,error=err,count=count}
        end
    end
    return result
end
local function replayReport(r,pier)
    local s=T.replay(r,pier)
    local name=pier and r.stops[pier].name or r.code
    if s.n==0 then
        say("No recorded observations for %s on this realm. Use /bazmap ship arrive or depart.",name)
        return
    end
    say("Replay • %s • %d events • positive means late",name,s.n)
    for i=math.max(1,s.n-4),s.n do
        local row=s.rows[i]
        local basis=row.count==0 and "reference" or fmt("%d prior matches",row.count)
        local stamp=date and date("%b %d %H:%M:%S",row.at) or tostring(row.at)
        say("%s • %s at %s • %+.1fs (%s)",stamp,events[row.event],r.stops[row.pier].name,row.error,basis)
    end
    local n=s.adjusted
    if n>0 then
        say("Mean absolute error across %d adjusted %s • reference %.1fs • adjusted %.1fs • worst adjusted %.1fs",
            n,n==1 and "event" or "events",s.reference/n,s.corrected/n,s.worst)
    else
        say("No later event yet to test an adjustment. Record two consistent events, then the next arrival or departure.")
    end
end
local function offsetReport(code,num,player,refresh)
    local only=T.byCode[code]
    if num~="" or (code~="" and not only) then
        say("Use /bazmap ship offset with an optional route code, e.g. sw or mulgore.")
        return
    end
    refresh()
    if player.data~=app.atlas.west and player.data~=app.atlas.east and player.data~=app.atlas.isle then
        say("Player position unavailable on this chart.")
        return
    end
    local now=T.now()
    if not now then say("Server time unavailable.");return end
    local layers,project=app.OffsetLayers(player.data)
    local best,second=math.huge,math.huge
    local match,along,across,port,moored
    for _,r in ipairs(T.routes) do
        if not only or only==r then
            local distance,fwd,right,name,waiting=T.vesselOffset(r,now,player,layers,project)
            if distance and distance<best then
                best,second=distance,best
                match,along,across,port,moored=r,fwd,right,name,waiting
            elseif distance and distance<second then second=distance end
        end
    end
    if only and not match then
        say("No local estimate for %s. Check again outside the loading crossing.",only.code)
    elseif not only and (best>150 or second-best<20) then
        say("No clear nearby vessel estimate. Try /bazmap ship offset sw or see /bazmap ship routes.")
    else
        local direction={}
        if abs(along)>=.05 then
            direction[#direction+1]=fmt("%.1f yd %s",abs(along),along>0 and "ahead" or "behind")
        end
        if abs(across)>=.05 then
            direction[#direction+1]=fmt("%.1f yd %s",abs(across),across>0 and "right" or "left")
        end
        say("%s estimate %s %s • %.1f yd from center%s",
            match.code,moored and "at" or "to",port,best,#direction>0 and " • "..table.concat(direction,", ") or "")
    end
end
-- A harbor can have several piers. List them together without relaxing
-- the more conservative location checks for recording an observation.
local portAliases={sw="stormwind",bb="bootybay",uc="undercity",og="orgrimmar",
    menithil="menethil",theremore="theramore",mulgore="skywatcher",ruttheranvillage="ruttheran",
    steamwheedleport="steamwheedle",feathermoonstronghold="feathermoon",stormwindcity="stormwind"}
local function departures(query,player,refresh)
    local port
    if query=="" then
        refresh()
        local best=350^2
        if player.n and player.w then
            for _,r in ipairs(T.routes) do
                for _,p in ipairs(r.stops) do
                    if player.instance==p.instance then
                        local d=(player.n-p.n)^2+(player.w-p.w)^2
                        if d<=best then best,port=d,p.name end
                    end
                end
            end
        end
        if not port then
            say("No nearby port found. Try /bazmap ship next Menethil.")
            return
        end
    else
        local key=query:gsub("[%s%p]","")
        if key=="valanaar" or key=="valanaarharbor" or key=="zephras" or key=="zephrasisle" then
            local side=UnitFactionGroup and UnitFactionGroup("player")
            if side=="Alliance" then key="highorder"
            elseif side=="Horde" then key="windshapers"
            else say("Specify High Order Dock or Windshapers Dock.");return end
        end
        key=portAliases[key] or key
        if #key>=3 then
            for _,r in ipairs(T.routes) do
                for _,p in ipairs(r.stops) do
                    if p.name:lower():gsub("[%s%p]",""):sub(1,#key)==key then
                        if port and port~=p.name then say("Specify more of the port name.");return end
                        port=p.name
                    end
                end
            end
        end
        if not port then say("Unknown port. Use /bazmap ship routes for names.");return end
    end
    local now=T.now()
    if not now then say("Server time unavailable.");return end
    local rows={}
    for _,r in ipairs(T.routes) do
        for i,p in ipairs(r.stops) do
            if p.name==port then
                local dest,leave,arrive,ride=T.departure(r,i,now)
                rows[#rows+1]={dest=dest.name,leave=leave,arrive=arrive,ride=ride,route=r}
            end
        end
    end
    table.sort(rows,function(a,b)
        if a.leave==b.leave then return a.dest<b.dest end
        return a.leave<b.leave
    end)
    say("%s • estimated departures",port)
    for _,row in ipairs(rows) do
        local status=row.arrive<=0 and "docked" or ("docks in "..T.duration(row.arrive))
        local r=row.route
        say("%s • %s • leaves in %s • ride %s (%s%s)",row.dest,status,T.duration(row.leave),
            T.duration(row.ride),r.code,r.count and r.count>0 and ", adjusted" or "")
    end
end
function T.command(mode,player,refresh)
    local query=mode:match("^next%s+(.+)$")
    if mode=="next" or query then departures(query or "",player,refresh);return true end
    local action,code,num=mode:match("^(%a+)%s*(%a*)%s*(%d*)$")
    if action=="offset" then offsetReport(code,num,player,refresh);return true end
    if action=="routes" then
        for _,r in ipairs(T.routes) do
            local names={}
            for k,p in ipairs(r.stops) do names[k]=k.." "..p.name end
            say("%s • %s",r.code,table.concat(names," to "))
        end
        return true
    end
    if action=="undo" and code=="" and num=="" then
        local log=records()
        local e=log and table.remove(log)
        cache={}
        local r=type(e)=="table" and T.byCode[e.route]
        if r and valid(e,r) then say("Removed %s %s at %s.",e.route,events[e.event],r.stops[e.pier].name)
        elseif e then say("Removed an unrecognized entry.")
        else say("No observations on this realm.") end
        return true
    end
    if not events[action] and action~="times" and action~="replay" then return false end
    local r,k=T.byCode[code],tonumber(num)
    if (code~="" and not r) or (k and (not r or not r.stops[k])) then
        say("Unknown stop. Use /bazmap ship routes.");return true
    end
    if action=="replay" then replayReport(r or T.byCode.sw,k);return true end
    local now=GetServerTime and GetServerTime()
    if type(now)~="number" or now<=0 then say("Server time unavailable.");return true end
    if action=="times" then report(r or T.byCode.sw,now);return true end
    if not k then
        refresh()
        r,k=nearest(player,r)
        if not r then
            say("No clear nearby pier. Use /bazmap ship routes, then specify a route and stop.")
            return true
        end
    end
    local log=records(true)
    if not log then say("Realm unavailable. Nothing recorded.");return true end
    for i=#log,1,-1 do
        local e=log[i]
        if valid(e,r) and e.pier==k and abs(now-e.at)<(action==e.event and r.period*.6 or 12) then
            say("Too soon for another observation. Use /bazmap ship undo to correct the last one.")
            return true
        end
    end
    local delta=signed(r,errorAt(r,k,action,now)-T.correction(r,now))
    log[#log+1]={route=r.code,pier=k,event=action,at=now,source="manual",error=delta}
    if #log>256 then table.remove(log,1) end
    cache={}
    say("Recorded %s at %s • %s • prediction error %+.1fs",events[action],r.stops[k].name,r.code,delta)
    return true
end
