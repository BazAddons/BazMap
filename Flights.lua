local _,app=...
if not app.atlas then return end
-- Forever surface nodes from OpenMap's FlightData (OpenMap-LICENSE.txt),
-- matched to Mapzeroth map fractions via BazGPS (Mapzeroth-LICENSE.txt).
-- ID, taxi name, UI map, x, y, faction, optional required class.
local nodes={
    {2,"Stormwind, Elwynn",1453,0.7098,0.7293,"A"},
    {4,"Sentinel Hill, Westfall",1436,0.5657,0.5267,"A"},
    {5,"Lakeshire, Redridge",1433,0.2534,0.5899,"A"},
    {6,"Ironforge, Dun Morogh",1455,0.5589,0.4787,"A"},
    {7,"Menethil Harbor, Wetlands",1437,0.0952,0.5966,"A"},
    {8,"Thelsamar, Loch Modan",1432,0.3394,0.5079,"A"},
    {10,"The Sepulcher, Silverpine Forest",1421,0.4556,0.4242,"H"},
    {11,"Undercity, Tirisfal",1458,0.6308,0.4832,"H"},
    {12,"Darkshire, Duskwood",1431,0.7759,0.4438,"A"},
    {13,"Tarren Mill, Hillsbrad",1424,0.6021,0.1875,"H"},
    {14,"Southshore, Hillsbrad",1424,0.4944,0.5210,"A"},
    {16,"Refuge Pointe, Arathi",1417,0.4579,0.4613,"A"},
    {17,"Hammerfall, Arathi",1417,0.7306,0.3262,"H"},
    {18,"Booty Bay, Stranglethorn",1434,0.2682,0.7700,"H"},
    {19,"Booty Bay, Stranglethorn",1434,0.2753,0.7767,"A"},
    {20,"Grom'gol, Stranglethorn",1434,0.3251,0.2928,"H"},
    {21,"Kargath, Badlands",1418,0.0406,0.4489,"H"},
    {22,"Thunder Bluff, Mulgore",1456,0.4665,0.4990,"H"},
    {23,"Orgrimmar, Durotar",1454,0.4528,0.6375,"H"},
    {25,"Crossroads, The Barrens",1413,0.5150,0.3041,"H"},
    {26,"Auberdine, Darkshore",1439,0.3640,0.4562,"A"},
    {27,"Rut'theran Village, Teldrassil",1438,0.5840,0.9393,"A"},
    {28,"Astranaar, Ashenvale",1440,0.3450,0.4801,"A"},
    {29,"Sun Rock Retreat, Stonetalon Mountains",1442,0.4516,0.5989,"H"},
    {30,"Freewind Post, Thousand Needles",1441,0.4502,0.4913,"H"},
    {31,"Thalanaar, Feralas",1444,0.8946,0.4587,"A"},
    {32,"Theramore, Dustwallow Marsh",1445,0.6746,0.5120,"A"},
    {33,"Stonetalon Peak, Stonetalon Mountains",1442,0.3654,0.0723,"A"},
    {37,"Nijel's Point, Desolace",1443,0.6467,0.1044,"A"},
    {38,"Shadowprey Village, Desolace",1443,0.2156,0.7404,"H"},
    {39,"Gadgetzan, Tanaris",1446,0.5095,0.2933,"A"},
    {40,"Gadgetzan, Tanaris",1446,0.5162,0.2552,"H"},
    {41,"Feathermoon, Feralas",1444,0.3026,0.4332,"A"},
    {42,"Camp Mojache, Feralas",1444,0.7543,0.4431,"H"},
    {43,"Aerie Peak, The Hinterlands",1425,0.1111,0.4609,"A"},
    {44,"Valormok, Azshara",1447,0.2195,0.4969,"H"},
    {45,"Nethergarde Keep, Blasted Lands",1419,0.6549,0.2443,"A"},
    {48,"Bloodvenom Post, Felwood",1448,0.3442,0.5387,"H"},
    {49,"Moonglade",1450,0.4791,0.6711,"A"},
    {52,"Everlook, Winterspring",1452,0.6233,0.3664,"A"},
    {53,"Everlook, Winterspring",1452,0.6049,0.3634,"H"},
    {55,"Brackenwall Village, Dustwallow Marsh",1445,0.3557,0.3183,"H"},
    {56,"Stonard, Swamp of Sorrows",1435,0.4605,0.5468,"H"},
    {58,"Zoram'gar Outpost, Ashenvale",1440,0.1219,0.3377,"H"},
    {61,"Splintertree Post, Ashenvale",1440,0.7326,0.6167,"H"},
    {62,"Nighthaven, Moonglade",1450,0.4428,0.4534,"A","DRUID"},
    {63,"Nighthaven, Moonglade",1450,0.4431,0.4572,"H","DRUID"},
    {64,"Talrendis Point, Azshara",1440,0.9677,0.5076,"A"},
    {65,"Talonbranch Glade, Felwood",1448,0.6246,0.2419,"A"},
    {66,"Chillwind Camp, Western Plaguelands",1422,0.4295,0.8495,"A"},
    {67,"Light's Hope Chapel, Eastern Plaguelands",1423,0.7170,0.4956,"A"},
    {68,"Light's Hope Chapel, Eastern Plaguelands",1423,0.7045,0.4759,"H"},
    {69,"Moonglade",1450,0.3215,0.6633,"H"},
    {70,"Flame Crest, Burning Steppes",1428,0.6558,0.2422,"H"},
    {71,"Morgan's Vigil, Burning Steppes",1428,0.8438,0.6830,"A"},
    {72,"Cenarion Hold, Silithus",1451,0.4883,0.3672,"H"},
    {73,"Cenarion Hold, Silithus",1451,0.5068,0.3459,"A"},
    {74,"Thorium Point, Searing Gorge",1427,0.3789,0.3043,"A"},
    {75,"Thorium Point, Searing Gorge",1427,0.3483,0.3058,"H"},
    {76,"Revantusk Village, The Hinterlands",1425,0.8170,0.8189,"H"},
    {77,"Camp Taurajo, The Barrens",1413,0.4446,0.5910,"H"},
    {79,"Marshal's Refuge, Un'Goro Crater",1449,0.4530,0.0597,"AH"},
    {80,"Ratchet, The Barrens",1413,0.6312,0.3711,"AH"},
    {559,"Summit of Eternity, Mount Hyjal",2482,0.6864,0.4411,"AH"},
    {3203,"Rog'mar, Riverglades",2548,0.5961,0.4506,"H"},
    {3242,"Tainted Foothills, Mount Hyjal",2482,0.5510,0.8255,"AH"},
    {3276,"Farholde Keep, Riverglades",2548,0.6059,0.8157,"A"},
}
local flights={nodes=nodes}
app.flights=flights
local labels,byID={},{}
for _,row in ipairs(nodes) do byID[row[1]]=row end
local function readable(v)
    return not (issecretvalue and issecretvalue(v))
