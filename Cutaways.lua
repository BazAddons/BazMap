-- Transparent world cutaways use the same tilted camera as the terrain.
-- Preproject once, then bind textures only for visible, sufficiently close sites.
local _,app=...
if not (BazMapSD and BazMapSD.caveSites and app.atlas) then return end
-- HD v1 covers the original caves. v2 adds Undercity. Later sites declare their minimum HD version.
local sdRoot="Interface\\AddOns\\BazMapSD\\Skin\\Caves\\"
local hdRoot="Interface\\AddOns\\BazMapHD\\Skin\\Caves\\"
local caveVersion=app.hd and app.hd.caveVersion or 0
local yard=1600/3
local function fade(ppy)
    local t=math.max(0,math.min(1,(ppy*720-132)/168))
    return t*t*(3-2*t)
end
function app.NewCutaways(view,localPoint)
    local byData,pool={},{}
    for _,data in ipairs({app.atlas.east,app.atlas.west,app.atlas.isle}) do
        local list={}
        byData[data]=list
        local span=data.size*yard
        for _,r in ipairs(BazMapSD.caveSites) do
            if r[1]==data.instance then
                local u,v=localPoint(data,r[3],r[4])
                local x=u+r[6]/span
                local y=data.aspect*.5+(v-data.aspect*.5)*math.cos(data.angle)
                    -((r[5]-data.datum)*math.sin(data.angle)+r[7])/span
                local required=r[16] or ((r[1]==0 and r[2]==239598) and 2 or 1)
                local caveRoot=caveVersion>=required and hdRoot or sdRoot
                list[#list+1]={x=x-r[8]/(2*span),y=y-r[9]/(2*span),w=r[8]/span,h=r[9]/span,
                    file=caveRoot..r[1].."_"..r[2]..".blp",site=r}
            end
        end
    end
    local self={}
    function self:draw(layers,cx,cy,scale,W,H)
        local used=0
        for i=1,layers and #layers or 0 do
            local part=layers[i]
            local list=byData[part.data]
            local size=scale*part.width
            local alpha=list and fade(size/(part.data.size*yard)) or 0
            if alpha>0 then
                local left,top=W*.5+(part.x-cx)*scale,H*.5+(part.y-cy)*scale
                for _,c in ipairs(list) do
                    local x,y,w,h=left+c.x*size,top+c.y*size,c.w*size,c.h*size
                    if x<W and y<H and x+w>0 and y+h>0 then
                        used=used+1
                        local t=pool[used]
                        if not t then
                            t=view:CreateTexture(nil,"ARTWORK",nil,-5)
                            if t.SetSnapToPixelGrid then t:SetSnapToPixelGrid(false) end
                            if t.SetTexelSnappingBias then t:SetTexelSnappingBias(0) end
                            pool[used]=t
                        end
                        if t.file~=c.file then t:SetTexture(c.file);t.file=c.file end
                        t:ClearAllPoints()
                        t:SetPoint("TOPLEFT",view,"TOPLEFT",x,-y)
                        t:SetSize(w,h)
                        t:SetAlpha(alpha)
                        t:Show()
                    end
                end
            end
        end
        for i=used+1,#pool do
            local t=pool[i]
            if t.file then t:Hide();t:SetTexture(nil);t.file=nil end
        end
    end
    -- Use the client's actual elevation only when it agrees with the map
    -- coordinates and falls inside a surveyed cave's world bounds.
    function self:playerZ(player,readable)
        local list=byData[player.data]
        if not (list and UnitPosition and player.n and player.w) then return end
        for _,c in ipairs(list) do
            local r=c.site
            if player.n>=r[10] and player.n<=r[12] and player.w>=r[11] and player.w<=r[13] then
                local ok,n,w,z,id=pcall(UnitPosition,"player")
                if not (ok and readable(id) and id==r[1] and readable(n) and readable(w) and readable(z)
                    and math.abs(n-player.n)<5 and math.abs(w-player.w)<5) then return end
                if z>=r[14]-2 and z<=r[15]+2 then return z end
            end
        end
    end
    function self:adjust(part,player,scale,y,surfaceZ)
        local span=part.data.size*yard
        return y+fade(scale*part.width/span)*(surfaceZ-player.caveZ)*math.sin(part.data.angle)*part.width/span
    end
    return self
end
