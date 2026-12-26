local _,app=...
if not app.atlas or not app.gatherData then return end
local icon="Interface\\Icons\\"
app.gatherOptions={
    {"gatherHerbs","Herbs",false,"Show recorded herb locations at local zoom.","herb",icon.."INV_Misc_Herb_02"},
    {"gatherOre","Mining",false,"Show recorded veins and deposits at local zoom.","ore",icon.."INV_Ore_Copper_01"},
    {"gatherFish","Fishing",false,"Show recorded fishing schools and floating wreckage.","fish",icon.."INV_Misc_Fish_02"},
}
local abs,min,max,floor=math.abs,math.min,math.max,math.floor
local zones={}
for id in pairs(app.gatherData) do zones[#zones+1]=id end
table.sort(zones)

function app.NewGather(view,book,actions)
    local self={pool={},count=0}
    local enabled,cache,grid={},{},{}
    local hover,owner
    -- Pooled textures can change nodes between cursor samples.
    local shown={}
    local function sameNodes(items)
        if #items~=shown.count then return false end
        for i=1,min(5,#items) do
            if shown[i]~=items[i] then return false end
        end
        return true
    end
    local function clear()
        if owner and GameTooltip:IsOwned(owner) then GameTooltip:Hide() end
        hover=nil
    end
    function self:hover(x,y)
        if x and y then
            for i=1,self.count do
                local m=self.pool[i]
                if m:IsShown() and abs(x-m.dx)<=m.radius and abs(y-m.dy)<=m.radius then
                    if hover and sameNodes(m.items) and GameTooltip:IsOwned(owner) and GameTooltip:IsShown() then
                        hover=m
                        return true
                    end
                    shown.count=#m.items
                    for j=1,5 do shown[j]=m.items[j] end
                    hover=m
                    owner=owner or CreateFrame("Frame",nil,view)
                    GameTooltip:SetOwner(owner,"ANCHOR_CURSOR")
                    local p=m.items[1]
                    GameTooltip:SetText(p.name)
                    GameTooltip:AddLine(string.format("%s  %.2f, %.2f",p.r.name,p.x*100,p.y*100),1,.82,0)
                    if p.skill>0 then GameTooltip:AddLine(p.spec[2].."  "..p.skill,1,1,1) end
                    for j=2,min(5,#m.items) do
                        local q=m.items[j]
                        GameTooltip:AddLine(string.format("%s  %.2f, %.2f",q.name,q.x*100,q.y*100),1,1,1)
                    end
                    if #m.items>5 then GameTooltip:AddLine("+"..(#m.items-5).." nearby",1,1,1) end
                    GameTooltip:AddLine("Recorded location. Availability unknown.",.8,.8,.8)
                    GameTooltip:Show()
                    return true
                end
            end
        end
        if hover then clear() end
    end
    -- Decode a category only on first use in a visible zone. Keep the
    -- original fractions for tooltips and project through the terrain once.
    local function points(r,s)
        local key=r.id..s[5]
        local list=cache[key]
        if list then return list end
        list={window=app.NewMarkerWindow()}
        cache[key]=list
        for _,row in ipairs(app.gatherData[r.id]) do
            if row[1]==s[5] then
                for i=4,#row do
                    local x,y=floor(row[i]/10001)/10000,row[i]%10001/10000
                    local u,v=book:point(r.id,x,y)
                    if app.onTerrain(r.data,u,v) then
                        list[#list+1]={r=r,x=x,y=y,u=u,t=actions.surface(r.data,u,v),name=row[2],skill=row[3],spec=s}
                    end
                end
            end
        end
        return list
    end
    function self:player(x,y,r)
        for i=1,self.count do
            local m=self.pool[i]
            m:SetShown(not x or abs(m.dx-x)>m.radius+r or abs(m.dy-y)>m.radius+r)
        end
    end
    function self:draw(layers,cx,cy,scale,W,H,extra,hide,blocked)
        local old=self.count
        self.count=0
        local any=false
        if not hide then
            for i,s in ipairs(app.gatherOptions) do
                enabled[i]=actions.setting(s[1],false)
                any=any or enabled[i]
            end
        end
        if any then
            for k in pairs(grid) do grid[k]=nil end
            for _,part in ipairs(layers) do
                local d=part.data
                local span=scale*part.width
                local zoom=span/(d.size*1600/3)
                if zoom>.13 and d~=app.atlas.forge then
                    local left,top=(part.x-cx)*scale,(part.y-cy)*scale
                    local size=floor(min(21,12+zoom*13)+extra*.5)
                    local rad,step=size*.5,size+3
                    local function place(p)
                        local x,y=left+p.u*span,top+p.t*span
                        if abs(x)>W*.5-rad or abs(y)>H*.5-rad then return end
                        local k=floor(x/step)+floor(y/step)*10000
                        for a=k-10000,k+10000,10000 do
                            for b=a-1,a+1 do
                                local m=grid[b]
                                if m and abs(m.dx-x)<step and abs(m.dy-y)<step then
                                    m.items[#m.items+1]=p
                                    return
                                end
                            end
                        end
                        if self.count>=240 or blocked(x,y,rad) then return end
                        self.count=self.count+1
                        local m=self.pool[self.count]
                        if not m then
                            m=view:CreateTexture(nil,"ARTWORK",nil,6)
                            app.ink.roundMarker(view,m,true,"ARTWORK",6)
                            m.items={}
                            self.pool[self.count]=m
                        end
                        grid[k]=m
                        for i=#m.items,2,-1 do m.items[i]=nil end
                        m.items[1],m.dx,m.dy,m.radius=p,x,y,rad
                        if m.art~=p.spec[6] then m.art=p.spec[6];m:SetTexture(m.art) end
                        m:SetSize(size,size)
                        local alpha=min(1,(zoom-.13)*12)
                        m:SetAlpha(alpha)
                        app.ink.markerRim(m,alpha)
                        m:ClearAllPoints()
                        m:SetPoint("CENTER",view,"CENTER",x,-y)
                        m:Show()
                    end
                    for _,id in ipairs(zones) do
                        local r=book.byID[id]
                        if r and r.data==d then
                            local u,v=book:point(id,.5,.5)
                            local yards=span/(d.size*1600/3)
                            local mid=d.aspect*.5+(v-d.aspect*.5)*math.cos(d.angle)
                            if abs(left+u*span)<=W*.5+abs(r.dw)*yards*.5
                                and abs(top+mid*span)<=H*.5+(abs(r.dn)*.5+1000)*yards then
                                for i,s in ipairs(app.gatherOptions) do
                                    if enabled[i] then
                                        local list=points(r,s)
                                        for _,p in ipairs(list.window(list,d,left,top,span,W,H)) do place(p) end
                                    end
                                end
                            end
                        end
                    end
                end
            end
        end
        if self.count==0 and hover then clear() end
        for i=self.count+1,old do
            app.ink.markerRim(self.pool[i])
            self.pool[i]:Hide()
        end
    end
    return self
end
