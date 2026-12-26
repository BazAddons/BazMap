-- Lua 5.1, using the development kit's tools/mock.lua and the real split
-- interface and SD pack. Pass the kit root, UI folder and SD folder as ... .
local root,ui,sd,hd=...
dofile(root.."/tools/mock.lua")
local app={}
local function load(folder,file,addon,private)
    assert(loadfile(folder.."/"..file))(addon,private)
end
local data={}
load(sd,"Map.lua","BazMapSD",data)
load(sd,"Register.lua","BazMapSD",data)
if hd then load(hd,"Coverage.lua","BazMapHD",{}) end
local events,probe,queries,draws=nil,nil,0,0
local make=CreateFrame
local rows={}
local function row(id,x,y,map) return {questID=id,x=x,y=y,map=map or 1429,title="Quest "..id} end
zone,px,py,facing=1429,.425,.651,1
BazMapDB={fullscreen=true}
local byID={}
local function set(...)
    rows={...}
    byID={}
    for _,q in ipairs(rows) do byID[q.questID]=q end
end
local scans=0
C_QuestLog={
    GetNumQuestLogEntries=function() scans=scans+1;return #rows end,
    GetInfo=function(i) return rows[i] end,
    GetNextWaypoint=function(id) local r=byID[id];return r.map,r.x,r.y end,
    GetQuestsOnMap=function() return {} end,
    GetQuestObjectives=function(id)
        local q=byID[id]
        return {{finished=q.finished or false,numFulfilled=q.done or 0,numRequired=5}}
    end,
    IsComplete=function(id) return byID[id].complete end,
}
function GetQuestPOIBlobCount(id) return 1 end
function CreateFrame(kind,...)
    local f=make(kind,...)
    if kind=="Frame" then
        local register=f.RegisterEvent
        function f:RegisterEvent(event)
            if event=="QUEST_POI_UPDATE" then events=self end
            register(self,event)
        end
    elseif kind=="QuestPOIFrame" then
        probe=f
        function f:SetMapID(id) self.map=id end
        function f:SetFillAlpha(n) self.fill=n end
        function f:SetBorderAlpha(n) self.border=n end
        function f:EnableMouse(v) self.mouse=v end
        function f:DrawBlob(id)
            assert(self:IsVisible() and self.fill==0 and self.border==0 and self.mouse==false,"native sampler exposed or hidden")
            self.id=id
            draws=draws+1
        end
        function f:UpdateMouseOverTooltip(x,y)
            queries=queries+1
            local q=byID[self.id]
            assert(q and self.map==q.map and self:IsVisible(),"obsolete or hidden sampler")
            if q.fail then return restricted() end
            local d=q.finished and .027 or .018
            if (x-q.x)^2+(y-q.y)^2 < d^2 then return self.id end
        end
    end
    return f
end
local layers,paints,layer={},0
load(ui,"Libs/BazSettings.lua","BazMap",app)
setupTestWindows(app)
local run=false
for file in io.lines(ui.."/BazMap.toc") do
    file=file:match("^%s*(.-)%s*$")
    if file=="Maps.lua" then run=true end
    if run and file:match("%.lua$") then
        load(ui,file,"BazMap",app)
        if file=="QuestMap.lua" then
            local new=app.NewQuestMap
            function app.NewQuestMap(...) layer=new(...);return layer end
        end
    end
    if file=="Viewer.lua" then break end
end
local band=app.placeAreaBand
function app.placeAreaBand(t,parent,b,span,left,top)
    if parent==view and t.owner~=view then
        layers[t.owner]=true
        paints=paints+1
    end
    return band(t,parent,b,span,left,top)
end
function view:GetAlpha() return rawget(self,"drawAlpha") or 1 end
local function visible()
    local n=0
    if view:GetAlpha()>0 then
        for f in pairs(layers) do
            if f:IsVisible() then
                assert(f:GetFrameLevel()<layer.pool[1].frame:GetFrameLevel(),"area above quest pin")
                n=n+1
            end
        end
    end
    return n
end
local function event(name,...) events.scripts.OnEvent(events,name,...) end
local function tick(n,allow)
    for i=1,n do
        if events.scripts.OnUpdate then events.scripts.OnUpdate(events,.016) end
        if win:IsShown() then win.scripts.OnUpdate(win,.016) end
        if allow then assert(allow[visible()],"partial generation: "..visible().." layers on frame "..i) end
    end
end
local function toggle() keyButton.scripts.OnClick(keyButton,"LeftButton") end
local function idle()
    assert(not events.scripts.OnUpdate and (not probe or not probe:IsShown()),"work continued after settling")
