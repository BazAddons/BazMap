-- Client map rectangles are used for projection, never as exact zone borders.
local _,app=...
if not app.atlas then return end
local atlas=app.atlas
-- Keep an ordered shortlist for each chart. A quarter-screen apron absorbs
-- small pans. The caller still does exact clipping, hit tests and grouping.
-- Source lists are immutable and replaced when faction or filters change.
function app.NewMarkerWindow()
    local charts={}
    return function(points,data,left,top,span,w,h)
        local c=charts[data]
        if not c then c={items={}};charts[data]=c end
        local u,v=-left/span,-top/span
        local x,y=w/(2*span),h/(2*span)
        local items=c.items
        if c.source==points and u-x>=c.l and u+x<=c.r and v-y>=c.t and v+y<=c.b then
            return items
        end
        c.source=points
        c.l,c.r=u-x*1.5,u+x*1.5
        c.t,c.b=v-y*1.5,v+y*1.5
        local n=0
        for _,p in ipairs(points) do
            if p.r.data==data and p.u>=c.l and p.u<=c.r and p.t>=c.t and p.t<=c.b then
                n=n+1
                items[n]=p
            end
        end
        for i=#items,n+1,-1 do items[i]=nil end
        return items
    end
end
-- Main floor in tools/ironforge.py, with positions in east/north yards.
local tile=1600/3
atlas.forge={
    name="Ironforge",zone=1455,instance=0,column=32+750/tile,row=32+4480/tile,
    size=720/tile,aspect=1,angle=math.rad(15),flat=true,
    baseSide=1,maxLevel=3,detail={},files={},
}
-- Trace the main floor in thousandths. Only the solid footprint takes
-- clicks. The feather outside it still belongs to Dun Morogh.
local outline={100,732,111,690,153,666,97,614,147,562,146,459,178,345,137,279,179,234,208,227,166,177,201,125,251,130,273,172,348,114,411,155,543,146,585,175,660,113,735,173,797,157,832,207,809,257,853,336,785,404,763,451,818,463,841,430,926,428,913,587,809,576,805,527,746,535,732,568,787,614,765,696,819,744,813,803,730,865,672,833,649,776,576,814,421,772,253,795,207,755,195,722,127,771}
function atlas.forge.contains(x,y)
    x,y=x*1000,y*1000
    local hit,j=false,#outline-1
    for i=1,#outline,2 do
        local a,b=outline[i+1],outline[j+1]
        if (a>y)~=(b>y) and x<outline[i]+(y-a)*(outline[j]-outline[i])/(b-a) then hit=not hit end
        j=i
    end
    return hit
end
for z=0,3 do
    for j=0,2^z-1 do
        for i=0,2^z-1 do
            local key=z.."_"..i.."_"..j
            atlas.forge.files[key]="forge_"..key..".blp"
        end
    end
