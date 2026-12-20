local _,app=...
if not app.trainers then return end
local T={}
app.training=T
local classes={"Druid","Hunter","Mage","Paladin","Priest","Rogue","Shaman","Warlock","Warrior"}
local subjects={"Alchemy","Blacksmithing","Cooking","Enchanting","Engineering","First Aid",
    "Fishing","Herbalism","Leatherworking","Mining","Skinning","Tailoring"}
T.options={
    {"classTrainers","Class trainers",{"off","mine","all"},{off="Off",mine="My class",all="All"}},
    {"tradeTrainers","Professions",{"off","all"},{off="Off",all="All"}},
}
T.switches={
    {"weaponTrainers","Weapon masters",false,"Search for a weapon type such as swords or guns. Recorded skills can be incomplete.","weapon"},
    {"ridingTrainers","Riding",false,"Reported riding trainers. Check race and reputation requirements in person.","riding"},
    {"petTrainers","Pets",false,"Show hunter pet trainers. Stable masters have a separate switch.","pet"},
    {"demonTrainers","Demons",false,"Show demon trainers for warlocks.","demon"},
    {"portalTrainers","Portals",false,"Show mage portal trainers.","portal"},
}
local categories={trainer="trainer",trainers="trainer",class="class",profession="trade",professions="trade",
    trade="trade",weapon="weapon",weapons="weapon",pet="pet",demon="demon",portal="portal",riding="riding",my="class"}
local labels={}
for _,name in ipairs(classes) do
    categories[name:lower()]="class"
    labels[name:lower()]=name
end
for _,name in ipairs(subjects) do
    local token=name:lower():gsub(" ","")
    categories[token]="trade"
    labels[token]=name
    table.insert(T.options[2][3],token)
    T.options[2][4][token]=name
end
local weapons={bow="Bows",crossbow="Crossbows",dagger="Daggers",gun="Guns",polearm="Polearms",
    staff="Staves",staves="Staves",fist="Fist Weapons",thrown="Thrown",axe="Axes",sword="Swords",mace="Maces"}
for _,tool in ipairs({"axe","sword","mace"}) do
    weapons["1h"..tool]="One-Handed "..weapons[tool]
    weapons["2h"..tool]="Two-Handed "..weapons[tool]
end
function T.playerClass()
    if not UnitClass then return end
    local ok,_,token=pcall(UnitClass,"player")
    if not ok or issecretvalue and issecretvalue(token) then return end
    return type(token)=="string" and labels[token:lower()] or nil
end
-- Strip trainer terms as whole words so names and place names survive.
function T.request(raw)
    local words=raw:lower():gsub("first%s+aid","firstaid"):gsub("weapon%s+masters?%f[%A]","weapon")
        :gsub("%f[%a]my%s+class%s+trainer","my trainer")
        :gsub("fist%s+weapons?%f[%A]","fist"):gsub("one[%s%-]handed%s+","1h")
        :gsub("two[%s%-]handed%s+","2h"):gsub("([12]h)%s+","%1")
    local explicit,topic,kind,skill,zone
    for word in words:gmatch("%S+") do
        local weapon=weapons[word] or weapons[word:gsub("s$","")]
        if word=="trainer" or word=="trainers" then
            explicit=true
        elseif categories[word] and (word~="my" or words:find("trainer",1,true)) then
            kind=categories[word]
            topic=labels[word]
            if word=="my" then topic=T.playerClass() or false end
        elseif weapon then
            kind,skill="weapon",weapon
        else zone=zone and zone.." "..word or word end
    end
    return kind or (explicit and "trainer" or nil),zone,topic,skill
end
function T.matches(p,kind,topic,skill)
    if kind=="trainer" then return true end
    if kind~=p.kind or topic~=nil and topic~=p.topic then return false end
    if not skill then return true end
    -- Match a whole weapon name. A Crossbows observation cannot prove Bows.
    for name in (p.weapons or ""):gmatch("[^,]+") do
        if name:match("^%s*(.-)%s*$")==skill or name:match("%-Handed (.+)$")==skill then return true end
    end
    return false
end
function T.display(kind,topic)
    if kind=="weapon" then return "Weapon master" end
    return topic.." trainer"
end