end
local a,b,c=row(101,.405,.65),row(102,.437,.66),row(103,.45,.61)
set(a,b,c)
-- Nothing should be visible before M. Validate all three overlays *in*
-- the opening callback, with no sampling or geometry redraw on reopen.
event("PLAYER_ENTERING_WORLD")
for i=1,12 do event("QUEST_LOG_UPDATE") end
tick(120)
assert(not win:IsShown() and scans==1 and draws==3 and paints==0,"closed-map preparation")
idle()
local prepared=queries
toggle()
assert(view.full and view:GetAlpha()==1 and visible()==3 and queries==prepared,"first visible frame")
local placed=paints
assert(placed>0)
tick(20)
for i=1,3 do
    toggle();tick(4);toggle()
    assert(visible()==3 and queries==prepared and paints==placed,"rebuilt identical camera")
end
a.done=1
event("QUEST_LOG_UPDATE")
event("QUEST_POI_UPDATE")
tick(18)
assert(queries==prepared and paints==placed and visible()==3,"progress alone retraced a shape")
print("Warm fullscreen open, reopens and stable log updates passed.",prepared,"pre-open queries")
-- Zoom and drag exercise the actual transforms. Reprojection must not
-- query native coordinates, and the camera must never replay old offsets.
local x=layer.pool[1].dx
view.scripts.OnMouseWheel(view,1)
tick(65)
assert(visible()==3 and paints>placed and queries==prepared and layer.pool[1].dx~=x)
x=layer.pool[1].dx
mx,my=920,500
view.scripts.OnMouseDown(view,"LeftButton")
mx=mx+32
tick(2)
view.scripts.OnMouseUp(view,"LeftButton")
assert(math.abs(layer.pool[1].dx-x-32)<.01 and visible()==3 and queries==prepared,"pan")
-- Keep only still-valid areas while two replacements are being built.
a.finished,b.finished=true,true
event("QUEST_LOG_UPDATE")
tick(12,{[1]=true,[3]=true})
assert(visible()==1,"old stage remained visible")
tick(55,{[1]=true,[3]=true})
assert(visible()==3 and draws==5)
local stable=queries
c.complete=true
event("QUEST_TURNED_IN",103)
tick(20)
assert(visible()==2 and queries==stable,"completed area was kept")
print("Zoom, pan, replacement, completion and retained areas passed.")
-- Hide as a trace starts. Workers must finish offscreen, discard a
-- removed quest, coalesce zone changes and leave no driver running.
local d,e=row(104,.41,.68),row(105,.43,.61)
set(a,b,c,d,e)
event("QUEST_ACCEPTED",104)
tick(12)
toggle()
assert(not win:IsShown())
tick(2)
set(a,b,c,e)
event("QUEST_REMOVED",104)
tick(80)
idle()
assert(not win:IsShown())
local last=queries
toggle()
assert(visible()==3 and queries==last and layer.count==4,"interrupted open")
toggle()
local west=row(111,.46,.69,1411)
set(a,b,c,e,west)
zone,px,py=1411,.46,.68
event("ZONE_CHANGED_NEW_AREA")
tick(80)
idle()
last=queries
toggle()
assert(view:GetAlpha()==1 and visible()==1 and layer.count==1 and layer.pool[1].q.id==111 and queries==last)
SlashCmdList.BAZMAP("world")
assert(visible()==0 and view:GetAlpha()==1)
SlashCmdList.BAZMAP("me")
assert(visible()==1 and queries==last)
toggle()
print("Close during trace, quest removal and zone/overview changes passed.")
-- An immediate open cancels queued preloading. Force the cold path to
-- need longer than the reveal budget, including an unavailable hit region.
local v,w,u=row(112,.45,.68,1411),row(113,.47,.67,1411),row(114,.45,.66,1411)
u.fail=true
set(v,w,u)
event("QUEST_LOG_UPDATE")
local clock=0
function debugprofilestop() clock=clock+2;return clock end
toggle()
assert(not events.scripts.OnUpdate and visible()==0)
tick(6,{[0]=true})
assert(view:GetAlpha()==1,"map waited on the cold queue")
tick(120,{[0]=true,[2]=true})
assert(visible()==2 and layer.count==3)
idle()
debugprofilestop=nil
-- Removing a quest between cold frames must never resurrect it. A quick
-- close also restores the exact pre-open opacity.
toggle()
view:SetAlpha(.72)
v.finished=true
event("QUEST_LOG_UPDATE")
toggle()
tick(1)
toggle()
assert(view:GetAlpha()==.72)
set()
event("QUEST_LOG_UPDATE")
tick(60)
idle()
toggle()
assert(view:GetAlpha()==.72 and visible()==0 and layer.count==0)
toggle()
print("Cold timeout, single commit, unavailable geometry and empty reopen passed.")
-- Closed-map work is temporary, disabled with the marker setting, and
-- cannot be starved by ordinary inventory/quest progress events.
view:SetAlpha(1)
local settingsOn=false
app.host={Get=function(_,key) if key=="questMarkers" then return settingsOn end end}
set(v,w)
local before=queries
event("QUEST_LOG_UPDATE")
tick(35)
idle()
assert(queries==before)
app.host=nil
event("QUEST_LOG_UPDATE")
for i=1,40 do tick(1);event("QUEST_LOG_UPDATE") end
tick(20)
idle()
assert(queries>before)
before=queries
toggle()
assert(visible()==2 and queries==before)
event("QUEST_REMOVED",112)
event("QUEST_ACCEPTED",112)
tick(1)
assert(visible()==1,"reaccepted quest used a stale area")
tick(30)
assert(visible()==2 and queries>before)
toggle()
-- Native failure for one ID cannot take down the whole generation.
local draw=probe.DrawBlob
function probe:DrawBlob(id,...)
    if id==120 then error("no data for this ID") end
    return draw(self,id,...)