end
local districts={
    {"The Great Forge",1100,-4786},{"The Commons",951,-4954},
    {"The Mystic Ward",945,-4663},{"The Forlorn Cavern",1094,-4633},
    {"Hall of Explorers",1244,-4681},{"Tinker Town",1264,-4827},
    {"The Military Ward",1210,-4962},{"The High Seat",1040,-4854},
    {"Deeprun Tram",1380,-4841},{"Gates of Ironforge",855,-5007},
}
-- Level bands and estimated fishing targets adapted from OpenMap 0.8.19.2
-- (Forever Levels/Fishing, MIT, see OpenMap-LICENSE.txt). Fishing = base + 95.
-- Fields: UI map, typical level range, fishing target, optional label anchor.
local regions={
    {1453,nil,75},{1454,nil,75},{1455,nil,75},{1456,nil,75},{1457,nil,75},{1458,nil,75},
    {1411,"1–10",25,.53,.57},{1412,"1–10",25,.47,.61},{1413,"10–25",75,.48,.49},
    {1416,"30–40",225},{1417,"30–40",225},{1418,"35–45"},{1419,"45–55"},
    {1420,"1–10",25,.49,.4},{1421,"10–20",75},{1422,"51–58",300},{1423,"53–60",425},
    {1424,"20–30",150},{1425,"40–50",300},{1426,"1–10",25,.44,.55},{1427,"45–50"},
    {1428,"50–58",425},{1429,"1–10",25,.52,.63},{1430,"55–60",425},{1431,"18–30",150},
    {1432,"10–20",75},{1433,"15–25",150},{1434,"30–45",225,.37,.43},{1435,"35–45",225},
    {1436,"10–20",75},{1437,"20–30",150},{1438,"1–10",25,.56,.49},{1439,"10–20",75,.41,.47},
    {1440,"18–30",150},{1441,"25–35",225},{1442,"15–27",150},{1443,"30–40",225},
    {1444,"40–50",300},{1445,"35–45",225},{1446,"40–50",300},{1447,"45–55",300},
    {1448,"48–55",300},{1449,"48–55",300},{1450,"55–60",300},{1451,"55–60",425},
    {1452,"55–60",425},{2548,"35–45"},{2521,"1–12"},{2482},{2652},
}
-- Local landmarks, in zone map fractions. Keep Zephras on its own chart.
local towns={
    {1429,"Goldshire",.425,.651},{1429,"Northshire Abbey",.49,.42},{1429,"Eastvale Logging Camp",.815,.664},
    {1436,"Sentinel Hill",.563,.492},{1431,"Darkshire",.74,.465},{1431,"Twilight Grove",.466,.385},
    {1433,"Lakeshire",.295,.443},{1434,"Booty Bay",.272,.773},{1434,"Grom'gol Base Camp",.322,.293},
    {1434,"Gurubashi Arena",.305,.475},{1432,"Thelsamar",.352,.482},{1426,"Kharanos",.466,.526},
    {1437,"Menethil Harbor",.105,.596},{1417,"Stromgarde Keep",.21,.65},{1424,"Southshore",.51,.58},
    {1424,"Tarren Mill",.62,.2},{1420,"Brill",.61,.52},{1420,"Scarlet Monastery",.827,.33},
    {1423,"Stratholme",.3,.12},{1425,"Seradane",.63,.2},{1411,"Razor Hill",.52,.43},
    {1411,"Sen'jin Village",.56,.75},{1412,"Bloodhoof Village",.47,.61},
    {1413,"The Crossroads",.515,.304},{1413,"Ratchet",.627,.373},{1413,"Camp Taurajo",.456,.59},
    {1438,"Dolanaar",.56,.6},{1439,"Auberdine",.366,.443},{1440,"Astranaar",.346,.488},
    {1440,"Splintertree Post",.73,.615},{1445,"Theramore",.667,.45},{1446,"Gadgetzan",.516,.285},
    {1452,"Everlook",.613,.38},{1451,"Cenarion Hold",.517,.387},{1450,"Nighthaven",.501,.372},
    {2521,"Valanaar Harbor",.5791,.8078},
}
local function lookup(id,x,y)
    local instance,v=C_Map.GetWorldPosFromMapPos(id,CreateVector2D(x,y))
    if v then return instance,v:GetXY() end
end
local function valid(x,y) return x and x>=0 and x<=1 and y>=0 and y<=1 end
local function searchKey(s)
    return (s:lower():gsub("[%s%p]",""))
end
-- Only resolve shortcuts to maps actually present in this client.
local aliases={sw=1453,stormwind=1453,org=1454,og=1454,["if"]=1455,tb=1456,
    darn=1457,uc=1458,stv=1434,wpl=1422,epl=1423,elwynn=1429,zephras=2521,shendralas=2652}
