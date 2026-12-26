-- Character exploration is read on demand. No saved progress, login scan,
-- or polling. Only visible rows, requested zones and visible fog need reads.
local _,app=...
local zones=app.exploreZones
if not zones then return end
local fmt,abs=string.format,math.abs
local function public(v)
    return not (issecretvalue and issecretvalue(v))
end
local function earned(id)
    if not GetAchievementInfo then return end
    local ok,_,_,_,done,_,_,_,_,_,_,_,_,mine=pcall(GetAchievementInfo,id)
    return ok and public(done) and public(mine) and done==true and mine==true
end
local function exploredAt(id,source)
    local at=C_MapExplorationInfo.GetExploredAreaIDsAtPosition
    if not at or not CreateVector2D then return end
    local ids=at(id,CreateVector2D(source[2]/10000,source[3]/10000))
    if not public(ids) then error("unavailable area IDs") end
    if type(ids)~="table" then return end
    for _,value in ipairs(ids) do
        if not public(value) then error("unavailable area ID") end
        for i=5,#source do if value==source[i] then return true end end
    end
end
local function measure(id)
    local z=zones[id]
    local remaining={}
    if earned(z.achievement) then return remaining end
    local api=C_MapExplorationInfo
    if not api or not api.GetExploredMapTextures then return end
    local list=api.GetExploredMapTextures(id)
    if not public(list) then return end
    -- A zone with no revealed overlays can return nil. Use area probes
    -- for the visual estimate only, without claiming a discovery count.
    local estimate=list==nil
    if estimate then list={} end
    if type(list)~="table" then return end
    -- Forever can substitute newer map art. Prefer exact rectangles, then
    -- assign each unmatched overlay to at most one nearby top-left corner.
    local found={}
    for _,t in ipairs(list) do
        if not public(t) or type(t)~="table" then return end
        local x,y=t.offsetX,t.offsetY
        if not public(x) or not public(y) or type(x)~="number" or type(y)~="number" then return end
        if not public(t.textureWidth) or not public(t.textureHeight) then return end
        local choice,best
        for _,p in ipairs(z) do
            local dx,dy=abs(x-p[4]),abs(y-p[5])
            if dx==0 and dy==0 and t.textureWidth==p[2] and t.textureHeight==p[3] then
                choice=p;break
            end
            local d=dx*dx+dy*dy
            if dx<=8 and dy<=8 and (not best or d<best) then choice,best=p,d end
        end
        if choice then found[choice]=true end
    end
    for _,p in ipairs(z) do
        if not found[p] and not exploredAt(id,app.subzones[p[1]]) then
            remaining[#remaining+1]=p
        end
    end
    if estimate then remaining.estimated=true end
    return remaining
end
local function areaName(source)
    if C_Map.GetAreaInfo then
        local ok,name=pcall(C_Map.GetAreaInfo,source[5])
        if ok and public(name) and type(name)=="string" and name~="" then return name end
    end
    return source[4]
end
local digits={}
local alphabet="ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"
for i=1,64 do digits[alphabet:byte(i)]=i-1 end
local function decode(s,i)
    return (digits[s:byte(i)]*64+digits[s:byte(i+1)])*1.25/4095-.125
end
-- Slice the same projected loops used by the gold preview. A vertical strip
-- starts at each vertex X. Even/odd pairs handle islands and interior holes.
-- The result stays in chart coordinates as the camera moves.
local min,max=math.min,math.max
local function project(r,piece,book,actions)
    local edges={}
    for loop in piece[6]:gmatch("%S+") do
        local first=#edges+1
        for i=1,#loop,4 do
            local u,v=book:point(r.id,decode(loop,i),decode(loop,i+2))
            edges[#edges+1]={u,actions.surface(r.data,u,v)}
        end
        edges[#edges+1]=edges[first]
        edges[#edges+1]=false
    end
    return edges
end
local function slice(edges,coalesce)
    local xs,segments,quads={},{},{}
    local prev
    for _,p in ipairs(edges) do
        if prev and p and prev[1]~=p[1] then
            local a,b=prev,p
            if a[1]>b[1] then a,b=b,a end
            segments[#segments+1]={a[1],a[2],b[1],(b[2]-a[2])/(b[1]-a[1])}
            xs[#xs+1]=a[1]
            xs[#xs+1]=b[1]
        end
        prev=p
    end
    table.sort(xs)
    table.sort(segments,function(a,b) return a[1]<b[1] end)
    local index,active=1,{}
    local function topFirst(a,b) return a[1]+a[2]<b[1]+b[2] end
    for i=2,#xs do
        local x,X=xs[i-1],xs[i]
        if X>x then
            local cuts={}
            while segments[index] and segments[index][1]<=x do
                active[#active+1]=segments[index]
                index=index+1
            end
            for j=#active,1,-1 do
                if active[j][3]<=x then table.remove(active,j) end
            end
            for _,s in ipairs(active) do
                if s[1]<=x and s[3]>=X then
                    cuts[#cuts+1]={s[2]+(x-s[1])*s[4],s[2]+(X-s[1])*s[4],s}
                end
            end
            table.sort(cuts,topFirst)
            for j=2,#cuts,2 do
                local a,b=cuts[j-1],cuts[j]
                local l,r=min(a[1],b[1]),min(a[2],b[2])
                local L,R=max(a[1],b[1]),max(a[2],b[2])
                -- A vertex on a distant island needn't split the mainland.
                -- Extend a strip while both of its bounding edges are unchanged.
                local edge=a[3]
                local q=coalesce and edge.last
                if q and q[2]==x and edge.bottom==b[3] then
                    q[2],q[5],q[6]=X,r,R
                    q[7],q[8]=min(q[3],r),max(q[4],R)
                else
                    q={x,X,l,L,r,R,min(l,r),max(L,R)}
                    quads[#quads+1]=q
                    if coalesce then edge.last,edge.bottom=q,b[3] end
                end
            end
        end
    end
    return quads
end
-- Shared by exploration fog and the quest overlay.
app.sliceArea=slice
function app.placeAreaBand(tex,view,q,span,left,top)
    local y,Y=q[7],q[8]
    tex:ClearAllPoints()
    tex:SetPoint("TOPLEFT",view,"CENTER",left+q[1]*span,-top-y*span)
    tex:SetSize((q[2]-q[1])*span,(Y-y)*span)
    tex:SetVertexOffset(1,0,(y-q[3])*span)
    tex:SetVertexOffset(2,0,(Y-q[4])*span)
    tex:SetVertexOffset(3,0,(y-q[5])*span)
    tex:SetVertexOffset(4,0,(Y-q[6])*span)
end
-- Some adjacent discovery outlines overlap. Draw their union so an area
-- covered by two shapes receives exactly the same tint as its neighbors.
local function merged(input)
    if #input<2 then return input end
    table.sort(input,function(a,b) return a[1]<b[1] end)
    local result,active,last={},{},{}
    local function at(q,edge,x)
        return q[edge]+(q[edge+2]-q[edge])*(x-q[1])/(q[2]-q[1])
    end
    local function emit(a,b,x,X)
        local q=last[a]
        if q and q[2]==x and q.bottom==b then
            q[2],q[5],q[6]=X,at(a,3,X),at(b,4,X)
        else
            q={x,X,at(a,3,x),at(b,4,x),at(a,3,X),at(b,4,X),bottom=b}
            result[#result+1]=q
            last[a]=q
        end
        q[7],q[8]=min(q[3],q[5]),max(q[4],q[6])
    end
    local mid
    local function above(a,b) return at(a,3,mid)<at(b,3,mid) end
    local function combine(x,X)
        if X-x<1e-10 then return end
        mid=(x+X)*.5
        table.sort(active,above)
        local a,b=active[1],active[1]
        for j=2,#active do
            local q=active[j]
            if at(q,3,mid)>at(b,4,mid) then
                emit(a,b,x,X)
                a,b=q,q
            elseif at(q,4,mid)>at(b,4,mid) then b=q end
        end
        emit(a,b,x,X)
    end
    local i,x=1,input[1][1]
    while x do
        for j=#active,1,-1 do
            if active[j][2]<=x then table.remove(active,j) end
        end
        while input[i] and input[i][1]<=x do
            active[#active+1]=input[i]
            i=i+1
        end
        local X=input[i] and input[i][1]
        for _,q in ipairs(active) do X=min(X or q[2],q[2]) end
        if #active>0 then
            -- Boundaries can swap order between vertices. Split there too.
            local splits
            for j=2,#active do
                local a=active[j]
                for k=1,j-1 do
                    local b=active[k]
                    if a[7]<b[8] and b[7]<a[8] then
                        for s=3,4 do for t=3,4 do
                            local l,r=at(a,s,x)-at(b,t,x),at(a,s,X)-at(b,t,X)
                            if l*r<0 then
                                splits=splits or {}
                                splits[#splits+1]=x+(X-x)*l/(l-r)
                            end
                        end end
                    end
                end
            end
            if splits then
                table.sort(splits)
                for _,p in ipairs(splits) do combine(x,p);x=p end
            end
            combine(x,X)
        end
        x=X
    end
    for _,q in ipairs(result) do q.bottom=nil end
    return result
end
-- Trace only the exposed sides of the union. Vertical cuts shared by
-- neighboring strips cancel, so the fade never runs through the middle.
local function outline(quads)
    local points,edges,columns={},{},{}
    local function point(x,y)
        local key=fmt("%.10f:%.10f",x,y)
        if not points[key] then points[key]={x,y,0,0} end
        return points[key]
    end
    local function edge(x,y,u,v)
        local dx,dy=u-x,v-y
        local len=math.sqrt(dx*dx+dy*dy)
        if len<1e-10 then return end
        local a,b=point(x,y),point(u,v)
        local nx,ny=dy/len,-dx/len
        a[3],a[4]=a[3]+nx,a[4]+ny
        b[3],b[4]=b[3]+nx,b[4]+ny
        edges[#edges+1]={a,b}
    end
    local function side(x,y,Y,sign)
        local c=columns[x] or {}
        columns[x]=c
        c[#c+1]={y,sign}
        c[#c+1]={Y,-sign}
    end
    for _,q in ipairs(quads) do
        edge(q[1],q[3],q[2],q[5])
        edge(q[2],q[6],q[1],q[4])
        side(q[1],q[3],q[4],-1)
        side(q[2],q[5],q[6],1)
    end
    local function above(a,b) return a[1]<b[1] end
    for x,c in pairs(columns) do
        table.sort(c,above)
        local last,count=nil,0
        for _,event in ipairs(c) do
            local y=event[1]
            if count>0 then edge(x,last,x,y)
            elseif count<0 then edge(x,y,x,last) end
            last,count=y,count+event[2]
        end
    end
    -- Share one bounded offset at each corner to join adjacent fades.
    for _,p in pairs(points) do
        local k=2/max(1,p[3]^2+p[4]^2)
        p[3],p[4]=p[3]*k,p[4]*k
    end
    return edges
end
-- Land spans sampled from the matching BazMapSD overview tiles at 10 cells per terrain tile.
local shores={
    east={width=200,rows={{}, {}, {}, {}, {}, {}, {147,151}, {144,155}, {143,155}, {141,157}, {132,159}, {129,159},
        {120,124,129,162}, {119,125,128,163}, {119,167}, {119,168}, {117,170}, {116,172}, {115,176}, {110,179}, {108,179}, {105,180}, {105,181}, {101,181},
        {96,181}, {93,182}, {90,185}, {90,187}, {86,189}, {85,189}, {83,189}, {51,53,60,61,79,190}, {50,54,56,61,78,191}, {49,65,69,75,78,192}, {46,191}, {44,191},
        {44,191}, {44,189}, {43,188}, {28,37,43,188}, {28,38,43,188}, {28,39,42,188}, {25,187}, {21,187}, {19,187}, {18,187}, {18,187}, {18,187},
        {16,187}, {15,187}, {15,187}, {15,186}, {15,186}, {15,187}, {16,188}, {18,188}, {18,188}, {18,188}, {18,188}, {19,188},
        {21,187}, {22,187}, {24,25,26,187}, {27,187}, {30,186}, {30,182}, {30,179}, {31,175,178,179}, {33,174}, {33,170}, {33,167}, {34,165},
        {34,163}, {33,163}, {33,163}, {33,162}, {33,162}, {33,162}, {33,161}, {33,160}, {33,160}, {33,160}, {33,160}, {33,160},
        {34,162}, {35,159,161,162}, {35,158}, {35,157}, {35,157}, {37,158}, {18,19,37,158}, {18,23,35,158}, {18,23,33,158}, {18,19,21,23,33,158}, {18,19,25,30,33,159}, {18,21,25,30,33,157},
        {17,20,24,30,32,156}, {17,18,22,154}, {21,154}, {20,154}, {19,153}, {19,153}, {19,76,84,153}, {18,55,57,64,67,69,71,73,84,151}, {17,54,57,64,86,151}, {17,54,57,63,86,151}, {16,54,57,62,89,151}, {16,54,57,62,89,151},
        {16,54,90,150}, {15,55,90,150}, {15,60,90,151}, {15,60,91,151}, {18,60,95,151}, {18,61,95,150}, {18,61,96,150}, {17,62,96,150}, {17,62,99,149}, {19,62,99,145}, {20,62,100,102,104,145}, {21,62,100,101,104,145},
        {23,50,52,62,104,145}, {26,50,54,57,104,144}, {26,50,54,57,103,142}, {26,50,101,142}, {26,50,101,146}, {26,29,33,36,39,50,100,147}, {33,36,41,50,98,148}, {42,50,93,148}, {42,51,91,151}, {42,45,49,52,88,151}, {42,45,88,152}, {87,153},
        {86,153}, {87,154}, {87,155}, {87,155}, {86,155}, {86,155}, {85,156}, {85,156}, {85,156}, {80,82,83,158}, {79,158}, {79,159},
        {80,159}, {81,159}, {81,159}, {81,160}, {81,83,85,161}, {85,162}, {62,66,84,162}, {57,69,81,163}, {54,72,76,163}, {40,47,53,165}, {38,47,50,166}, {34,170},
        {33,172}, {32,172}, {31,172}, {31,173}, {31,174}, {31,174}, {31,174}, {31,174}, {32,173}, {32,173}, {33,173}, {33,172},
        {33,171}, {34,170}, {35,169}, {36,169}, {38,167}, {38,167}, {39,166}, {39,165}, {40,165}, {40,165}, {41,164}, {43,163},
        {43,163}, {43,163}, {43,162}, {44,162}, {44,160}, {45,160}, {45,160}, {45,160}, {44,160}, {44,163,165,167}, {43,170}, {44,170},
        {45,170}, {46,170}, {47,172}, {48,172}, {49,172}, {51,174}, {53,181}, {55,183}, {56,183}, {56,183}, {56,187}, {56,189},
        {51,189}, {45,189}, {44,188}, {41,188}, {40,188}, {40,189}, {40,189}, {40,188}, {39,184}, {39,184}, {38,183}, {38,41,44,180},
        {44,179}, {44,179}, {43,179}, {44,178}, {44,178}, {44,177}, {44,176}, {44,176}, {45,176}, {46,176}, {46,177}, {46,177},
        {46,178}, {47,175}, {47,170,171,174}, {47,169}, {47,169}, {49,168}, {49,167}, {49,157,159,167}, {49,157}, {49,156}, {41,153}, {40,153},
        {39,154}, {35,154}, {35,154}, {35,154}, {34,153,155,156}, {33,153}, {33,155}, {32,155}, {31,154}, {30,154}, {30,154}, {29,156},
        {28,156}, {29,156}, {29,154}, {29,154}, {29,154}, {29,152}, {28,151}, {28,151}, {28,153}, {29,154}, {29,150,153,154}, {30,150},
        {30,144,146,150}, {30,143,146,150}, {30,142}, {31,142}, {31,142}, {32,144}, {34,144}, {40,144}, {42,145}, {43,47,49,145}, {44,47,49,145}, {44,48,51,145},
        {44,48,52,145}, {44,47,53,145}, {45,46,53,145}, {52,145}, {51,58,62,145}, {51,56,63,144}, {53,56,63,143}, {62,141}, {62,141}, {63,141}, {65,139}, {66,134},
        {66,133}, {65,132}, {63,128}, {59,125}, {59,121}, {60,119}, {6,8,17,21,60,117}, {5,8,16,22,60,113}, {5,8,13,24,60,112}, {5,8,10,11,13,27,56,57,60,108}, {5,30,55,108}, {5,30,55,104},
        {5,30,55,99}, {6,26,54,98}, {7,12,14,24,54,83,86,95}, {7,8,10,11,14,22,54,83,86,94}, {16,22,54,80,90,92}, {16,22,57,79}, {17,22,57,79}, {18,20,56,78}, {56,78}, {56,75}, {57,74}, {59,74},
        {59,74}, {56,73}, {55,73}, {56,71}, {56,70}, {56,70,72,77}, {56,80}, {57,80}, {57,80}, {58,80}, {58,80}, {58,80},
        {58,79}, {61,79}, {63,79}, {63,66,68,70}, {65,66}, {}, {}, {}, {}, {}, {}, {},
        {}, {}, {}, {},
    }},
    west={width=260,rows={{}, {}, {}, {}, {}, {}, {}, {}, {}, {}, {}, {},
        {}, {}, {}, {}, {}, {}, {}, {}, {}, {}, {}, {},
        {}, {}, {}, {}, {}, {}, {}, {}, {}, {}, {}, {},
        {}, {60,77}, {58,88}, {57,90}, {57,91}, {56,92}, {56,95}, {53,96}, {53,96}, {52,99}, {51,99}, {48,99},
        {48,99}, {47,102}, {47,102}, {47,101}, {47,101}, {46,101}, {46,101,104,106}, {45,101,104,107}, {45,108}, {45,107}, {45,107}, {45,106},
        {45,103}, {45,103}, {43,108}, {42,109}, {42,109}, {42,107}, {40,107}, {41,107}, {43,108}, {43,109}, {43,109}, {45,108},
        {45,108}, {45,107}, {45,107}, {45,108}, {42,106}, {42,106}, {42,106}, {42,103}, {42,45,48,103}, {42,45,49,102,171,177}, {43,45,51,102,168,182}, {50,102,167,182},
        {49,102,160,162,165,183}, {50,89,91,104,158,183}, {51,89,92,103,154,187}, {52,90,93,97,99,103,147,187}, {52,91,94,97,101,103,147,188}, {52,55,58,92,95,98,101,103,140,191}, {59,68,73,85,89,91,138,196}, {60,67,74,85,136,197}, {135,197}, {134,197}, {131,199}, {129,201},
        {124,210}, {124,210}, {121,212}, {119,212}, {115,212}, {114,213}, {114,214}, {111,214}, {110,214}, {110,214}, {103,104,107,108,110,213}, {97,98,103,104,106,108,110,212},
        {97,104,106,211}, {96,210}, {95,210}, {95,210}, {95,210}, {95,209}, {90,91,95,209}, {90,93,95,209}, {90,208}, {90,207}, {90,206}, {90,206},
        {84,86,89,206}, {84,87,89,206}, {84,207}, {84,208}, {83,210}, {84,210}, {85,211}, {87,211}, {87,211}, {88,212}, {89,212}, {89,212},
        {87,212}, {85,212}, {85,211}, {86,211}, {87,211}, {87,210}, {82,210}, {82,210}, {84,209}, {84,207}, {84,205}, {83,205},
        {82,205}, {81,203}, {81,203,206,207,231,235}, {82,83,87,207,212,213,222,236}, {87,206,209,238}, {87,240}, {84,85,87,242}, {84,245}, {82,245}, {82,246}, {82,247}, {82,247},
        {82,247}, {81,247}, {79,248}, {78,248}, {77,248}, {73,242,243,249}, {73,221,226,241,243,249}, {73,221,228,240,243,248}, {73,219,229,239}, {80,219,230,239}, {80,219,231,239}, {81,219,230,239},
        {81,218,229,238}, {80,216,232,238}, {80,216}, {77,218}, {77,218}, {78,218}, {78,220}, {62,65,75,221}, {55,56,58,69,72,222}, {52,69,71,222}, {51,222}, {47,222},
        {44,224}, {44,227}, {44,227}, {43,227}, {43,232}, {42,232}, {42,232}, {42,233}, {43,235}, {43,235}, {43,235}, {44,235},
        {45,235}, {46,236}, {47,236}, {47,205,207,230}, {49,205,209,212,220,226}, {49,204,220,225}, {50,200,220,225}, {51,198,221,225}, {52,196}, {53,195}, {53,195}, {53,195},
        {53,195}, {53,195}, {54,195}, {54,195}, {55,195}, {56,196}, {57,196}, {57,197}, {57,197}, {57,197}, {57,197}, {56,197},
        {56,197}, {54,197}, {54,197}, {54,197}, {54,197}, {54,197}, {54,197}, {55,197}, {56,197}, {43,46,56,197}, {43,47,58,200}, {43,47,58,199},
        {43,47,57,197}, {43,45,56,197,200,201}, {55,202}, {53,202}, {56,200}, {54,200}, {52,200}, {51,200}, {51,200}, {51,200}, {50,200}, {49,198},
        {47,198,202,207}, {44,197,202,208}, {44,197,200,209}, {43,197,199,208}, {42,173,176,197,199,207}, {42,172,176,207}, {41,172,176,207}, {40,172,176,192,194,207}, {40,172,181,192,194,207}, {40,172,184,189,195,207}, {40,174,195,207}, {40,177,194,207},
        {40,177,194,206}, {40,176,195,201}, {40,176,197,201}, {39,176,197,202}, {39,183,197,202}, {39,183,197,202}, {38,175,179,183}, {38,174}, {38,39,41,174}, {41,172}, {40,172}, {40,172,173,175},
        {39,175}, {39,175}, {38,181}, {38,182}, {39,184,190,195}, {39,184,190,196}, {39,184,190,197}, {39,184,188,198}, {39,184,188,198}, {39,185,188,198}, {39,182,187,198}, {38,182,188,198},
        {38,181,188,197}, {39,181,190,196}, {39,183}, {39,183}, {38,183}, {38,182}, {38,181}, {38,181}, {38,181}, {39,182}, {39,183}, {39,183},
        {39,185}, {39,190}, {39,190}, {40,190}, {40,190}, {39,190}, {39,190}, {40,191}, {42,45,47,188}, {49,188}, {38,39,50,188}, {31,34,37,42,52,190},
        {29,42,54,191}, {28,42,54,191}, {29,42,54,191}, {29,42,54,191}, {29,43,54,191}, {29,43,54,191}, {28,43,54,192}, {28,43,55,192}, {29,42,56,191}, {29,43,57,191}, {29,43,57,191}, {29,42,55,191},
        {29,42,55,192}, {27,28,57,192}, {26,28,57,192}, {28,35,38,41,57,192}, {28,43,57,193}, {27,43,56,193}, {26,43,56,192}, {26,43,56,192}, {28,45,56,191}, {28,46,56,191}, {28,46,56,191}, {28,46,56,189},
        {28,45,56,189}, {28,45,56,189}, {29,45,55,191}, {29,46,53,191}, {29,46,53,191}, {28,47,53,192}, {28,46,54,192}, {29,46,54,193}, {29,46,54,193}, {29,46,54,192}, {29,46,54,192}, {30,47,55,192},
        {30,47,55,192}, {31,46,56,191}, {31,46,56,191}, {31,45,56,192}, {32,44,55,192}, {33,41,55,192}, {54,192}, {54,193}, {54,193}, {53,193}, {53,193}, {53,193},
        {53,193}, {53,193}, {52,193}, {51,193}, {51,193}, {51,193}, {51,196}, {51,196}, {51,197}, {51,198}, {49,200}, {49,203},
        {47,203}, {47,202}, {47,202}, {47,201}, {47,201}, {47,200}, {47,199}, {47,196}, {47,195}, {49,193}, {51,191}, {52,190},
        {52,189}, {50,190}, {49,190}, {48,188}, {48,187}, {47,187}, {47,187}, {46,187}, {45,187}, {45,186}, {45,119,121,186}, {46,117,124,185},
        {47,116,124,184}, {47,111,130,183}, {48,108,132,183}, {48,108,134,184}, {49,108,136,137,140,184}, {49,107,141,184}, {49,107,142,160,163,183}, {49,106,149,160,166,183}, {49,106,156,160,166,182}, {49,106,166,182}, {51,104,166,181}, {51,103,167,181},
        {51,103,168,178}, {51,103,169,177}, {52,102,171,177}, {53,102,173,174}, {53,101}, {52,101}, {52,100}, {52,99}, {52,66,75,93}, {52,64,77,92}, {52,54,57,63,78,91}, {83,89},
        {84,87}, {}, {}, {}, {189,190}, {187,191}, {186,192}, {185,191}, {185,191}, {186,191}, {187,189}, {188,189},
        {188,192}, {187,192}, {186,192}, {185,192}, {185,190}, {185,187}, {}, {}, {}, {}, {}, {},
        {}, {}, {}, {}, {}, {}, {}, {}, {}, {}, {}, {},
        {}, {}, {}, {}, {}, {}, {}, {}, {}, {}, {}, {},
        {}, {}, {}, {},
    }},
    isle={width=70,rows={{}, {}, {}, {}, {}, {}, {}, {}, {}, {}, {}, {30,31},
        {30,31}, {30,31}, {29,32}, {23,24,28,32}, {16,34}, {15,34}, {14,35}, {13,35}, {12,36,41,42}, {12,36,40,43}, {12,37,39,44,53,54}, {11,37,39,44,52,54},
        {11,37,38,54}, {11,53}, {10,53}, {10,54}, {10,54}, {11,55}, {11,55}, {11,56}, {12,56}, {12,56}, {11,56}, {11,55},
        {11,55,57,60}, {11,54,58,60}, {11,53}, {11,53}, {12,54}, {12,54}, {12,55}, {13,55}, {13,55}, {13,56}, {14,55}, {14,55},
        {14,55}, {16,56}, {20,56,58,60}, {20,56,58,60}, {21,57,58,59}, {21,57}, {22,56}, {23,56}, {23,55}, {23,55}, {23,54}, {23,53},
        {24,39,40,53}, {25,39,41,43,44,52}, {26,39,43,44,46,53}, {26,39,41,46,50,53}, {26,37,41,46,50,53}, {27,37,40,47}, {29,32,40,47}, {}, {}, {}, {}, {},
        {}, {}, {}, {}, {}, {}, {}, {},
    }},
}
-- The discovery outlines don't tile a continent. Give every land cell
-- one owner, starting with actual projected discovery polygons and growing
-- into unassigned terrain. The original outlines still drive the gold preview.
local function coverage(data,shore,book,actions)
    local n=shore.width
    local stride=n+2
    local cells,queue,ids={},{},{}
    for y,row in ipairs(shore.rows) do
        for i=1,#row,2 do
            for x=row[i]+1,row[i+1] do cells[y*stride+x]=false end
        end
    end
    local function seed(k,p)
        if cells[k]==false then
            cells[k]=p
            queue[#queue+1]=k
        end
    end
    for id in pairs(zones) do
        if book.byID[id] and book.byID[id].data==data then ids[#ids+1]=id end
    end
    table.sort(ids)
    for _,id in ipairs(ids) do
        local r=book.byID[id]
        for _,p in ipairs(zones[id]) do
            for _,q in ipairs(slice(project(r,p,book,actions))) do
                for x=max(1,math.ceil(n*q[1]+.5)),min(n,math.floor(n*q[2]+.5)) do
                    local f=((x-.5)/n-q[1])/(q[2]-q[1])
                    local a=q[3]+f*(q[5]-q[3])
                    local b=q[4]+f*(q[6]-q[4])
                    for y=math.ceil(a*n+.5),math.floor(b*n+.5) do seed(y*stride+x,p) end
                end
            end
        end
    end
    local i=1
    while i<=#queue do
        local k=queue[i]
        local p=cells[k]
        seed(k-1,p);seed(k+1,p);seed(k-stride,p);seed(k+stride,p)
        i=i+1
    end
    return {cells=cells,ids=ids,shore=shore}
end

-- Drop grid stair steps before fitting curves. Keep points where the
-- coastline deviates from the chord by more than about one cell.
local function simplify(loop,n)
    local result={}
    local function section(i,j)
        local a,b=loop[i],loop[j]
        local dx,dy=b[1]-a[1],b[2]-a[2]
        local length=dx*dx+dy*dy
        local best,split=(1.15/n)^2
        for k=i+1,j-1 do
            local x,y=loop[k][1]-a[1],loop[k][2]-a[2]
            local t=length>0 and min(1,max(0,(x*dx+y*dy)/length)) or 0
            local d=(x-t*dx)^2+(y-t*dy)^2
            if d>best then best,split=d,k end
        end
        if split then section(i,split);section(split,j)
        else result[#result+1]=a end
    end
    local count=#loop
    loop[count+1]=loop[1]
    for i=0,3 do section(1+math.floor(count*i/4),1+math.floor(count*(i+1)/4)) end
    return result
end
local function curvedEdges(path)
    local edges={}
    local prev
    for _,p in ipairs(path) do
        if p and prev then
            local x,y=p[1]-prev[1],p[2]-prev[2]
            local len=math.sqrt(x*x+y*y)
            if len>1e-10 then
                local nx,ny=y/len,-x/len
                prev[3],prev[4]=(prev[3] or 0)+nx,(prev[4] or 0)+ny
                p[3],p[4]=(p[3] or 0)+nx,(p[4] or 0)+ny
                edges[#edges+1]={prev,p}
            end
        end
        prev=p
    end
    for _,edge in ipairs(edges) do
        local p=edge[1]
        local k=2/max(1,p[3]^2+p[4]^2)
        p[3],p[4]=p[3]*k,p[4]*k
    end
    return edges
end
-- Follow the perimeter of the shaded cells. Smooth closed contours before
-- slicing, so the solid region and the feather share exactly the same curve.
local function contour(grid,hidden)
    local n=grid.shore.width
    local stride=n+2
    local cells=grid.cells
    local nextEdge,branch={},{}
    local function link(a,b)
        if nextEdge[a] then branch[a]=b else nextEdge[a]=b end
    end
    for y,row in ipairs(grid.shore.rows) do
        for i=1,#row,2 do
            for x=row[i]+1,row[i+1] do
                local k=y*stride+x
                if hidden[cells[k]] then
                    if not hidden[cells[k-stride]] then link(k,k+1) end
                    if not hidden[cells[k+1]] then link(k+1,k+1+stride) end
                    if not hidden[cells[k+stride]] then link(k+1+stride,k+stride) end
                    if not hidden[cells[k-1]] then link(k+stride,k) end
                end
            end
        end
    end
    local path={}
    for start in pairs(nextEdge) do
        while nextEdge[start] do
            local loop,k={},start
            repeat
                loop[#loop+1]={(k%stride-1)/n,(math.floor(k/stride)-1)/n}
                local dest=nextEdge[k]
                nextEdge[k],branch[k]=branch[k],nil
                k=dest
            until k==start
            local knots=simplify(loop,n)
            local steps=#knots
            local first=#path+1
            for i,b in ipairs(knots) do
                local a,c=knots[(i-2)%steps+1],knots[i%steps+1]
                -- Cap the corner radius so long straight coasts stay put.
                local u=min(.49,3.5/(n*max(1e-10,abs(a[1]-b[1]),abs(a[2]-b[2]))))
                local v=min(.49,3.5/(n*max(1e-10,abs(c[1]-b[1]),abs(c[2]-b[2]))))
                for j=0,3 do
                    local t=j/3
                    local f,g=u*(1-t)^2,v*t^2
                    path[#path+1]={a[1]*f+b[1]*(1-f-g)+c[1]*g,a[2]*f+b[2]*(1-f-g)+c[2]*g}
                end
            end
            path[#path+1]=path[first]
            path[#path+1]=false
        end
    end
    local strips=slice(path,true)
    strips.edges=curvedEdges(path)
    return strips
end
local tints={night={.035,.085,.235},sepia={.35,.18,.055},blue={.06,.31,.54},violet={.34,.14,.47}}
local function newFog(view,book,actions,remaining)
    local pool,meshes,rects={},{},{}
    local combined={}
    local function bands(r,pieces)
        -- Keep only the last mesh per zone. Exploration events invalidate
        -- the API reads, but most visible zones still have the same pieces.
        local prior=combined[r]
        if prior and #prior.pieces==#pieces then
            local same=true
            for i,p in ipairs(pieces) do
                if prior.pieces[i]~=p then same=false;break end
            end
            if same then return prior.output end
        end
        local input={}
        for _,piece in ipairs(pieces) do
            local quads=meshes[piece]
            if not quads then
                quads=slice(project(r,piece,book,actions))
                meshes[piece]=quads
            end
            for _,q in ipairs(quads) do input[#input+1]=q end
        end
        local output=#pieces>1 and merged(input) or input
        combined[r]={pieces=pieces,output=output}
        return output
    end
    local grids={}
    local function chart(data,shore)
        local grid=grids[data]
        if not grid then
            grid=coverage(data,shore,book,actions)
            grids[data]=grid
        end
        local hidden,any={},false
        for _,id in ipairs(grid.ids) do
            local pieces=remaining(id,true)
            if pieces then
                for _,p in ipairs(pieces) do hidden[p]=true;any=true end
            end
        end
        if not any then return {} end
        -- Disconnected islands without a discovery polygon stay covered
        -- until there are no further discoveries on this chart.
        hidden[false]=true
        local same=grid.hidden~=nil
        if same then
            for p in pairs(hidden) do if not grid.hidden[p] then same=false;break end end
            for p in pairs(grid.hidden) do if not hidden[p] then same=false;break end end
        end
        if not same then
            grid.hidden=hidden
            grid.strips=contour(grid,hidden)
        end
        return grid.strips
    end
    local canvas
    local rim,rims,previous={},0,0
    local function feather(edges,span,left,top,tint,alpha,w,h,width)
        for _,e in ipairs(edges) do
            local a,b=e[1],e[2]
            local x,y=left+a[1]*span,top+a[2]*span
            local u,v=left+b[1]*span,top+b[2]*span
            if max(x,u)>-w/2-width*2 and min(x,u)<w/2+width*2
                and max(y,v)>-h/2-width*2 and min(y,v)<h/2+width*2 then
                local i=rims+1
                local tex=rim[i]
                if not tex then
                    tex=canvas:CreateTexture(nil,"ARTWORK",nil,3)
                    tex:Hide()
                    rim[i]=tex
                    if tex.SetSnapToPixelGrid then tex:SetSnapToPixelGrid(false) end
                    if tex.SetTexelSnappingBias then tex:SetTexelSnappingBias(0) end
                end
                if not tex.SetGradient then return end
                rims=i
                if tex.rimTint~=tint or tex.rimAlpha~=alpha then
                    tex.rimTint,tex.rimAlpha=tint,alpha
                    tex:SetColorTexture(tint[1],tint[2],tint[3],alpha)
                    tex:SetGradient("VERTICAL",CreateColor(1,1,1,1),CreateColor(1,1,1,0))
                end
                -- Keep the underlying texture bounds around the tilted strip.
                local X,Y=x+a[3]*width,y+a[4]*width
                local U,V=u+b[3]*width,v+b[4]*width
                local l,t=min(x,u,X,U),min(y,v,Y,V)
                local r,d=max(x,u,X,U),max(y,v,Y,V)
                tex:ClearAllPoints()
                tex:SetPoint("TOPLEFT",canvas,"CENTER",l,-t)
                tex:SetSize(max(.01,r-l),max(.01,d-t))
                tex:SetVertexOffset(1,X-l,t-Y)
                tex:SetVertexOffset(2,x-l,d-y)
                tex:SetVertexOffset(3,U-r,t-V)
                tex:SetVertexOffset(4,u-r,d-v)
                tex:Show()
            end
        end
    end
    local used,unsupported=0,false
    local function trim(n)
        for i=n+1,used do pool[i]:Hide() end
        used=n
        if n==0 then rims=0 end
        for i=rims+1,previous do rim[i]:Hide() end
        previous=rims
    end
    local function tile(i,q,span,left,top,tint,alpha)
        local tex=pool[i]
        if not tex then
            tex=canvas:CreateTexture(nil,"ARTWORK",nil,3)
            tex:Hide()
            if not tex.SetVertexOffset then unsupported=true;return end
            if tex.SetSnapToPixelGrid then tex:SetSnapToPixelGrid(false) end
            if tex.SetTexelSnappingBias then tex:SetTexelSnappingBias(0) end
            pool[i]=tex
        end
        if tex.band~=q or tex.span~=span or tex.left~=left or tex.top~=top then
            app.placeAreaBand(tex,canvas,q,span,left,top)
            tex.band,tex.span,tex.left,tex.top=q,span,left,top
        end
        if tex.fogTint~=tint or tex.fogAlpha~=alpha then
            tex.fogTint,tex.fogAlpha=tint,alpha
            tex:SetColorTexture(tint[1],tint[2],tint[3],alpha)
        end
        tex:Show()
    end
    local function intersects(r,l,t,right,bottom)
        local box=rects[r]
        if not box then
            -- The encoded loops can extend one eighth of a zone outside
            -- its rectangle. Allow additional vertical room for terrain.
            local x,y=book:point(r.id,-.125,-.125)
            local u,v=book:point(r.id,1.125,1.125)
            y=actions.surface(r.data,x,y)
            v=actions.surface(r.data,u,v)
            box={min(x,u),max(x,u),min(y,v)-.04,max(y,v)+.04}
            rects[r]=box
        end
        return box[1]<right and box[2]>l and box[3]<bottom and box[4]>t
    end
    -- Keep a padded snapshot in map coordinates. During camera movement
    -- Blizzard scales the clipped layer, without re-anchoring each strip.
    local snapshot
    local function reusable(parts,cx,cy,scale,w,h,tint,alpha,revision)
        local s=snapshot
        if not s or s.revision~=revision or s.tint~=tint or s.alpha~=alpha or #s~=#parts then return false end
        local ratio=scale/s.scale
        if ratio<.5 or ratio>2 or abs(cx-s.x)*s.scale+w/(2*ratio)>s.w/2
            or abs(cy-s.y)*s.scale+h/(2*ratio)>s.h/2 then return false end
        for i,p in ipairs(parts) do
            local old=s[i]
            if old.data~=p.data or old.x~=p.x or old.y~=p.y or old.width~=p.width then return false end
            local width=48*p.width*scale/(p.data.size*(1600/3))
            -- Rebuild when the feather switches on or exceeds its close-up cap.
            if (width>=2)~=(old.widthPx>=2) or abs(min(52,width)-min(52,old.widthPx)*ratio)>5 then return false end
        end
        if s.ratio~=ratio then canvas:SetScale(ratio);s.ratio=ratio end
        if s.cx~=cx or s.cy~=cy then
            canvas:ClearAllPoints()
            canvas:SetPoint("CENTER",view,"CENTER",(s.x-cx)*s.scale,(cy-s.y)*s.scale)
            s.cx,s.cy=cx,cy
        end
        return true
    end
    return function(parts,cx,cy,scale,w,h,enabled,revision)
        if not enabled or unsupported then
            if canvas then canvas:Hide() end
            return
        end
        local tint=tints[actions.setting("discoveryTint","night")] or tints.night
        local opacity=tonumber(actions.setting("discoveryOpacity",.95)) or .95
        if reusable(parts,cx,cy,scale,w,h,tint,opacity,revision) then
            if not canvas:IsShown() then canvas:Show() end
            return
        end
        if not canvas then
            canvas=CreateFrame("Frame",nil,view)
            canvas:SetFrameLevel(view:GetFrameLevel())
            canvas:EnableMouse(false)
        end
        w,h=w*1.55,h*1.55
        canvas:SetScale(1)
        canvas:SetSize(w,h)
        canvas:ClearAllPoints()
        canvas:SetPoint("CENTER",view,"CENTER",0,0)
        canvas:Show()
        snapshot={revision=revision,tint=tint,alpha=opacity,x=cx,y=cy,cx=cx,cy=cy,
            scale=scale,ratio=1,w=w,h=h}
        rims=0
        local n=0
        for i,part in ipairs(parts) do
            snapshot[i]={data=part.data,x=part.x,y=part.y,width=part.width,
                widthPx=48*part.width*scale/(part.data.size*(1600/3))}
            local span=part.width*scale
            local yards=max(w,h)*part.data.size*(1600/3)/span
            -- Keep the fill at full strength on both continents. Only the
            -- edge feather scales down as each yard occupies fewer pixels.
            local width=min(52,48*max(w,h)/yards)
            local alpha=min(1,max(.1,opacity))
            local left,top=(part.x-cx)*scale,(part.y-cy)*scale
            local l,right=(-w/2-left)/span,(w/2-left)/span
            local t,bottom=(-h/2-top)/span,(h/2-top)/span
            local function paint(strips)
                for _,q in ipairs(strips) do
                    if q[1]<right and q[2]>l and q[7]<bottom and q[8]>t
                        and (q[2]-q[1])*span>.01 and (q[8]-q[7])*span>.01 then
                        n=n+1
                        tile(n,q,span,left,top,tint,alpha)
                        if unsupported then return end
                    end
                end
                if CreateColor and width>=2 and #strips>0 then
                    strips.edges=strips.edges or outline(strips)
                    feather(strips.edges,span,left,top,tint,alpha,w,h,width)
                end
            end
            local data=part.data
            local shore=app.atlas and (data==app.atlas.west and shores.west or data==app.atlas.east and shores.east or data==app.atlas.isle and shores.isle)
            if shore then
                if l<1 and right>0 and t<data.aspect and bottom>0 then paint(chart(data,shore)) end
            else
                for id in pairs(zones) do
                    local r=book.byID[id]
                    if r and r.data==data and intersects(r,l,t,right,bottom) then
                        local pieces=remaining(id,true)
                        if pieces then paint(bands(r,pieces)) end
                    end
                end
            end
            if unsupported then return trim(0) end
        end
        trim(n)
    end
end
function app.NewExplorer(view,book,actions)
    local self={}
    local cache,lines={},{}
    local region,edges,used=nil,nil,0
    local function remaining(id,allowEstimate)
        if cache[id]==nil then
            local ok,rows=pcall(measure,id)
            cache[id]=ok and rows or false
        end
        local rows=cache[id]
        if rows and rows.estimated and not allowEstimate then return false end
        return rows
    end
    local fog=newFog(view,book,actions,remaining)
    function self:shading()
        return type(BazMapCharacter)=="table" and BazMapCharacter.shadeUnexplored==true
    end
    function self:toggle()
        if type(BazMapCharacter)~="table" then BazMapCharacter={} end
        BazMapCharacter.shadeUnexplored=not self:shading() or nil
        actions.draw()
    end
    function self:status(id)
        local left=remaining(id)
        if not left then return "Unknown" end
        local n=#zones[id]
        return #left==0 and "|cff94db96Done|r" or fmt("%d / %d",n-#left,n)
    end
    function self:search(q,matches)
        self.detail,self.browsing=false,false
        if q~="explore" and not q:find("^explore%s") then return end
        self.browsing=true
        local filter=q:sub(8):match("^%s*(.-)%s*$")
        self.detail=filter~="" and filter~="all"
        local focus=actions.zone()
        local r=filter=="here" and book.byID[focus] or book:regionFor(filter)
        if filter=="here" and not r then return "Choose a zone to explore" end
        if not r then
            for id in pairs(zones) do
                local zone=book.byID[id]
                if zone and (filter=="all" or zone.name:lower():find(filter,1,true)) then
                    matches[#matches+1]={name=zone.name,exploreZone=zone,rank=id==focus and 0 or 1}
                end
            end
            table.sort(matches,function(a,b)
                if a.rank~=b.rank then return a.rank<b.rank end
                return a.name<b.name
            end)
            return #matches>0 and "Exploration  ·  Found / Total" or "Try explore Elwynn"
        end
        local id=r.id
        if not zones[id] then return "No exploration chart here" end
        local left=remaining(id)
        if not left then return "Exploration data unavailable" end
        if #left==0 then return fmt("All %d areas explored",#zones[id]) end
        local player=actions.player
        local metric=actions.setting("useMeters",false)
        for _,piece in ipairs(left) do
            local source=app.subzones[piece[1]]
            local x,y=source[2]/10000,source[3]/10000
            local u,v=book:point(id,x,y)
            local distance
            if player.data==r.data and player.n and player.w then
                distance=math.sqrt((r.n+r.dn*y-player.n)^2+(r.w+r.dw*x-player.w)^2)
            end
            local name=areaName(source)
            local onMap=app.onTerrain(r.data,u,v)
            matches[#matches+1]={name=name,explorePiece=piece,coordinate=r,x=x,y=y,label=name,
                reported=true,distance=distance,offMap=not onMap,
                note=not onMap and "Off map" or piece[6]=="" and "Indoors" or
                    distance and fmt(metric and "~%d m" or "~%d yd",distance*(metric and .9144 or 1)+.5) or "View"}
        end
        table.sort(matches,function(a,b)
            if a.distance~=b.distance then return a.distance<b.distance end
            return a.name<b.name
        end)
        return fmt("%d / %d found   ·   %d left",#zones[id]-#left,#zones[id],#left)
    end
    function self:tooltip(owner,m)
        GameTooltip:SetOwner(owner,"ANCHOR_RIGHT")
        GameTooltip:SetText(m.name)
        if m.exploreZone then
            GameTooltip:AddLine("Select to see remaining areas.",1,.82,0)
            GameTooltip:AddLine("Based on this character's map. Discovery can take time to update.",1,1,1,true)
        else
            GameTooltip:AddLine(fmt("%s   ~%.1f, %.1f",m.coordinate.name,m.x*100,m.y*100),1,.82,0)
            if m.offMap then GameTooltip:AddLine("Outside the available terrain.",1,1,1)
            elseif m.explorePiece[6]=="" then GameTooltip:AddLine("Indoor area. The pin is approximate.",1,1,1)
            else GameTooltip:AddLine("Preview the discovery area and review a pin.",1,1,1,true) end
        end
        GameTooltip:Show()
    end
    function self:select(m)
        region=m.coordinate
        edges=project(region,m.explorePiece,book,actions)
    end
    local function trim(n)
        for i=n+1,used do lines[i]:Hide() end
        used=n
    end
    function self:clear()
        region,edges=nil,nil
        trim(0)
    end
    function self:draw(parts,cx,cy,scale,w,h,quiet)
        fog(parts,cx,cy,scale,w,h,not quiet and self:shading(),cache)
        if not region then return end
        local n=0
        for _,part in ipairs(parts) do
            if part.data==region.data and not quiet then
                local span=part.width*scale
                local left,top=(part.x-cx)*scale,(part.y-cy)*scale
                local a,b
                for _,p in ipairs(edges) do
                    if p then
                        local x,y=left+p[1]*span,top+p[2]*span
                        if a and (x-a)^2+(y-b)^2>=.5 and math.min(x,a)<w/2 and math.max(x,a)>-w/2
                            and math.min(y,b)<h/2 and math.max(y,b)>-h/2 then
                            n=n+1
                            local line=lines[n]
                            if not line then
                                line=view:CreateLine(nil,"ARTWORK",nil,3)
                                line:SetColorTexture(1,.82,.34,.90)
                                line:SetThickness(2)
                                lines[n]=line
                            end
                            line:SetStartPoint("CENTER",view,a,-b)
                            line:SetEndPoint("CENTER",view,x,-y)
                            line:Show()
                        end
                        a,b=x,y
                    else a=nil end
                end
            end
        end
        trim(n)
    end
    function self:listen(refresh)
        local listener=CreateFrame("Frame",nil,view)
        for _,e in ipairs({"MAP_EXPLORATION_UPDATED","PLAYER_ENTERING_WORLD","ZONE_CHANGED",
            "ZONE_CHANGED_NEW_AREA","ACHIEVEMENT_EARNED"}) do listener:RegisterEvent(e) end
        listener:SetScript("OnEvent",function()
            if next(cache) then
                cache={}
                refresh()
                if self:shading() and view:IsVisible() then actions.draw() end
            end
        end)
    end
    function self:reset() cache={} end
    return self
end