end
set(row(120,.45,.68,1411),row(121,.47,.68,1411))
event("QUEST_LOG_UPDATE")
tick(60)
idle()
toggle()
assert(visible()==1 and layer.count==2 and view:GetAlpha()==1)
probe.DrawBlob=draw
event("QUEST_DATA_LOAD_RESULT",120,true)
tick(40)
assert(visible()==2 and view:GetAlpha()==1)
toggle()
idle()
print("Disabled option, event bursts, same-ID acceptance, failed draw and data retry passed.")
-- Simultaneous first open and data arrival: no background tick first.
-- The first three ordinary contours should land with the base canvas.
set(row(130,.45,.67,1411),row(131,.47,.68,1411),row(132,.48,.69,1411))
event("QUEST_LOG_UPDATE")
toggle()
local first
for i=1,6 do
    tick(1)
    if view:GetAlpha()>0 and not first then first=i;assert(visible()==3,"canvas shown before three cold layers") end
end
assert(first and first<=5,"ordinary cold reveal exceeded budget")
toggle()
idle()
print("Cold first frame matches all three layers on tick",first)

-- Use BazMap's real settings host and the registered Layers page.
load(ui,"Libs/BazLauncher.lua","BazMap",app)
load(ui,"Libs/BazHost.lua","BazMap",app)
C_Timer={After=function(_,callback) callback() end}
local function init()
    local host=app.BazHost:Create({title="BazMap",db="BazMapDB",slash={"/bazmap"}})
    app.windowHost=host
    local register=host.RegisterOptionsTable
    local layersPage
    function host:RegisterOptionsTable(name,fn)
        if name=="BazMap-Layers" then layersPage=fn end
        return register(self,name,fn)
    end
    load(ui,"Options.lua","BazMap",app)
    host:Initialize()
    return layersPage().args
end
BazMapDB.launcherMode="off"
local mapInfo=C_Map.GetMapInfo
function C_Map.GetMapInfo(id)
    local info=mapInfo(id)
    if id==1429 or id==1436 then info.parentMapID=1415 end
    return info