end
local function valid(s)
    return readable(s) and type(s)=="string" and #s>0
end
-- Use the general map *only* to translate node names. Some clients return
-- every node as discovered regardless of the active character.
local function translate(map)
    if not C_TaxiMap or not C_TaxiMap.GetTaxiNodesForMap then return end
    local list=C_TaxiMap.GetTaxiNodesForMap(map)
    if not readable(list) or type(list)~="table" then return end
    for _,node in ipairs(list) do
        if readable(node) and type(node)=="table" and readable(node.nodeID)
            and byID[node.nodeID] and valid(node.name) then
            labels[node.nodeID]=node.name
        end
    end
end
function flights:localize()
    pcall(translate,1414)
    pcall(translate,1415)
end
function flights:name(row)
    return labels[row[1]] or row[2]
end
function flights:class()
    if UnitClass then
        local ok,_,class=pcall(UnitClass,"player")
        if ok and readable(class) and type(class)=="string" then return class end
    end
end
function flights:state(id)
    local saved=type(BazMapCharacter)=="table" and BazMapCharacter.flights
    if type(saved)=="table" then
        if saved[id]==true then return "Learned" end
        if saved[id]==false then return "Distant" end
    end
    return "Unchecked"
end
local function allowed(row,faction,class)
    return row[6]:find(faction,1,true) and (not row[7] or row[7]==class)