-- One missing, extra, replaced or transposed letter. Keep this out of
-- coordinate parsing and avoid splitting multibyte letters into bytes.
local function nearSpelling(a,b)
    if math.abs(#a-#b)>1 or b:find("[^a-z]") then return false end
    if #a>#b then a,b=b,a end
    local i=1
    while i<=#a and a:byte(i)==b:byte(i) do i=i+1 end
    if #a<#b then return a:sub(i)==b:sub(i+1) end
    if a:sub(i+1)==b:sub(i+1) then return true end
    return a:byte(i)==b:byte(i+1) and a:byte(i+1)==b:byte(i) and a:sub(i+2)==b:sub(i+2)
end
function app.NewAtlas(localPoint)
    local book={places={},byID={},byName={}}
    local function add(data,u,v,name,kind,region,x,y)
        if not app.onTerrain(data,u,v) then return end
        local list=book.places
        list[#list+1]={data=data,u=u,v=v,name=name,kind=kind,region=region,x=x,y=y}
    end
    local function region(row)
        local id,levels,fish,x,y=row[1],row[2],row[3],row[4],row[5]
        local info=C_Map.GetMapInfo(id)
        if not info or not info.name then return end
        local instance,n,w=lookup(id,0,0)
        local other,s,e=lookup(id,1,1)
        local data=id==1455 and atlas.forge or instance==0 and atlas.east or instance==1 and atlas.west or instance==atlas.isle.instance and atlas.isle
        if not data or other~=instance or not s or n==s or w==e then return end
        local r={id=id,name=info.name,levels=levels,fish=fish,data=data,n=n,w=w,dn=s-n,dw=e-w,
            city=id>=1453 and id<=1458}
        if levels then
            local low,high=levels:match("^(%d+)%D+(%d+)$")
            r.low,r.high=tonumber(low),tonumber(high)
        end
        book.byID[id],book.byName[info.name:lower()]=r,r
        local u,v=localPoint(data,n+(y or .5)*r.dn,w+(x or .5)*r.dw)
        if data==atlas.forge then
            local a,b=localPoint(atlas.east,-4850,-1070)
            add(atlas.east,a,b,r.name,"City",r)
            for _,d in ipairs(districts) do
                local i,j=localPoint(data,d[3],-d[2])
                add(data,i,j,d[1],"District",r)
            end
        else
            add(data,u,v,r.name,r.city and "City" or "Zone",r)
        end
    end
    function book:point(id,x,y)
        local r=self.byID[id]
        if r then return localPoint(r.data,r.n+y*r.dn,r.w+x*r.dw) end
    end
    function book:regionFor(name)
        local k=name:lower():gsub("%s+"," ")
        return self.byName[k] or self.byID[aliases[k] or tonumber(k:match("^#(%d+)$"))]
    end
    -- One waypoint per input. Parse only text, never invoke a pasted command.
    function book:coordinates(value,defaultID)
        if value:find("[\r\n]") then return end
        local s=value:match("^%s*(.-)%s*$"):gsub("^/[Ww][Aa][Yy]%s+","")
        local region,pair=s:match("^(.-)%s+(%d[%d%.]*[%s,].*)$")
        if s:match("^%d") then region,pair="",s end
        if not pair then return end
        local x,y,rest=pair:match("^(%d+%.?%d*)%s*,%s*(%d+%.?%d*)(.*)$")
        if not x then x,y,rest=pair:match("^(%d+%.?%d*)%s+(%d+%.?%d*)(.*)$") end
        if not x or (rest~="" and not rest:match("^%s")) then return end
        x,y=tonumber(x),tonumber(y)
        if not x or not y or x>100 or y>100 then return end
        local r
        if region=="" then r=self.byID[defaultID] else r=self:regionFor(region) end
        if not r then return end
        x,y=x/100,y/100
        local u,v=self:point(r.id,x,y)
        if not app.onTerrain(r.data,u,v) then return end
        return r,x,y,rest:match("^%s*(.-)%s*$")
    end
    function book:load()
        if self.loaded or not C_Map or not C_Map.GetWorldPosFromMapPos then return end
        for _,row in ipairs(regions) do pcall(region,row) end
        for _,t in ipairs(towns) do
            local r=self.byID[t[1]]
            if r then
                local u,v=self:point(t[1],t[3],t[4])
                add(r.data,u,v,t[2],"Landmark",r,t[3],t[4])
            end
        end
        self.loaded=next(self.byID)~=nil
    end
    -- Build on the first text search. Hundreds of area names stay out of
    -- the label loop and only the selected area is drawn on the terrain.
    local function indexAreas()
        local areas,known,cities={},{},{}
        local function register(p)
            p.key=searchKey(p.name)
            known[p.region.id.."/"..p.key]=p
            areas[#areas+1]=p
        end
        for _,p in ipairs(book.places) do
            if p.kind=="Landmark" then register(p)
            elseif p.kind=="City" then cities[searchKey(p.name)]=true end
        end
        for _,row in ipairs(app.subzones or {}) do
            local r=book.byID[row[1]]
            if r then
                local x,y=row[2]/10000,row[3]/10000
                local u,v=book:point(r.id,x,y)
                local english=searchKey(row[4])
                if app.onTerrain(r.data,u,v) then
                    for i=5,#row do
                        local name
                        if C_Map.GetAreaInfo then
                            local ok,s=pcall(C_Map.GetAreaInfo,row[i])
                            if ok and not (issecretvalue and issecretvalue(s)) and type(s)=="string" and s~="" then name=s end
                        end
                        if i==5 then name=name or row[4] end
                        if name then
                            local k=searchKey(name)
                            local existing=known[r.id.."/"..k] or i==5 and known[r.id.."/"..english]
                            if existing then
                                if i==5 and k~=existing.key then existing.alias=k end
                            elseif not cities[k] and not (i==5 and cities[english]) then
                                register({name=name,kind="Area",region=r,data=r.data,x=x,y=y,u=u,v=v,
                                    alias=i==5 and k~=english and english or nil})
                            end
                        end
                    end
                end
            end
        end
        return areas
    end
    local function scope(raw)
        local scoped,term
        for pos in raw:gmatch("()%s+") do
            local r=book:regionFor(raw:sub(1,pos-1))
            local tail=searchKey(raw:sub(pos+1))
            if r and tail~="" then scoped,term=r,tail end
        end
        return scoped,term
    end
    function book:searchAreas(raw,matches,focus)
        local q=searchKey(raw)
        if q=="" then return end
        self.areas=self.areas or indexAreas()
        local scoped,term=scope(raw)
        for _,p in ipairs(self.areas) do
            local k=p.key
            local part=scoped==p.region and k~=q and term or q
            local at=k:find(part,1,true)
            if not at and p.alias then k=p.alias;at=k:find(part,1,true) end
            if not at and part~=q then k=p.key;part=q;at=k:find(q,1,true) end
            if at and (p.kind=="Landmark" or #q>1) then
                local rank=k==part and 0 or at==1 and 1 or 2
                matches[#matches+1]={name=p.name,place=p,note=p.region.name,
                    rank=rank+(p.region.id==focus and 0 or .05)}
            end
        end
    end
    -- Called only after all regular providers have found nothing. Use
    -- the same localised places and region constraints as precise search.
    function book:suggest(raw,matches,focus)
        if raw:find("[%d/#]") or not self.areas then return end
        local scoped,term=scope(raw)
        local full=searchKey(raw)
        if #full<5 or #full>48 or full:find("[^a-z]") then return end
        local function consider(p)
            if scoped and scoped~=p.region then return end
            local region=p.kind=="City" or p.kind=="Zone"
            local q=region and full or term or full
            if #q<5 then return end
            local hit=nearSpelling(q,p.key or searchKey(p.name)) or p.alias and nearSpelling(q,p.alias)
            if not hit and p.name:find("^[Tt]he ") then
                hit=nearSpelling(q,(p.key or searchKey(p.name)):sub(4))
            end
            if region and not hit then
                for name,id in pairs(aliases) do
                    if id==p.region.id and #name>=5 and nearSpelling(q,name) then hit=true;break end
                end
            end
            if hit then
                matches[#matches+1]={name=p.name,place=p,note=region and p.kind or p.region.name,
                    rank=p.region.id==focus and 0 or 1}
            end
        end
        for _,p in ipairs(self.places) do if p.kind~="Landmark" then consider(p) end end
        for _,p in ipairs(self.areas) do consider(p) end
        return #matches>0
    end
    -- Resolve the continent first and descend into its city/zone when available.
    -- With no child hit, prefer the focused zone, then the nearest contained centre.
    function book:locate(data,n,w,preferred)
        local function coords(id)
            local r=self.byID[id]
            if r and r.data==data then
                local x,y=(w-r.w)/r.dw,(n-r.n)/r.dn
                if valid(x,y) then return r,x,y end
            end
        end
        if data==atlas.isle or data==atlas.forge then return coords(data.zone) end
        if C_Map.GetMapInfoAtPosition then
            local parent=data==atlas.east and 1415 or 1414
            local id,pos=C_Map.GetMapPosFromWorldPos(data.instance,CreateVector2D(n,w),parent)
            if id==parent and pos then
                local x,y=pos:GetXY()
                if valid(x,y) then
                    local child=C_Map.GetMapInfoAtPosition(id,x,y)
                    local r,u,v=coords(child and child.mapID)
                    if r then
                        local sub=C_Map.GetMapInfoAtPosition(r.id,u,v)
                        local city,a,b=coords(sub and sub.mapID)
                        if city and city.city then return city,a,b end
                        -- Only a confirmed child can use the continent's hover art.
                        return r,u,v,nil,id,x,y
                    end
                end
            end
        end
        local focus,x,y=coords(preferred)
        if focus then return focus,x,y,true end
        local best,a,b,dist
        for _,row in ipairs(regions) do
            local r,u,v=coords(row[1])
            if r then
                local d=(u-.5)^2+(v-.5)^2+(r.city and 0 or .5)
                if not dist or d<dist then best,a,b,dist=r,u,v,d end
            end
        end
        return best,a,b,true
    end
    return book
end

-- The native shape is flat. Anchor it at the terrain under its centre
-- and fade it before close zoom. Reuse one texture below routes and labels.
function app.NewZoneGlow(view,actions)
    local glow={}
    local tex,zone,layers,cx,cy,scale,W,H,lastX,lastY
    local function number(v)
        return not (issecretvalue and issecretvalue(v)) and type(v)=="number" and v==v
    end
    local function place(part,parent,x,y)
        local file,name,tx,ty,w,h,l,t=C_Map.GetMapHighlightInfoAtPosition(parent,x,y)
        if not (number(w) and number(h) and number(l) and number(t)
            and w>0 and w<=1 and h>0 and h<=1 and x>=l and x<=l+w and y>=t and y<=t+h) then return end
        local data=part.data
        local id,n,a=lookup(parent,0,0)
        local other,s,b=lookup(parent,1,1)
        if id~=data.instance or other~=id or not (number(n) and number(a) and number(s) and number(b)) then return end
        local u,v=actions.localPoint(data,n,a)
        local right,bottom=actions.localPoint(data,s,b)
        local du,dv=right-u,bottom-v
        local width=du*w*part.width*scale
        local height=dv*h*part.width*scale*math.cos(data.angle)
        local coverage=math.max(width/W,height/H)
        if width<3 or height<3 or coverage>=1 then return end
        local px,py=actions.image(part,u+du*(l+w*.5),v+dv*(t+h*.5))
        if not tex then
            tex=view:CreateTexture(nil,"ARTWORK",nil,4)
            tex:Hide()
            tex:SetBlendMode("ADD")
            tex:SetVertexColor(1,.85,.52)
        end
        if not (issecretvalue and issecretvalue(name)) and type(name)=="string" and name~="" then
            tex:SetAtlas(name,false)
        elseif number(file) and file>0 and number(tx) and number(ty) and valid(tx,ty) and tx>0 and ty>0 then
            if tex:SetTexture(file)==false then return end
            tex:SetTexCoord(0,tx,0,ty)
        else return end
        tex:ClearAllPoints()
        tex:SetSize(width,height)
        tex:SetPoint("CENTER",view,"CENTER",(px-cx)*scale,(cy-py)*scale)
        tex:SetAlpha(.30*math.min(1,(1-coverage)/.45))
        tex:Show()
    end
    function glow:target()
        if zone and tex and tex:IsShown() then return zone end
    end
    function glow:clear()
        if zone and tex then tex:Hide() end
        zone=nil
    end
    function glow:camera(parts,x,y,z,width,height)
        if layers~=parts or cx~=x or cy~=y or scale~=z or W~=width or H~=height then
            self:clear()
            layers,cx,cy,scale,W,H=parts,x,y,z,width,height
        end
    end
    function glow:focus(r,parent,x,y)
        if not r or r.city or not parent or not layers or not C_Map or not C_Map.GetMapHighlightInfoAtPosition
            or actions.setting("zoneHighlight",true)==false then return self:clear() end
        -- A clipped camera can leave the cursor outside the highlight
        -- on the first sample. Retry a miss only after the pointer moves.
        if zone==r and ((tex and tex:IsShown()) or (x==lastX and y==lastY)) then return end
        lastX,lastY=x,y
        self:clear()
        for _,part in ipairs(layers) do
            if part.data==r.data then
                zone=r
                if not pcall(place,part,parent,x,y) and tex then tex:Hide() end
                return
            end
        end
    end
    return glow
end
