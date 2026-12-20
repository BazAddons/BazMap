-- Optional, local zone counts. Never ask for a position or refresh a roster.
-- The only names retained while the map is open are character names.
local _,app=...
if not app.atlas then return end
local function clean(value)
    if not (issecretvalue and issecretvalue(value)) then return value end
end
local function get(fn,...)
    if not fn then return end
    local ok,value=pcall(fn,...)
    if ok then return clean(value) end
end
local function text(s)
    s=clean(s)
    if type(s)=="string" and s~="" and not s:find("[|%c]") then return s end
end
local function count(fn,limit,...)
    local n=get(fn,...)
    if type(n)=="number" and n>=0 then return math.min(n,limit) end
    return 0
end
local function guildMember(i)
    local name,_,_,_,_,area,_,_,online=GetGuildRosterInfo(i)
    if clean(online)==true then return text(name),text(area) end
end
local function scan(book,mode)
    local zones,seen={},{}
    local home=text(get(GetNormalizedRealmName)) or text(get(GetRealmName)) or ""
    local function identity(name,realm)
        local short,suffix=name:match("^([^%-]+)%-(.+)$")
        local server=suffix or realm or home
        return (short or name):lower().."-"..server:lower():gsub("[%s%-']","")
    end
    local me=text(get(UnitName,"player"))
    if not me then return zones end
    local player=identity(me)
    local function add(name,area,source,realm)
        if not name or not area then return end
        -- Only exact, localized map names. Never infer an outdoor zone for
        -- a dungeon, an unknown subzone or an approximate coordinate.
        local r=book.byName[area:lower()]
        if not r then return end
        local key=identity(name,realm)
        if key==player then return end
        local p=seen[key]
        if not p then
            local group=zones[r]
            if not group then group={};zones[r]=group end
            p={name=name}
            if realm and identity(name)~=key then p.name=name.."-"..realm end
            seen[key]=p
            group[#group+1]=p
        end
        p[source]=true
    end
    if mode%2==1 and C_FriendList then
        for i=1,count(C_FriendList.GetNumFriends,1000) do
            local f=get(C_FriendList.GetFriendInfoByIndex,i)
            if type(f)=="table" and clean(f.connected)==true then add(text(f.name),text(f.area),"friend") end
        end
    end
    if mode>=4 and GetGuildRosterInfo and get(IsInGuild)==true then
        for i=1,count(GetNumGuildMembers,2000) do
            local ok,name,area=pcall(guildMember,i)
            if ok then add(name,area,"guild") end
        end
    end
    if mode%4>=2 and C_BattleNet and WOW_PROJECT_ID then
        local faction=text(get(UnitFactionGroup,"player"))
        local function game(g)
            if type(g)~="table" or clean(g.isOnline)~=true or text(g.clientProgram)~=(BNET_CLIENT_WOW or "WoW")
                or clean(g.wowProjectID)~=WOW_PROJECT_ID or text(g.factionName)~=faction then return end
            local realm=text(g.realmName)
            if realm then add(text(g.characterName),text(g.areaName),"battle",realm) end
        end
        local api=C_BattleNet
        for i=1,faction and count(BNGetNumFriends,1000) or 0 do
            local n=api.GetFriendGameAccountInfo and count(api.GetFriendNumGameAccounts,20,i) or 0
            if n>0 then
                for j=1,n do game(get(api.GetFriendGameAccountInfo,i,j)) end
            else
                local f=get(api.GetFriendAccountInfo,i)
                if type(f)=="table" then game(clean(f.gameAccountInfo)) end
            end
        end
    end
    for region,group in pairs(zones) do
        table.sort(group,function(a,b) return a.name<b.name end)
        group.region=region
        group.badge="|TInterface\\FriendsFrame\\UI-Toast-FriendOnlineIcon:16:16|t "..#group
        group.caption=region.name.."  "..group.badge
    end
    return zones
end
local events={
    {"FRIENDLIST_UPDATE"},
    {"BN_FRIEND_INFO_CHANGED","BN_FRIEND_ACCOUNT_ONLINE","BN_FRIEND_ACCOUNT_OFFLINE"},
    {"GUILD_ROSTER_UPDATE","PLAYER_GUILD_UPDATE"},
}
local function sameRoster(a,b)
    if not a or not b or #a~=#b then return false end
    for i=1,math.min(10,#a) do
        local p,old=a[i],b[i]
        if p.name~=old.name or p.friend~=old.friend or p.guild~=old.guild or p.battle~=old.battle then return false end
    end
    return true
end
local function changed(a,b)
    if not a then return true end
    for r,group in pairs(a) do
        if not b[r] or #group~=#b[r] then return true end
    end
    for r in pairs(b) do if not a[r] then return true end end
    return false
end
local blue={.55,.91,1}
local offsets={0,27,-27,49,-49}
function app.NewPeople(view,book,actions)
    local self={revision=0}
    local mode,zones,hover,listener,deadline=0
    function self:search(filter,matches)
        if mode==0 then
            if actions.setting("friendZones",false) or actions.setting("guildZones",false) or actions.setting("battleZones",false) then
                return "Zone counts hidden"
            end
            return "Enable People by zone in settings"
        end
        local exact=book:regionFor(filter)
        for _,p in ipairs(book.places) do
            local group=zones[p.region]
            if group and (p.kind=="Zone" or p.kind=="City")
                and (exact==p.region or p.name:lower():find(filter,1,true)) then
                matches[#matches+1]={place=p,people=p.region,name=p.name,total=#group,note=#group.." online"}
            end
        end
        table.sort(matches,function(a,b)
            if a.total==b.total then return a.name<b.name end
            return a.total>b.total
        end)
        if #matches==0 then return filter=="" and "No locations reported" or "No matching zones" end
        return "People by zone"
    end
    function self:tooltip(owner,region)
        local group=zones and zones[region]
        if not group then return end
        GameTooltip:SetOwner(owner,owner==view and "ANCHOR_CURSOR" or "ANCHOR_RIGHT")
        GameTooltip:SetText(region.name.."  ·  "..#group.." online")
        for i=1,math.min(10,#group) do
            local p=group[i]
            local source=p.friend and "Friend" or p.battle and "Battle.net" or ""
            if p.guild then source=source=="" and "Guild" or source.." + Guild" end
            GameTooltip:AddLine(p.name.."  ·  "..source,1,1,1)
        end
        if #group>10 then GameTooltip:AddLine("+ "..(#group-10).." more",1,.82,0) end
        GameTooltip:AddLine("Zone only. Players may be on another layer.",.76,.8,.86)
        GameTooltip:Show()
    end
    function self:hover(region)
        local group=zones and zones[region]
        if group==hover then return end
        if hover and GameTooltip:IsOwned(view) then GameTooltip:Hide() end
        hover=group
        if group then self:tooltip(view,region) end
    end
    function self:clear()
        if mode==0 then return end
        listener:UnregisterAllEvents()
        listener:SetScript("OnUpdate",nil)
        self:hover()
        mode,zones,self.active=0,nil,false
        self.revision=self.revision+1
    end
    local function refresh()
        deadline=30
        local ok,result=pcall(scan,book,mode)
        local previous=zones
        zones=ok and result or {}
        self.active=next(zones)~=nil
        if hover then
            -- Keep an unchanged tooltip in place through the periodic scan.
            local current=zones[hover.region]
            if sameRoster(current,hover) then hover=current else self:hover() end
        end
        if changed(previous,zones) then
            self.revision=self.revision+1
            return true
        end
        -- A replacement at the same count affects only the visible names.
        if self.hoveredRow then
            local row,r=self.hoveredRow()
            if row and not sameRoster(previous[r],zones[r]) then self:tooltip(row,r) end
        end
    end
    local function tick(_,dt)
        deadline=deadline-dt
        if deadline<=0 and refresh() then actions.draw() end
    end
    function self:configure(suppressed)
        if suppressed or not book.loaded then return self:clear() end
        local nextMode=(actions.setting("friendZones",false) and 1 or 0)
            +(actions.setting("battleZones",false) and 2 or 0)
            +(actions.setting("guildZones",false) and 4 or 0)
        if nextMode~=0 and not view:IsVisible() then return self:clear() end
        if nextMode==mode then return end
        self:clear()
        if nextMode==0 then return end
        mode=nextMode
        if not listener then
            listener=CreateFrame("Frame",nil,view)
            listener:SetScript("OnEvent",function() deadline=math.min(deadline,.35) end)
        end
        for i,list in ipairs(events) do
            if math.floor(mode/2^(i-1))%2==1 then
                for _,event in ipairs(list) do pcall(listener.RegisterEvent,listener,event) end
            end
        end
        refresh()
        listener:SetScript("OnUpdate",tick)
    end
    -- These are labels at the atlas anchors, never character pins. Terrain
    -- labels take precedence. Try above and below a crowded zone name.
    function self:draw(screen,label)
        if not zones or not next(zones) then return end
        local names=actions.setting("labels",true)
        for _,p in ipairs(book.places) do
            local group=zones[p.region]
            if group and (p.kind=="City" or p.kind=="Zone") then
                local x,y,z=screen(p.data,p.u,p.v)
                if x then
                    local overview=names and z<(p.kind=="City" and .066 or .094)
                    for _,offset in ipairs(offsets) do
                        if overview and label(group.caption,x,y+offset,14,blue,p.region)
                            or label(group.badge,x,y+offset,16,blue,p.region) then break end
                    end
                end
            end
        end
    end
    return self
end