end
local observed={CURRENT=true,REACHABLE=true,UNREACHABLE=true}
local function scan()
    local faction=UnitFactionGroup("player")
    local code=faction=="Alliance" and "A" or faction=="Horde" and "H"
    if not code then return end
    local class=flights:class()
    local count=NumTaxiNodes()
    if not readable(count) or type(count)~="number" or count<1 or count>1000 then return end
    flights:localize()
    local names={}
    for _,row in ipairs(nodes) do
        if allowed(row,code,class) then
            names[flights:name(row)]=row[1]
            names[row[2]]=row[1]
        end
    end
    local changes,slots,origin,ambiguous={},{}
    for i=1,count do
        local name,kind=TaxiNodeName(i),TaxiNodeGetType(i)
        if valid(name) and valid(kind) then
            local id=names[name]
            if id and (observed[kind] or kind=="DISTANT") then
                changes[id]=changes[id] or observed[kind] or false
                slots[i]=id
                if kind=="CURRENT" then
                    if origin and origin~=id then ambiguous=true end
                    origin=id
                end
            end
        end
    end
    if not next(changes) then return end
    if type(BazMapCharacter)~="table" then BazMapCharacter={} end
    if type(BazMapCharacter.flights)~="table" then BazMapCharacter.flights={} end
    local saved=BazMapCharacter.flights
    local dirty=false
    for id,value in pairs(changes) do
        -- A route preview can list an already learned stop as DISTANT.
        if saved[id]~=true and saved[id]~=value then saved[id]=value;dirty=true end
    end
    return dirty,not ambiguous and origin,slots
end
local listener=CreateFrame("Frame")
listener:RegisterEvent("TAXIMAP_OPENED")
listener:SetScript("OnEvent",function()
    local ok,changed,origin,slots=pcall(scan)
    if flights.openWindow then flights.openWindow(ok and origin,slots) end
    if ok and changed and app.ApplySettings then app.ApplySettings() end
end)
function flights:points(book,actions,side,class,list)
    self:localize()
    for _,row in ipairs(nodes) do
        local id,name,map,x,y=unpack(row)
        local r=book.byID[map]
        if r and allowed(row,side,class) then
            local u,v=book:point(map,x,y)
            if app.onTerrain(r.data,u,v) then
                local title=self:name(row)
                local short=title:match("^[^,]+") or title
                local function key(s) return (s:lower():gsub("[%s%p]","")) end
                local index=key(name).." "..key(title).." "..key(r.name)
                list[#list+1]={flight=id,kind="Flight",name=short,short=short,index=index,english=name:match("^[^,]+"),
                    r=r,x=x,y=y,n=r.n+y*r.dn,w=r.w+x*r.dw,u=u,t=actions.surface(r.data,u,v),
                    label="Flight master - "..short,required=row[7]}
            end
        end
    end
end
function flights:tooltip(owner,p,anchor)
    GameTooltip:SetOwner(owner,anchor)
    GameTooltip:SetText(p.name)
    GameTooltip:AddLine(p.required and "Druid flight master" or "Flight master",1,.82,0)
    GameTooltip:AddLine(string.format("~ %s  %.1f, %.1f",p.r.name,p.x*100,p.y*100),1,1,1)
    local state=self:state(p.flight)
    if state=="Learned" then GameTooltip:AddLine("Learned by this character",.55,1,.58)
    elseif state=="Distant" then GameTooltip:AddLine("Distant on the flight map. Learning unconfirmed.",1,.82,.5)
    else GameTooltip:AddLine("Unchecked. Open a flight master's map to check.",.72,.86,1) end
    GameTooltip:AddLine("Click to review a pin.",.8,.8,.8)
    GameTooltip:AddLine("Ctrl-click to plan a flight from here.",.8,.8,.8)
    GameTooltip:Show()
end