end
local opts=init()
local scope=assert(opts.questAreaScope)
assert(scope.get()=="all" and scope.type=="select" and scope.name=="Blue quest areas")
assert(scope.values.all=="All Zones" and scope.values.current=="Current Zone Only" and scope.sorting[1]=="all")
assert(opts.questMarkers.order+1==scope.order and not scope.disabled())
assert(#app.host:UserGuideProblems("BazMap")==0,"unresolved guide link")
zone,px,py=1429,.17,.75
local away=row(201,.68,.06,1436)
local here=row(202,px,py)
set(away,here)
local function pin(id)
    for i=1,layer.count do
        if layer.pool[i].q.id==id then return layer.pool[i] end
    end
    error("missing quest pin "..id)
end
local function areaAt(id)
    local m=pin(id)
    layer:hoverArea()
    GameTooltip:Hide()
    layer:hoverArea(m.dx,m.dy)
    local found=GameTooltip:IsShown() and GameTooltip.text==byID[id].title
    layer:hoverArea()
    return found
end
local calls=0
local camera=layer.camera
function layer:camera(...)
    calls=calls+1
    return camera(self,...)
end
event("PLAYER_ENTERING_WORLD")
tick(60)
toggle()
tick(70)
assert(layer.count==2 and visible()==2 and areaAt(201) and areaAt(202))
local n,queries0,paints0,scans0=calls,queries,paints,scans
layer:hoverArea(pin(201).dx,pin(201).dy)
assert(GameTooltip:IsShown())
scope.set(nil,"current")
assert(not GameTooltip:IsShown() and visible()==1 and not areaAt(201) and areaAt(202),"stale foreign area")
assert(BazMapDB.questAreaScope=="current" and layer.count==2)
scope.set(nil,"all")
assert(visible()==2 and areaAt(201) and areaAt(202))
scope.set(nil,"current")
assert(calls==n and queries==queries0 and paints==paints0 and scans==scans0,"scope rebuilt the map")
-- Drag the neighboring zone under the center of the viewport.
local shift=pin(201).dx
mx,my=880,430
view.scripts.OnMouseDown(view,"LeftButton")
mx=mx-shift
tick(4)
view.scripts.OnMouseUp(view,"LeftButton")
assert(math.abs(pin(201).dx)<.1 and areaAt(202) and not areaAt(201) and queries==queries0,"pan changed zone")
local gps={questID=nil}
local routed=0
BazGPS={GetModule=function() return gps end,IsReady=function() return true end,
    TrackQuest=function(_,id) gps.questID=id;routed=routed+1 end,
    ClearNavigation=function() gps.questID=nil end}
local function click(id)
    local marker=pin(id)
    mx,my=(UIParent:GetWidth()-12)/2+marker.dx,view:GetTop()/2-marker.dy
    view.scripts.OnMouseDown(view,"LeftButton")
    view.scripts.OnMouseUp(view,"LeftButton")
end
click(201)
tick(10)
assert(gps.questID==201 and routed==1 and not areaAt(201) and areaAt(202),"remote pin routing")
print("Layers choice, immediate area-only refresh, pan and remote routing passed.")
-- The camera stays panned while the player crosses the physical border.
n,paints0=calls,paints
zone,px,py=1436,away.x,away.y
event("ZONE_CHANGED_NEW_AREA")
assert(visible()==1 and areaAt(201) and not areaAt(202) and calls==n,"zone event lagged the player")
tick(18)
assert(layer.zone==1436 and queries==queries0 and layer.count==2 and calls==n,"zone change rebuilt the same camera")
assert(gps.questID==201 and routed==1)
scope.set(nil,"all")
assert(visible()==2 and areaAt(202))
scope.set(nil,"current")
assert(visible()==1 and areaAt(201))
-- Unavailable or restricted map IDs suppress only blue areas. Recover with
-- the next valid sample even if the player didn't move or get a new event.
zone=restricted()
event("ZONE_CHANGED_INDOORS")
assert(visible()==0 and layer.count==2 and gps.questID==201)
zone=1436
tick(16)
assert(visible()==1 and areaAt(201))
zone,px,py=1429,here.x,here.y
tick(12)
assert(layer.zone==1429 and visible()==1 and areaAt(202),"missed border event")
assert(queries==queries0 and gps.questID==201 and routed==1)
click(201)
assert(not gps.questID)
toggle()
idle()
-- Reinitialize the real host from a copy of the fake account table. The
-- fixture never opens game SavedVariables files.
BazMapDB.unrelated="keep"
BazMapDB=app.host.Copy(BazMapDB)
opts=init()
scope=opts.questAreaScope
assert(scope.get()=="current" and BazMapDB.unrelated=="keep" and BazMapDB.fullscreen)
toggle()
assert(visible()==1 and layer.count==2 and areaAt(202) and queries==queries0)
opts.questMarkers.set(nil,false)
assert(scope.disabled() and visible()==0 and layer.count==0)
opts.questMarkers.set(nil,true)
assert(not scope.disabled() and scope.get()=="current" and visible()==1 and layer.count==2)
toggle()
print("Zone changes, restricted ID recovery, tracking, persistence and marker toggle passed.")
-- Both area meshes were returned from the same continent. Cross while
-- closed, then inspect M's first frame without running a single update.
zone,px,py=1436,away.x,away.y
event("ZONE_CHANGED_NEW_AREA")
tick(40)
idle()
toggle()
assert(visible()==1 and areaAt(201) and not areaAt(202) and layer.count==2 and queries==queries0,"closed border crossing")
toggle()
zone=nil
event("ZONE_CHANGED")
tick(15)
idle()
toggle()
assert(visible()==0 and view:GetAlpha()==1,"nil player zone exposed every area")
zone,px,py=1429,here.x,here.y
event("ZONE_CHANGED")
SlashCmdList.BAZMAP("me")
tick(12)
assert(visible()==1 and areaAt(202) and queries==queries0)
-- Re-enable all zones briefly so both are recent, then change the
-- remote objective while closed. No warm or foreground foreign trace.
scope.set(nil,"all")
assert(visible()==2)
toggle()
scope.set(nil,"current")
away.finished=true
event("QUEST_LOG_UPDATE")
tick(55)
idle()
assert(queries==queries0)
toggle()
tick(35)
assert(visible()==1 and areaAt(202) and layer.count==2 and queries==queries0,"foreign sampling")
-- Drop a foreign job before it can finish, then re-enable the scope
-- and check the whole set appears together. No remote hover or flash.
scope.set(nil,"all")
tick(2)
assert(visible()==1 and probe:IsShown())
scope.set(nil,"current")
idle()
local after=queries
tick(30)
assert(queries==after and visible()==1 and not areaAt(201))
scope.set(nil,"all")
tick(45,{[1]=true,[2]=true})
assert(visible()==2 and queries>after and areaAt(201))
scope.set(nil,"current")
toggle()
idle()
print("Closed border crossing, nil ID, foreign invalidation and scope change during trace passed.")
-- No cached shape for either zone. Even a selected foreign quest cannot
-- join a cold reveal in current-zone mode or delay the local generation.
local remote=row(210,.68,.06,1436)
local local1,local2=row(211,.17,.75),row(212,.22,.77)
set(remote,local1,local2)
gps.questID=210
event("QUEST_LOG_UPDATE")
local base=draws
toggle()
tick(50,{[0]=true,[2]=true})
assert(draws==base+2 and layer.count==3 and not areaAt(210) and areaAt(211) and areaAt(212))
assert(gps.questID==210)
toggle()
zone,px,py=1436,remote.x,remote.y
event("ZONE_CHANGED_NEW_AREA")
tick(45)
idle()
assert(draws==base+3 and probe.id==210)
toggle()
assert(visible()==1 and areaAt(210) and not areaAt(211) and not areaAt(212) and layer.count==3)
assert(draws==base+3 and gps.questID==210)
toggle()
idle()
print("Cold local-only reveal and first frame after closed cross-zone preparation passed.")

-- Native quest POIs are independent of travel pins. Use the real
-- slash route and count calls at the mock client's boundary.
do
    zone,px,py=1429,.425,.651
    local perTick,peak,observed=0,0,0
    local oldDraw=probe.DrawBlob
    function probe:DrawBlob(id,...)
        if id==310 then error("native draw unavailable") end
        return oldDraw(self,id,...)
    end
    function probe:UpdateMouseOverTooltip(x,y)
        queries,observed,perTick=queries+1,observed+1,perTick+1
        local r=assert(byID[self.id])
        if self.map~=r.map then return end
        if r.throttle and perTick>r.throttle then return restricted() end
        if r.fail then return restricted() end
        if r.empty then return end
        if (x-(r.hitX or r.x))^2+(y-(r.hitY or r.y))^2<(r.size or .018)^2 then return self.id end
    end
    local function runTicks(n)
        for i=1,n do
            perTick=0
            tick(1)
            peak=math.max(peak,perTick)
            assert(perTick<=3072,"per-tick query ceiling exceeded")
        end
    end
    local function report(id)
        local log,original={},print
        local a,b,c,d,e=queries,draws,paints,calls,win:IsShown()
        function print(msg) log[#log+1]=msg end
        SlashCmdList.BAZMAP(id and ("areas "..id) or "areas")
        print=original
        assert(queries==a and draws==b and paints==c and calls==d and win:IsShown()==e,"diagnostic changed map state")
        assert(#log>=2 and log[1]:find("BazMap areas [QB3]",1,true) and log[2]:find("hit tests="))
        if id then assert(#log==3);return log[3] end
        return table.concat(log,"\n")
    end
    function GetQuestPOIBlobCount(id)
        if id==306 then return nil end
        if id==307 or id==308 then return 0 end
        return 1
    end
    function C_QuestLog.GetMapForQuestPOIs() return 1436 end
    function C_QuestLog.SetMapForQuestPOIs() error("diagnostic changed the stock POI map") end
    local oldWaypoint=C_QuestLog.GetNextWaypoint
    function C_QuestLog.GetNextWaypoint(id)
        if id==302 then return 1436,.735,.08 end
        if id==303 or id==304 then return end
        return oldWaypoint(id)
    end
    function GetQuestUiMapID(id,ignoreWaypoints)
        if id==302 then return ignoreWaypoints and 1429 or 1436 end
        if id==303 then return 1429 end
    end
    function C_QuestLog.GetQuestsOnMap(map)
        if map==1429 and byID[302] then return {{questID=302,x=.436,y=.64}} end
        return {}
    end
    local first=row(301,.410,.661)
    local tiny=row(305,.5,.625)
    tiny.size,tiny.hitX,tiny.hitY=.0025,.50390625,.62890625
    local zero=row(308,.47,.68)
    zero.empty=true
    local done=row(309,.41,.68)
    done.complete=true
    local off=row(311,.97,.05)
    set(first,row(302,.436,.64),row(303,.461,.62),row(304,.44,.66),tiny,
        row(306,.45,.69),row(307,.39,.61),zero,done,row(310,.42,.69),off)
    local start=tonumber(report():match("hit tests=(%d+)"))
    event("QUEST_LOG_UPDATE")
    runTicks(260)
    idle()
    toggle()
    runTicks(170)
    idle()
    assert(visible()==6 and layer.count==8,report())
    assert(report(302):find("map=1429 %(POI%) pin=1436") and report(302):find("%[visible%]"),report(302))
    assert(report(303):find("pin=nil") and report(303):find("%[visible%]"))
    assert(report(304):find("no objective map or waypoint"))
    assert(report(305):find("%[visible%]"))
    assert(report(306):find("blobs=nil") and report(306):find("%[visible%]"))
    assert(report(307):find("blobs=0") and report(307):find("%[visible%]"))
    assert(report(308):find("blobs=0") and report(308):find("no hits"))
    assert(report(309):find("%[complete%]"))
    assert(report(310):find("draw=error") and report(310):find("draw rejected"))
    assert(report(311):find("shape outside viewport"),report(311))
    assert(tonumber(report():match("hit tests=(%d+)"))==start+observed,"incorrect aggregate native calls")
    assert(report():find("POI map=1436"))
    toggle()
    assert(report(301):find("map closed"))
    print("Read-only diagnostics, waypoint split, map-only contour, tiny patch, native states and clipping passed.")
    -- A genuinely throttled first pass must resume on a slower retry.
    local slow=row(320,.42,.64)
    slow.throttle=600
    set(slow)
    event("QUEST_LOG_UPDATE")
    toggle()
    runTicks(12)
    assert(visible()==0 and report(320):find("restricted hit"),report(320))
    runTicks(120)
    assert(visible()==1 and report(320):find("draw=called x2"),report(320))
    local lastCalls=queries
    runTicks(120)
    assert(queries==lastCalls,"idle polling after recovery")
    toggle()
    local transient=row(321,.45,.65)
    transient.fail=true
    set(first,transient)
    event("QUEST_LOG_UPDATE")
    runTicks(100)
    toggle()
    runTicks(120)
    assert(visible()==1 and report(321):find("restricted hit"))
    transient.fail=nil
    event("QUEST_LOG_UPDATE")
    runTicks(45)
    assert(visible()==2 and report(321):find("%[visible%]"),report(321))
    toggle()
    print("Throttled trace and stale negative cache recovery passed.")
    local large=row(331,.42,.65)
    large.size=.145
    set(large)
    event("QUEST_LOG_UPDATE")
    peak=0
    toggle()
    runTicks(60)
    idle()
    assert(visible()==1 and peak<=3072 and tonumber(report(331):match("peak=(%d+)"))==peak)
    print("Adaptive large outline",report(331))
    toggle()
    -- POI storms must not keep a throttled quest busy forever. A later
    -- normal signal can recover without changing the objective key.
    local cold=row(332,.45,.62)
    cold.fail=true
    local now=10
    local oldTime=GetTime
    function GetTime() return now end
    set(cold)
    event("QUEST_LOG_UPDATE")
    toggle()
    for i=1,180 do event("QUEST_POI_UPDATE");runTicks(1) end
    assert(visible()==0 and tonumber(report(332):match("x(%d+)"))<=4)
    local last=queries
    for i=1,45 do event("QUEST_POI_UPDATE");runTicks(1) end
    assert(queries==last,"POI storm retried forever")
    cold.fail=false
    now=now+16
    event("QUEST_POI_UPDATE")
    runTicks(60)
    assert(visible()==1 and report(332):find("%[visible%]"))
    GetTime=oldTime
    toggle()
    idle()
    local list={}
    for i=1,20 do list[i]=row(350+i,.28+((i-1)%5)*.07,.49+math.floor((i-1)/5)*.075) end
    set(unpack(list))
    event("QUEST_LOG_UPDATE")
    local count=observed
    peak=0
    toggle()
    runTicks(450)
    idle()
    local sum,highest=0,0
    for _,r in ipairs(list) do
        local line=report(r.questID)
        sum=sum+tonumber(line:match("calls=(%d+)"))
        highest=math.max(highest,tonumber(line:match("peak=(%d+)")))
    end
    assert(layer.count==20 and visible()==20 and report():find("visible=20/20 eligible"))
    assert(sum==observed-count and highest==peak)
    print("Twenty simultaneous synthetic areas passed.",sum,"hit tests, peak",highest)
    toggle()
    idle()
    -- Synthetic coordinates, including the four zero counts seen in
    -- Darkshore. No real quest polygons or account state are assumed.
    zone,px,py=1429,.425,.651
    gps.questID=nil
    local hits={}
    function GetQuestPOIBlobCount(id)
        local r=byID[id]
        if r.unknown then return nil end
        if r.secret then return restricted() end
        return r.blobs or 0
    end
    local function nativeHits(self,x,y)
        queries,observed,perTick=queries+1,observed+1,perTick+1
        local r=assert(byID[self.id])
        hits[self.id]=(hits[self.id] or 0)+1
        if self.map~=r.map then return end
        if r.after and hits[self.id]>r.after then return restricted() end
        for _,region in ipairs(r.patches or {}) do
            local distance=(x-region[1])^2+(y-region[2])^2
            if distance<region[3]^2 and (not region[4] or distance>region[4]^2) then return self.id end
        end
    end
    probe.UpdateMouseOverTooltip=nativeHits
    local function put(id,x,y,blobs,...)
        local r=row(id,x,y)
        r.blobs,r.patches=blobs,{...}
        return r
    end
    local function target(id)
        local m=pin(id)
        layer:hoverArea()
        GameTooltip:Hide()
        layer:hoverArea(m.dx,m.dy)
        local name=GameTooltip:IsShown() and GameTooltip.text or "-"
        layer:hoverArea()
        return name
    end
    local z1,z2,z3,z4=row(2139,.4,.61),row(4740,.43,.64),row(4762,.45,.66),row(4812,.47,.68)
    local primary=put(963,.39,.69,1,{.39,.69,.015})
    set(z1,z2,z3,z4,primary)
    event("QUEST_LOG_UPDATE")
    toggle()
    runTicks(2)
    assert(visible()==1 and view:GetAlpha()==1,"empty probes held the first reveal")
    runTicks(45)
    idle()
    local zeros=0
    for _,r in ipairs({z1,z2,z3,z4}) do
        local line=report(r.questID)
        zeros=zeros+hits[r.questID]
        assert(hits[r.questID]<=106 and line:find("quick zero check") and line:find("zero reported"),line)
        assert(pin(r.questID))
    end
    assert(report():find("visible=1/1 eligible  zero checks=4"))
    print("Four zero-count objectives:",zeros,"total hit tests, pins retained.")
    local saved=queries
    toggle()
    runTicks(6)
    toggle()
    runTicks(16)
    assert(queries==saved,"unchanged quick check repeated")
    local previous=hits[963]
    z1.blobs,z1.patches=1,{{z1.x,z1.y,.012}}
    event("QUEST_POI_UPDATE")
    runTicks(48)
    assert(visible()==2 and report(2139):find("%[visible%]") and hits[963]==previous)
    z2.unknown,z2.patches=true,{{z2.x,z2.y,.013}}
    z3.secret,z3.patches=true,{{z3.x,z3.y,.014}}
    event("QUEST_LOG_UPDATE")
    runTicks(80)
    assert(visible()==4 and report(4740):find("blobs=nil") and report(4762):find("%[visible%]"))
    z4.patches={{z4.x,z4.y,.014}}
    event("QUEST_DATA_LOAD_RESULT",4812,true)
    runTicks(48)
    assert(visible()==5 and report(4812):find("blobs=0") and report(4812):find("%[visible%]"))
    z1.blobs,z1.patches=0,{}
    event("QUEST_LOG_UPDATE")
    runTicks(24)
    assert(visible()==4 and report(2139):find("zero reported") and hits[963]==previous)
    toggle()
    z1.blobs,z1.patches=1,{{z1.x,z1.y,.012}}
    event("QUEST_LOG_UPDATE")
    runTicks(60)
    idle()
    toggle()
    assert(visible()==5 and report(2139):find("%[visible%]"))
    toggle()
    print("Zero-to-positive, nil, restricted, real zero-count hits, change back and closed-map updates passed.")
    -- Reproduce the elapsed 15-second cooldown and repeated rebuilds.
    -- Keep a separate sum at the native boundary to catch meter resets.
    do
        local empty,late=row(2139,.43,.64),row(4740,.46,.67)
        local clock,seconds=GetTime,100
        function GetTime() return seconds end
        local count,reads=GetQuestPOIBlobCount,0
        function GetQuestPOIBlobCount(id)
            if id==2139 then reads=reads+1 end
            return count(id)
        end
        hits[2139],hits[4740]=0,0
        set(empty,late)
        event("QUEST_LOG_UPDATE")
        runTicks(24)
        toggle();runTicks(18);idle()
        local first=hits[2139]
        assert(first>0 and first<=106 and report(2139):find("draw=called x1"))
        local baseline,probes=reads,queries
        for i=1,8 do
            seconds=seconds+16
            toggle()
            empty.done=i%5
            event("QUEST_LOG_UPDATE")
            runTicks(18);idle()
            toggle()
            event("QUEST_LOG_UPDATE")
            event("QUEST_DATA_LOAD_RESULT",2139,false)
            event("QUEST_DATA_LOAD_RESULT",9999,true)
            runTicks(18);idle()
        end
        assert(reads>=baseline+16 and queries==probes,"unchanged zero reprobed on reopen or progress")
        late.patches={{late.x,late.y,.014}}
        for i=1,8 do
            seconds=seconds+16
            event("QUEST_POI_UPDATE")
            runTicks(45);idle()
        end
        assert(visible()==1 and report(4740):find("%[visible%]"),"late native POI lost")
        assert(hits[2139]==2*first,"repeated POIs retraced a stable zero")
        local other=hits[4740]
        for i=1,8 do
            seconds=seconds+16
            event("QUEST_DATA_LOAD_RESULT",2139,true)
            event("QUEST_DATA_LOAD_RESULT",2139,true)
            event("QUEST_DATA_LOAD_RESULT",4740,true)
            runTicks(20);idle()
        end
        local line=report(2139)
        assert(hits[2139]==3*first and hits[4740]==other and line:find("draw=called x3")
            and tonumber(line:match("calls=(%d+)"))==hits[2139],line)
        print("Stable zero after 8 reopens and progress updates:",first,"calls, after POI and data bursts:",hits[2139])
        toggle()
        empty.blobs,empty.patches=1,{{empty.x,empty.y,.014}}
        event("QUEST_DATA_LOAD_RESULT",2139,true)
        runTicks(60);idle()
        toggle()
        assert(visible()==2 and report(2139):find("parts=1") and hits[4740]==other,"new count failed to invalidate")
        toggle();idle()
        GetTime,GetQuestPOIBlobCount=clock,count
    end
    -- The center of a coarse cell misses both axis lines. Verify the
    -- detached island by hovering an independent reference pin.
    local tx,ty=24.5/48,31.5/48
    local split=put(947,.43,.65,2,{.43,.65,.018},{tx,ty,.004})
    local marker=row(2000,tx,ty)
    marker.complete=true
    local ring=put(985,.32,.63,2,{.32,.63,.035,.016})
    local merged=put(1141,.54,.74,2,{.54,.74,.019},{.55,.74,.019})
    local single=put(1001,.4,.74,2,{.4,.74,.018})
    single.after=3100
    set(split,marker,ring,merged,single)
    event("QUEST_LOG_UPDATE")
    runTicks(160)
    toggle()
    runTicks(30)
    idle()
    assert(visible()==4 and report(947):find("parts=2") and target(2000)==split.title,report(947))
    assert(report(985):find("parts=1") and target(985)=="-","hole counted as a second area")
    assert(report(1141):find("parts=1") and areaAt(1141),"overlapping shapes split")
    assert(hits[1001]>3100 and report(1001):find("parts=1") and areaAt(1001),"refinement lost valid contour")
    print("Tiny second patch, hole, merged regions and preservation on a failed refinement passed.")
    toggle()
    -- The first marker is onscreen but both its patches are above the
    -- view. The second marker is offscreen with two patches in view.
    local top=put(1138,.42,.65,2,{.425,.25,.018},{.475,.25,.016})
    local bottom=put(1275,.92,.64,2,{.46,.69,.018},{.51,.69,.016})
    local high,low=row(2002,.425,.25),row(2003,.46,.69)
    high.complete,low.complete=true,true
    set(top,bottom,high,low)
    event("QUEST_LOG_UPDATE")
    runTicks(140)
    toggle()
    runTicks(35)
    local initial=queries
    assert(report(1138):find("parts=2") and report(1138):find("shape outside viewport"))
    assert(report(1275):find("parts=2") and target(2003)==bottom.title)
    local function drag(y1,y2)
        mx,my=1000,y1
        view.scripts.OnMouseDown(view,"LeftButton")
        my=y2
        runTicks(5)
        view.scripts.OnMouseUp(view,"LeftButton")
        runTicks(5)
    end
    drag(900,150)
    assert(visible()==1 and target(2002)==top.title and report(1275):find("shape outside viewport"))
    drag(150,900)
    assert(target(2003)==bottom.title and queries==initial and report(1138):find("shape outside viewport"))
    toggle()
    print("Viewport and pin clipping are independent. Pan out and back reused both traced meshes.")
    -- Test an explicit, verified zero-count exception away from the
    -- objective and away from every point in the automatic short check.
    local exceptional=put(6001,.43,.64,0,{16.5/32,20.5/32,.014})
    set(exceptional)
    event("QUEST_LOG_UPDATE")
    runTicks(30)
    toggle()
    runTicks(10)
    assert(visible()==0 and report(6001):find("zero reported"))
    click(6001)
    runTicks(10)
    assert(gps.questID==6001)
    local factory=CreateFrame
    function CreateFrame(kind,...)
        local frame=factory(kind,...)
        if kind=="QuestPOIFrame" then frame.UpdateMouseOverTooltip=nativeHits end
        return frame
    end
    SlashCmdList.BAZMAP("questprobe")
    runTicks(160)
    CreateFrame=factory
    assert(visible()==1 and report(6001):find("blobs=0") and report(6001):find("parts=1"),report(6001))
    toggle()
    idle()
    print("Explicit native probe recovered a detached zero-count exception.")
end
