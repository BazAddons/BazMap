-- Forever approaches. Names, wings and group ranges from OpenMap Places.lua,
-- travel points from Mapzeroth via BazGPS. See OpenMap-LICENSE.txt and
-- Mapzeroth-LICENSE.txt. Source decisions and exceptions in ENTRANCES.md.
local _,app=...
if not app.atlas then return end
local fmt=string.format
-- Zone, tenths of a percent, approach hint, then one or more destinations.
-- Each destination has instance ID, name, shortcuts, low, high, raid, short name.
local sites={
    {1421,447,678,false,{33,"Shadowfang Keep","sfk",20,30}},
    {1453,508,686,false,{34,"Stormwind Stockade","stocks stockades",24,32}},
    {1436,382,775,"Start in Moonbrook and follow the mine tunnels.",{36,"Deadmines","dm vc",17,26}},
    {1413,477,350,"Follow the caverns to the instance.",{43,"Wailing Caverns","wc",15,24}},
    {1413,423,899,false,{47,"Razorfen Kraul","rfk",29,38}},
    {1440,145,146,"Dive into the pool in the ruins on the Zoram Strand.",{48,"Blackfathom Deeps","bfd",24,32}},
    {1418,440,120,"Take the northern dig site into the tunnels.",{70,"Uldaman","uld",41,51}},
    {1426,177,392,false,{90,"Gnomeregan","gnomer",29,38}},
    {1435,773,359,false,{109,"Sunken Temple","st atalhakkar",50,60}},
    {1413,509,929,false,{129,"Razorfen Downs","rfd",37,46}},
    {1420,850,314,"Choose the wing inside the monastery.",
        {189,"Scarlet Monastery - Graveyard","sm smgy",30,38,false,"SM · Graveyard"},
        {189,"Scarlet Monastery - Library","sm smlib",33,41,false,"SM · Library"},
        {189,"Scarlet Monastery - Armory","sm smarm smarmoury",36,44,false,"SM · Armory"},
        {189,"Scarlet Monastery - Cathedral","sm smcath",38,46,false,"SM · Cathedral"}},
    {1446,387,199,false,{209,"Zul'Farrak","zf",44,54}},
    {1428,294,385,"South door of Blackrock Mountain. Continue inside to your instance.",
        {229,"Lower Blackrock Spire","lbrs brs",55,60},
        {229,"Upper Blackrock Spire","ubrs brs",59,60},
        {230,"Blackrock Depths","brd",52,60},
        {409,"Molten Core","mc",60,60,true},
        {469,"Blackwing Lair","bwl",60,60,true}},
    {1427,349,870,"North door of Blackrock Mountain. Continue inside to your instance.",
        {229,"Lower Blackrock Spire","lbrs brs",55,60},
        {229,"Upper Blackrock Spire","ubrs brs",59,60},
        {230,"Blackrock Depths","brd",52,60},
        {409,"Molten Core","mc",60,60,true},
        {469,"Blackwing Lair","bwl",60,60,true}},
    {1445,529,777,false,{249,"Onyxia's Lair","ony",60,60,true}},
    {1422,690,730,false,{289,"Scholomance","scholo",58,60}},
    {1434,540,176,false,{309,"Zul'Gurub","zg",60,60,true}},
    {1423,260,105,"Main entrance.",{329,"Stratholme","strat",58,60}},
    {1443,291,629,false,{349,"Maraudon","mara",46,55}},
    {1454,528,489,false,{389,"Ragefire Chasm","rfc",13,18}},
    {1444,620,333,"Look for the wing in the Dire Maul complex.",
        {429,"Dire Maul - East","dm dme",54,60},
        {429,"Dire Maul - West","dm dmw",56,60},
        {429,"Dire Maul - North","dm dmn",56,60}},
    {1451,290,927,"Shared approach to the two raids.",
        {509,"Ruins of Ahn'Qiraj","aq aq20",60,60,true},
        {531,"Ahn'Qiraj Temple","aq aq40",60,60,true}},
    {1416,85,593,false,{2959,"City of Dalaran","dal",28,35}},
    {1434,213,278,"Dive west of the Vile Reef. Look for the stone tablet beside the underwater cave.",
        {2970,"The Drowned City","tdc",35,42}},
    {1447,386,332,false,{2974,"Blackmaw Hold","bmh",55,60}},
    {2482,898,327,false,{2981,"Hyjal Summit","",nil,nil,true}},
    {1445,753,141,false,{2994,"Alcaz Prison","",48,55}},
    {1437,478,562,false,{2998,"Excavation Site: Wetlands","esw",26,33}},
    {1458,725,114,"Check the east side of the courtyard above Undercity.",{2999,"Ruins of Lordaeron","rol",15,22}},
    {1449,481,61,false,{3001,"Shaper's Terrace","",58,60}},
    {2548,375,373,false,{3039,"Krol'dok Stronghold","",40,47}},
    {2482,689,625,"Mount Hyjal approach.",{3052,"The Barrow Deeps","",nil,nil,true}},
    {1452,498,472,"Winterspring approach.",{3052,"The Barrow Deeps","",nil,nil,true}},
    {1455,435,520,"Take the passage by the High Seat. The portal is below this floor, near 27.7, 47.9.",
        {3065,"The Hall of Thanes","hot",13,20}},
}
local function key(s) return (s:lower():gsub("[%s%p]","")) end
local filters={dungeon="Dungeon",dungeons="Dungeon",raid="Raid",raids="Raid",
    entrance="all",entrances="all",instance="all",instances="all"}
