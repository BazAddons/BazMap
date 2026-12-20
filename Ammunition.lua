local _,app=...
if not app.ammoData then return end
local A={extra={},stock={}}
app.ammo=A
A.option={"ammoVendors","Ammunition",{"off","all","arrows","bullets"},
    {off="Off",all="All",arrows="Arrows",bullets="Bullets"},
    "Show vendors by recorded stock. Search ammo, bullets or a specific item like Jagged Arrow."}
local icons="Interface\\Icons\\INV_"
local filters={ammo="all",ammunition="all",arrows="arrows",arrow="arrows",
    bullet="bullets",bullets="bullets",shot="bullets",slugs="bullets"}
local items={}
for _,row in ipairs(app.ammoData) do
    local id,map=row[2],row[7]
    local arrows,bullets=row[8]~="" and row[8],row[9]~="" and row[9]
    local hasBoth=arrows and bullets
    local stock={map=map,all=true,arrows=arrows,bullets=bullets,
        note=hasBoth and "Arrows + bullets" or arrows and "Arrows" or "Bullets",
        texture=icons..(hasBoth and "Misc_Quiver_01" or arrows and "Ammo_Arrow_01" or "Ammo_Bullet_01")}
    for name in (row[8]..", "..row[9]):lower():gmatch("[^,]+") do
        name=name:match("^%s*(.-)%s*$")
        if name~="" then
            stock[name]=true
            items[name]=name
            if name:sub(-1)~="s" then items[name.."s"]=name end
        end
    end
    A.stock[id]=stock
    -- Retain the original faction, position and repair role at shared shops.
    local existing
    for _,p in ipairs(app.ForeverServices[map] or {}) do
        if p[2]==id and p[1]~="mailbox" then existing=true;break end
    end
    if not existing then
        local extra=A.extra[map] or {}
        extra[#extra+1]=row
        A.extra[map]=extra
    end
end
-- Test full item names before generic words, at either end of the query.
function A.request(raw)
    local s=raw:lower():gsub("%s+"," "):gsub("(%a+) vendors?%f[%A]",function(word)
        if filters[word] then return word end
    end)
    if items[s] or filters[s] then return items[s] or filters[s] end
    for i=3,1,-1 do
        local pattern=i==3 and "%S+ %S+ %S+" or i==2 and "%S+ %S+" or "%S+"
        local prefix,tail=s:match("^("..pattern..") (.+)$")
        local head,suffix=s:match("^(.+) ("..pattern..")$")
        local names=i==1 and filters or items
        if names[prefix] then return names[prefix],tail end
        if names[suffix] then return names[suffix],head end
    end
end
function A.tooltip(stock)
    if stock.arrows then GameTooltip:AddLine("Arrows · "..stock.arrows,1,1,1,true) end
    if stock.bullets then GameTooltip:AddLine("Bullets · "..stock.bullets,1,1,1,true) end
    GameTooltip:AddLine("Recorded stock may change.",.80,.80,.80)
end
