-- Reference periods and event phases in seconds, from the published
-- Forever timetable in Azeroth Tripview 1.16.3. See TRANSPORT.md.
-- Track order can differ from the order of the static boarding markers.
local _,app=...
if not app.transportTracks then return end
local T={byCode={},routes={},wrap=4294967.296}
app.timetable=T
local function route(code,period,a,start,b,finish,c,third)
    local id=#T.routes+1
    local path=app.transportTracks[id]
    local first,last=path[1],path[#path]
    local p=last[2]
    local r={code=code,period=period,id=id,stops={}}
    local function dock(name,arrival,part,n,w,departure)
        local port={name=name,arrive=arrival,depart=departure or (arrival+60)%period,
            instance=part[1],n=n,w=w}
        r.stops[#r.stops+1]=port
    end
    dock(a,start,first,first[2][1],first[2][2],code=="feralas" and 30)
    if third then
        dock(b,finish,first,-1103,-555)
        b,finish=c,third
    end
    dock(b,finish,last,p[#p-1],p[#p],code=="mulgore" and 271.910)
    T.routes[id],T.byCode[code]=r,r
end
route("ratchet",350.82235,"Ratchet",66.858,"Booty Bay",233.731)
route("eagle",303.46620,"Grom'gol",38.559,"Orgrimmar",203.577)
route("theramore",329.31492,"Menethil Harbor",54.307,"Theramore",217.990)
route("tree",316.10283,"Rut'theran",42.033,"Auberdine",206.286)
route("princess",335.29720,"Grom'gol",53.877,"Undercity",233.155)
route("thunder",356.28720,"Orgrimmar",49.775,"Undercity",240.694)
route("feralas",317.04420,"Feathermoon",287.040,"Forgotten Coast",90.108)
route("bravery",486.20714,"Menethil Harbor",43.526,"Southshore",245.665,"Auberdine",390.266)
route("river",271.03630,"Steamwheedle",37.910,"Powderfuse",174.382)
route("dalaran",358.81310,"Dalaran",85.155,"High Order Dock",252.768)
route("mulgore",346.75970,"Skywatcher Plateau",78.518,"Windshapers Dock",241.910)
route("sw",246.63489,"Auberdine",34.394,"Stormwind Harbor",161.662)

-- Static boarding points start at a different port on three routes.
local stopOrder={[1]={2,1},[8]={3,1,2},[12]={2,1}}
function T.stopIndex(id,index)
    return stopOrder[id] and stopOrder[id][index] or index
end
local function duration(seconds)
    local s=math.ceil(seconds)
    return string.format("%d:%02d",math.floor(s/60),s%60)
end
-- Use timetable order here. Some boarding markers start at another port.
function T.departure(r,i,now)
    local dock=r.stops[i]
    local dest=r.stops[i%#r.stops+1]
    local phase=T.phase(r,now)
    local untilLeave=(dock.depart-phase)%r.period
    local wait=(dock.depart-dock.arrive)%r.period
    local ride=(dest.arrive-dock.depart)%r.period
    return dest,untilLeave,untilLeave-wait,ride
end
T.duration=duration
function T.boarding(id,index,now)
    local r=T.routes[id]
    if not r or not now or not index then return end
    local _,leave,arrive,ride=T.departure(r,T.stopIndex(id,index),now)
    local arrival=arrive<=0 and "Est. docked" or ("Arrives in ~"..duration(arrive))
    return arrival.."  ·  Departs in ~"..duration(leave),duration(ride)
end

local shortNames={
    ["Stormwind Harbor"]="Stormwind",["Menethil Harbor"]="Menethil",
    ["Skywatcher Plateau"]="Skywatcher",["Powderfuse Port"]="Powderfuse",
    ["High Order Dock"]="High Order",["Windshapers Dock"]="Windshapers",
}
-- Cache the final string on each symbol. Reformat only when the displayed
-- second, stop, mode or available space changes.
function T.caption(v,r,i,waiting,seconds,size,preview)
    local left=math.ceil(seconds)
    local compact=size<55
    local wide=preview or not compact or r.id==12
    if left~=v.seconds or waiting~=v.waiting or i~=v.stop or wide~=v.wide or preview~=v.demo or compact~=v.compact then
        v.compact=compact
        v.seconds,v.waiting,v.stop,v.wide,v.demo=left,waiting,i,wide,preview
        local dest=r.stops[i%#r.stops+1].name
        local port=waiting and wide and r.stops[i].name or dest
        local name=shortNames[port] or port
        local action=wide and (waiting and "Departing " or "Arriving in ") or "To "
        local prefix=preview and "Preview  " or not compact and "Est.  " or ""
        if waiting and not preview then
            prefix=wide and ("To "..(shortNames[dest] or dest)..(compact and "  " or "  ~")) or "Leaves "
        end
        v.caption=action..name
        v.countdown=string.format("%s%d:%02d",prefix,math.floor(left/60),left%60)
    end
    return v.caption,v.countdown
end

-- Resolve the fractional second at a server tick boundary. Re-anchor
-- after loading screens or clock jumps. Never substitute local wall time.
local epoch,last,stamp,targetEpoch
function T.now()
    local s=GetServerTime and GetServerTime()
    if type(s)~="number" or s<=0 then return end
    local t=GetTime and GetTime()
    if not t then return s end
    if not stamp or t<stamp or t-stamp>2 or math.abs(s-epoch-t)>1.2 then
        epoch,targetEpoch=s+.5-t,nil
    else
        if not targetEpoch and s==last+1 and t-stamp<.15 then
            targetEpoch=s-(stamp+t)/2
        end
        -- Correct the initial half-second guess gradually. A sudden clock
        -- step here can move an approaching bow backwards several yards.
        if targetEpoch and targetEpoch~=epoch then
            local limit=(t-stamp)*.12
            epoch=epoch+math.max(-limit,math.min(limit,targetEpoch-epoch))
        end
    end
    last,stamp=s,t
    return epoch+t
end
function T.phase(r,now)
    local offset=T.correction and T.correction(r,now) or 0
    return (now%T.wrap-offset)%r.period
end
-- Returns the last berth, whether still docked, time into the current
-- activity and its total duration. Dwell can straddle phase zero.
function T.state(r,phase)
    local i,age=1,r.period
    for k,p in ipairs(r.stops) do
        local dt=(phase-p.arrive)%r.period
        if dt<age then i,age=k,dt end
    end
    local dock=r.stops[i]
    local wait=(dock.depart-dock.arrive)%r.period
    if age<wait then return i,true,age,wait end
    local dest=r.stops[i%#r.stops+1]
    return i,false,age-wait,(dest.arrive-dock.depart)%r.period
end