function app.NewEntrances(book,actions)
    local entrances,points={},nil
    function entrances:list()
        if points then return points end
        if not book.loaded then return {} end
        points={}
        for _,site in ipairs(sites) do
            local r=book.byID[site[1]]
            if r then
                local x,y=site[2]/1000,site[3]/1000
                local u,v=book:point(r.id,x,y)
                if app.onTerrain(r.data,u,v) then
                    local t=actions.surface(r.data,u,v)
                    for i=5,#site do
                        local e=site[i]
                        local p={entrance=site,instance=e[1],kind=e[6] and "Raid" or "Dungeon",
                            name=e[2],short=e[7] or e[2],key=key(e[2]),aliases=" "..e[3].." ",
                            hint=site[4],r=r,x=x,y=y,u=u,t=t,low=e[4],high=e[5]}
                        if p.low then p.levels=p.low==p.high and tostring(p.low) or p.low.."–"..p.high end
                        if r.id==1427 or r.id==1428 then p.side=r.id==1427 and "North" or "South"
                        elseif p.instance==3052 then p.side=r.id==2482 and "Hyjal" or "Winterspring" end
                        points[#points+1]=p
                    end
                end
            end
        end
        return points
    end
    function entrances:result(p,rank)
        return {entrance=p,name=p.short,note=p.side or p.kind,rank=rank or 0}
    end
    function entrances:search(raw,matches)
        local first,rest=raw:lower():match("^(%S+)%s*(.-)$")
        local filter=filters[first]
        local q=key(filter and rest or raw)
        if not filter and #q<2 then return end
        local zone=filter and book:regionFor(rest)
        local level=filter and tonumber(rest:match("^(%d%d?)$"))
        local focus=actions.zone()
        for _,p in ipairs(self:list()) do
            if not filter or filter=="all" or filter==p.kind then
                local at=p.key:find(q,1,true)
                local exact=q~="" and (p.key==q or p.key=="the"..q or p.aliases:find(" "..q.." ",1,true))
                if at or exact or zone==p.r or level and p.low and p.low<=level and level<=p.high
                    or filter and key(p.r.name):find(q,1,true) then
                    local rank=(filter or exact) and .08 or at==1 and 1.1 or 2.1
                    matches[#matches+1]=self:result(p,rank+(focus==p.r.id and 0 or .01))
                end
            end
        end
    end
    function entrances:tooltip(owner,p,anchor)
        GameTooltip:SetOwner(owner,anchor)
        GameTooltip:SetText(p.name)
        GameTooltip:AddLine(p.kind..(p.levels and "   ·   Lv "..p.levels or ""),1,.82,0)
        GameTooltip:AddLine(fmt("%s   ~%.1f, %.1f",p.r.name,p.x*100,p.y*100),1,1,1)
        if p.hint then GameTooltip:AddLine(p.hint,.87,.87,.87,true) end
        GameTooltip:AddLine("Click to review an approach pin.",1,.82,0)
        if app.NewFloors and app.floorData[p.instance] and anchor=="ANCHOR_RIGHT" then
            GameTooltip:AddLine("Map or Shift-Enter opens a static floor map.",.87,.87,.87,true)
        end
        GameTooltip:Show()
    end
    return entrances
end
