-- BazMap uses the same private settings host and launcher as BazGPS.
local name,app=...
BINDING_HEADER_BAZMAP="BazMap"
BINDING_NAME_BAZMAP_TOGGLE="Toggle BazMap"
BINDING_NAME_BAZMAP_ME="Find me"
BINDING_NAME_BAZMAP_SEARCH="Search places and pins"
BINDING_NAME_BAZMAP_PIN="Create a pin at my position"
BINDING_NAME_BAZMAP_PINS="Show saved pins"
BINDING_NAME_BAZMAP_FAVORITES="Show favorite pins"
BINDING_NAME_BAZMAP_LAYERS="Toggle map layers panel"
BINDING_NAME_BAZMAP_QUIET="Hide or restore map extras"
BINDING_NAME_BAZMAP_ARRIVE="Record transport arrival"
BINDING_NAME_BAZMAP_DEPART="Record transport departure"
BINDING_NAME_BAZMAP_EXPLORE="Show exploration progress"
local host=app.windowHost
app.host=host
BazMap=host
if app.attachMapHelp then app.attachMapHelp(host) end
host:AttachWindowIcon(app.mapChrome,"Interface\\Icons\\INV_Misc_Map_01",{
    drag=app.mapChrome:GetScript("OnDragStart"),
    stopDrag=app.mapChrome:GetScript("OnDragStop"),
})

local Section,Add,Button=host:NewSettingsSpec()
Section("view","Map view",1)
Add("view","useMapKey","Use M to open BazMap","toggle",true,{
    desc="Use M when it opens the world map or is unassigned. Assign Toggle BazMap in Key Bindings to use your own key instead. Changes wait until combat ends."})
Add("view","nativeMatchMap","Use the stock map in PvP matches","toggle",true,{
    desc="If M is bound to the world map, let it open Forever's live map in battlegrounds and arenas. Use /bazmap for terrain. Key changes wait until combat ends."})
local views={player="Player at local zoom",world="World overview"}
local order={"player","world"}
if app.atlas then
    host.defaults.layerShortcuts={}
    views.zoom,views.zone="Player at last zoom","Fit current zone"
    views.last,views.visible="Last view","Last view if in sight"
    order={"player","zoom","zone","last","visible","world"}
end
Add("view","openView","When opening the map","select","player",{
    values=views,sorting=order,
    desc=app.atlas and "Last view remembers each character's map and zoom. In sight returns to your character if you moved offscreen." or "Choose your character or the overview."})
Add("view","followPlayer","Follow player","toggle",true,{
    desc="Keep your character centered after opening at your position or using Find Me. Pan or browse to pause."})
Add("view","terrainBrightness","Terrain brightness","slider",1,{
    min=.5,max=1,step=.05,format="percent",
    desc="Dim terrain and water to make markers stand out. Labels, routes, pins and your arrow keep their original colors."})
Add("view","movingOpacity","Opacity while moving","slider",1,{
    min=.4,max=1,step=.05,format="percent",
    desc="Lower this to see through the map while moving. Point at the map or stop to restore full opacity."})
Add("view","openingZoom","Local zoom","slider",1,{
    min=.5,max=2,step=.1,format="percent",
    desc="Zoom used when centering on you, including Find Me. Cities start closer."})
Add("view","animateStorm","Animate the Maelstrom","toggle",true,{
    desc="Turn this off to freeze the whirlpool and load only its current animation sheet."})
Section("player","Player marker",2)
if app.atlas then
    Section("mouse","Mouse and zoom",7)
    Add("view","mapChat","Chat over the map","select","typing",{
        values={typing="While typing",full="Typing and fullscreen chat",off="Off"},sorting={"typing","full","off"},
        desc="Keep the active chat input above the map. Fullscreen chat also shows the regular chat windows while maximized. Off leaves frame order alone."})
    Add("mouse","clickZoom","Left-click empty terrain to zoom","toggle",false,{
        desc="Zoom in at the pointer even away from place names and highlighted zones."})
    Add("mouse","zoomBack","Right-click to zoom out","toggle",true,{
        desc="Return to the previous view after clicking a place. After manual navigation, zoom out one step at the pointer."})
    Add("mouse","middleFind","Middle-click to find me","toggle",false,{
        desc="Center on your character at the current zoom. A different map uses local zoom."})
    Add("mouse","zoomLimit","Maximum zoom","select","normal",{
        values={wide="Wider (75%)",normal="Normal (100%)",close="Closer (150%)",extra="Closest (200%)"},
        sorting={"wide","normal","close","extra"},
        desc="Closer views enlarge the terrain. Fine details may look softer."})
    Add("view","oceanDetail","Show ocean detail","toggle",true,{
        desc="Shade the coasts and deep ocean on Azeroth. Turn this off for the original flat blue water."})
    Add("view","openInstance","Open dungeon and raid plans with M","toggle",false,{
        desc="Inside a supported instance, open its static map. If the floor is unclear, pick one from the index. Find Me works either way."})
    Add("view","openCave","Open cave maps with M","toggle",false,{
        desc="Open the current interior when Forever reports a known cave map. Find Me works with this off. Shift-click Find Me for the surface."})
    Add("view","labels","Show place names","toggle",true,{desc="Names change with the zoom level."})
    Add("view","zoneHighlight","Highlight zones on hover","toggle",true,{
        desc="Click a highlighted zone to fit it in the map. Boundaries are approximate on tilted terrain."})
    if app.exploreZones then
        Add("view","discoveryTint","Exploration fog color","select","night",{
            values={night="Midnight",sepia="Sepia",blue="Blue",violet="Violet"},
            sorting={"night","sepia","blue","violet"},
            desc="Turn fog on for your character in Maps → Explore. It shades remaining outdoor areas at local zoom."})
        Add("view","discoveryOpacity","Exploration fog strength","slider",.45,{
            min=.1,max=1,step=.05,format="percent",
            desc="Lower this to see roads through the fog. At 100% it covers terrain inside estimated discovery boundaries."})
    end
    Add("view","coordinates","Show coordinates","toggle",true,{desc="Compare your position with the cursor. A tilde marks an estimated zone or fishing target."})
    Add("view","fishingLevel","Fishing level","select","always",{
        values={always="Always",pole="Fishing pole equipped",never="Never"},sorting={"always","pole","never"},
        desc="Show the zone's estimated fishing skill in the cursor readout and place tooltips."})
    Add("view","showPins","Show saved pins","toggle",true,{desc="You can still find hidden pins in search."})
    Add("view","questMarkers","Show quest markers","toggle",true,{desc="Zoom in to see quests. Hover for a second for details or click to route. Trails follow BazGPS settings."})
    Add("view","groupMembers","Party and raid members","select","off",{
        values={off="Hidden",both="Party and raid",party="Party only",raid="Raid only"},sorting={"off","both","party","raid"},
        desc="Show class-colored dots for current group members on the surface map. No location messages are sent."})
    if app.NewPeople then
        Section("people","People by zone",9)
        Add("people","friendZones","In-game friends","toggle",false,{
            desc="Count online friends by roster zone. Hover the count for character names. BazMap sends no messages."})
        Add("people","battleZones","Battle.net friends","toggle",false,{
            desc="Include characters on the same game version and faction. Only character names appear."})
        Add("people","guildZones","Guild members","toggle",false,{
            desc="Count online guildmates in known zones. A character on several lists counts once. Open the guild roster if it is out of date."})
    end
    Add("view","entrances","Dungeon and raid approaches","select","off",{
        values={off="Hidden",all="Both",dungeons="Dungeons",raids="Raids"},sorting={"off","all","dungeons","raids"},
        desc="Show where to approach an instance. Click a shared entrance to choose a wing. Search works with markers hidden."})
    Add("view","poiSize","Map icon size","select","normal",{
        values={small="Small",normal="Normal",large="Large"},sorting={"small","normal","large"},
        desc="Set the size and spacing of services, transport and instance markers."})
    Section("navigation","Destinations",5)
    Add("navigation","trackNew","Track newly saved pins","toggle",false,{
        desc="Start tracking when you save a new pin. With BazGPS enabled this replaces its current destination."})
    Add("navigation","useMeters","Show distance in meters","toggle",false,{
        desc="Show straight-line distance in meters instead of yards in the map header."})
    Section("transport","Public transport",6)
    Add("transport","travelZoom","Travel markers","select","all",{
        values={all="All zoom levels",dim="Dim at a distance",regional="Regional zoom",["local"]="Local zoom"},
        sorting={"all","dim","regional","local"},
        desc="Choose when enabled stops, flight masters and instance entrances appear. Search and numbered flight plans stay available at every zoom."})
    Add("transport","flightMasters","Flight masters","select","off",{
        values={off="Hidden",all="All",learned="Learned only",unconfirmed="Unconfirmed only"},
        sorting={"off","all","learned","unconfirmed"},
        desc="Green means learned by this character. Open a flight master's map to update. Search includes hidden stops."})
    Add("transport","flightCountdown","Show flight countdown","toggle",true,{
        desc="Show the destination and estimated time left on the open map. If the estimate runs out, show elapsed time. Works with flight learning off."})
    Add("transport","personalFlightTimes","Learn flight times","toggle",true,{
        desc="Time completed rides on this character. Use recent trips for matching routes in this build. Turn off to stop recording and use built-in estimates."})
    Add("transport","boats","Boats","toggle",false,{desc="Show ferry docks and sea crossings available to your faction."})
    Add("transport","shipEstimates","Animated transport estimates","toggle",true,{
        desc="Animate boats, airships and trains using server time. All countdowns are estimates. Actual arrivals may differ."})
    Add("transport","zeppelins","Zeppelins","toggle",false,{desc="Show Horde zeppelin towers."})
    Add("transport","airships","Airships","toggle",false,{desc="Show airship stops serving Zephras Isle."})
    Add("transport","trams","Deeprun Tram","toggle",false,{desc="Show the projected underground route and stations between Stormwind and Ironforge."})
    Add("transport","transportRoutes","Preview routes on hover","toggle",true,{
        desc="Trace the selected sailing or flight. Faint dots link separate stretches of a journey across Azeroth."})
    if app.gatherOptions then
        Section("gathering","Gathering",10)
        for _,s in ipairs(app.gatherOptions) do
            Add("gathering",s[1],s[2],"toggle",false,{desc=s[4].." Historical locations only."})
        end
    end
    if app.ForeverServices then
        Section("services","Local services",4)
        Add("services","serviceZoom","Show services at","select","local",{
            values={early="Wider view",["local"]="Local zoom",close="Close zoom"},sorting={"early","local","close"},
            desc="Choose when nearby service icons appear as you zoom in."})
        Add("services","mailboxes","Show mailboxes","toggle",false,{
            desc="Show nearby mailboxes at local zoom. Search for mail even while icons are hidden."})
        Add("services","repairs","Show repair vendors","toggle",false,{
            desc="Show nearby repairs at local zoom. Search for repair or a vendor name. Positions are approximate."})
        for _,s in ipairs(app.serviceLayers or {}) do
            Add("services",s[2],s[3],"toggle",false,{desc=s[4]})
        end
        if app.ammo then
            local s=app.ammo.option
            Add("services",s[1],s[2],"select","off",{values=s[4],sorting=s[3],desc=s[5]})
        end
        if app.training then
            Section("trainers","Trainers",8)
            for _,s in ipairs(app.training.options) do
                Add("trainers",s[1],s[2],"select","off",{values=s[4],sorting=s[3],
                    desc="Filter trainer icons at local zoom. Search includes hidden trainers."})
            end
            for _,s in ipairs(app.training.switches) do
                Add("trainers",s[1],s[2],"toggle",false,{desc=s[4]})
            end
        end
    end
end
Add("player","showPlayer","Show player marker","toggle",true,{
    desc="Show your location and facing when the game provides them."})
Add("player","arrowSize","Arrow size","slider",40,{
    min=20,max=72,step=2,live=true,disabled=function() return not host:Get("showPlayer") end,
    desc="Size of your marker at every zoom level."})
Section("windowControls","Window",3)
Add("windowControls","lockWindow","Lock window size and position","toggle",false,{
    desc="Prevent moving and resizing the window. Panning, zoom and fullscreen still work."})
Button("windowControls","resetWindow","Restore window size and position",function() app.ResetWindow() end,{
    desc="Center the window at its original size. Keep your pins and other settings."})
Section("reset","Start over",90)
Button("reset","resetAll","Reset BazMap settings",function() host:ResetSettings() end,{
    confirm=true,confirmText="Reset the map and player settings? Your pins and launcher choice are kept."})

function host:ShowOptions()
    self:OpenOptionsPanel(name)
end

-- Preserve the map's existing slash commands and let BazHost route its own.
local hostCommand=host.Command
function host:Command(msg)
    local key=(msg or ""):match("^%s*(%S*)"):lower()
    if key=="settings" or key=="options" or key=="help" or self.commands[key] then
        return hostCommand(self,msg)
    end
    return app.MapCommand(msg or "")
end
host:AddCommand("map","toggle the world map",function() app.MapCommand("") end)
host:AddCommand("guide","open the BazMap user manual",function() host:OpenOptionsPanel("UserGuide_"..name) end)
host:AddCommand("resetwindow","restore the original window size and position",function() app.ResetWindow() end)
host:AddCommand("me","center the map on your character",function() app.MapCommand("me") end)
if app.atlas then
    host:AddCommand("ship","preview a departure, use live for server estimates or off to hide",function(query) app.MapCommand("ship "..(query or "")) end)
    host:AddCommand("tram","enable the Deeprun Tram layer and frame both stations",function() app.MapCommand("tram") end)
    host:AddCommand("zoom","toggle current zoom or use on, off or report",function(query) app.MapCommand("zoom "..(query or "")) end)
    host:AddCommand("perf","toggle map timing or use report, reset or off",function(query) app.MapCommand("perf "..(query or "")) end)
    host:AddCommand("find","search places and saved pins",function(query) app.MapCommand("find "..(query or "")) end)
    if app.NewPeople then
        host:AddCommand("online","show online counts by zone",function(query) app.MapCommand("online "..(query or "")) end)
    end
    host:AddCommand("favorites","show favorite pins",function(query) app.MapCommand("favorites "..(query or "")) end)
    host:AddCommand("nearby","sort saved pins by distance",function(query) app.MapCommand("nearby "..(query or "")) end)
    host:AddCommand("pins","show saved pins",function() app.MapCommand("pins") end)
    host:AddCommand("pin","review a pin at your position",function() app.MapCommand("pin") end)
    host:AddCommand("layers","toggle the layers panel",function() app.MapCommand("layers") end)
    host:AddCommand("quiet","hide or restore extras",function() app.MapCommand("quiet") end)
    host:AddCommand("explore","show exploration progress",function(query) app.MapCommand("explore "..(query or "")) end)
end

host.launcher=app.BazLauncher:Create({
    name=name,icon="Interface\\Icons\\INV_Misc_Map_01",defaultAngle=185,
    version=function() return host.version end,
    store=function() return BazMapDB end,
    settings=function() host:ShowOptions() end,
    rightClick={"toggle the map",function() app.MapCommand("") end},
    middleClick={"find your character",function() app.MapCommand("me") end},
})
host.launcher:AddToSettings(host.settingsSpec)

host:RegisterUserGuide(name,{
    title=name,intro="Press **M** or type **/bazmap** to open the map. Use **/bazmap settings** to customize it.",
    pages=app.atlas and {
        {title="Quick start",blocks={
            {type="paragraph",text="Drag to pan. Scroll to zoom at the pointer. Click **Find Me** to return to your character. Shift-click it to keep your zoom on the same map."},
            {type="paragraph",text="Type **Goldshire** in search and press Enter. Try **bank IF** for a banker in Ironforge. Choose a result to review it."},
            {type="paragraph",text="Shift-click the terrain to drop a pin. Name it and choose **Save** or press Escape to cancel. Open **Pins** to find it again."},
            {type="paragraph",text="Click the magnifier for **Layers → Presets** to try a view. Right-click **Layers** for a clear look at the terrain. Right-click it again to bring the icons back."},
        }},
        {title="Recent changes",blocks={
            {type="paragraph",text="**069** · Type **online** in search to list occupied zones or **online SW** for Stormwind. Hover for character names and select a row to open the zone."},
            {type="paragraph",text="**068** · Try **People by zone** in settings to see where friends and guildmates are online."},
            {type="paragraph",text="**067** · Type **/bazmap guide** for this manual or **/bazmap help** for commands."},
            {type="paragraph",text="**066** · Try **Town** near the Stormwind auction house or **Travel** at world zoom."},
            {type="paragraph",text="**064–065** · Panning takes fewer marker checks. Type **/bazmap perf** to measure redraw times."},
            {type="paragraph",text="**062–063** · Keep chat visible over the map. Choose **Copy → Chat draft** on a pin to review its location message before sending."},
        }},
        {title="Layers and presets",blocks={
            {type="paragraph",text="Under **People by zone** in settings, enable in-game friends, Battle.net friends or guildmates. Hover the blue count near a zone name to see characters. Each count belongs to the zone as a whole. Open the relevant roster if it seems stale. BazMap sends no location messages."},
            {type="paragraph",text="**Personal** uses your saved settings. Choose **Travel** for flights, transport routes and instance entrances. Zoom in for **Town** services or **Training** for your class, professions, weapons and riding."},
            {type="paragraph",text="A plus on the tracking magnifier marks a temporary preset. Click it to adjust individual layers. Right-click the preset name at the top of the panel or close the map to return to Personal. Your shortcut list stays saved."},
            {type="paragraph",text="An asterisk on the tracking magnifier means extras are hidden. Right-click it to restore the active view. Your position, destination and planned flight can stay visible."},
            {type="paragraph",text="Shift-click a setting in **Layers** to add a shortcut beside it. Shift-click the shortcut to remove it. Right-click a multi-choice icon to cycle backwards. Click the page number for more shortcuts."},
            {type="paragraph",text="Choose **Layers → Group** to see party or raid members. Hover a dot for names. A number means several people are close together. A line points back to a position under your arrow or another icon. Unavailable locations are hidden."},
        }},
        {title="Find places",blocks={
            {type="paragraph",text="Search for a place or saved pin. Press Enter for the first result or use the arrow keys to select another. Try **SW**, **IF**, **STV** or **/bazmap find Goldshire**. A ~ before a zone name means its border is estimated. Fishing numbers are rough skill targets."},
            {type="paragraph",text="If a place name is off by one letter, check **Did you mean?**. Coordinate searches still need the correct zone name or shortcut. For saved pins, combine words in any order from the name, note, zone and color. Try **SW red bank**."},
            {type="paragraph",text="Paste one coordinate pair into search, such as **SW 62 70** or **/way #1429 42.5 65.1 Crossroads**. Check the zone and press Enter to review a new pin. Escape cancels."},
            {type="paragraph",text="Search **level** for zones in your range or **level 30** to plan ahead. Gold means you are in range, red means you are below it and green means you are above it. Hover a result for details."},
            {type="paragraph",text="Search **Crystal Lake** or **Elwynn mine**. Choose an area to center it, or Shift-click a result to review a pin. The coordinates are approximate area centers, including for caves. Area data from OpenMap."},
            {type="paragraph",text="Use **Maps** to choose either continent, the Maelstrom or Zephras Isle. Try **/bazmap ironforge** to zoom straight into the city on Azeroth."},
        }},
        {title="Pins and sharing",blocks={
            {type="paragraph",text="Use **/bazmap pin** to review a pin at your current location. Save it or press Escape to cancel."},
            {type="paragraph",text="Shift-click a zone to place a pin, name it and choose Save. Click a pin or choose it under Pins to edit or delete it. **Navigate** saves the pin and sends it to BazGPS. Without BazGPS, **Track** follows the destination on this map."},
            {type="paragraph",text="Hover a quest marker for one second to see quest details. Click to make it the BazGPS destination. The trail uses BazGPS map and animation settings. Hide markers under **Map view**."},
            {type="paragraph",text="Check **Favorite** and save to keep a pin at the top of **Pins**. Right-click **Pins** or type **/bazmap favorites** to see only favorites. Search by name, zone, color or note. Choose **All Pins** to widen the same search."},
            {type="paragraph",text="Choose **Near Me** in Pins or type **/bazmap nearby** to sort by direct distance. The order stays put while you move. Other maps come last with zone names. **Reset Sort** restores your usual order."},
            {type="paragraph",text="The header shows compass direction and straight-line distance. Click it to visit the pin or right-click to stop tracking. Stop keeps your saved pin. Choose meters or automatic tracking under **Destinations**."},
            {type="paragraph",text="Press Tab to add a private note and choose a color. Hover a saved pin to read it. Open **Pins** to filter by name, zone, note or color. Escape discards edits. Only the name and location go to BazGPS."},
            {type="paragraph",text="Choose **Copy** on a pin for its name and coordinates. **Chat draft** prepares a message in an empty chat box. Check the channel before sending. Notes stay private. Paste a received line into search or Pins to review it."},
            {type="paragraph",text="Where supported, **Copy → Set waypoint** places the pin on the game map. Click **Replace** to confirm changing an existing waypoint. **Chat draft** can use a matching game link without moving your waypoint."},
        }},
        {title="Services and trainers",blocks={
            {type="paragraph",text="Search for **bank IF**, **AH SW**, **inn Goldshire**, **stable**, **vendor**, **spirit**, **mail**, **repair SW** or a name. Open **Layers → Services** for icons. Click a numbered icon to choose a nearby service. The ~ marks reported positions. Coverage is incomplete. Data from Efficient Games via Waypoint Tracker and BazGPS."},
            {type="paragraph",text="Under **Layers → Services**, cycle **Ammunition** to show all recorded sellers, arrows or bullets. Hover to see reported stock. Try **arrows Booty Bay**, **bullets IF** or **Jagged Arrow SW**. Missing listings do not rule out a sale. A ? indicates unconfirmed faction access."},
            {type="paragraph",text="Open **Layers → Trainers** for class, profession and specialty icons. Search **my trainer**, **mage trainer SW**, **mining IF** or **2h swords**. A ? indicates unconfirmed faction access. Weapon skills are based on recorded lessons and may be incomplete."},
        }},
        {title="Getting around",blocks={
            {type="paragraph",text="Right-click **Find Me** or type **/bazmap hearth** to check your Hearthstone. **Last bind** marks where you stood when you set it. A ~ marks an estimated inn or area. Select a location to review a pin."},
            {type="paragraph",text="Search **boat to Auberdine**, **zeppelin**, **airship** or **tram**. Hover to see the next stop and any onward leg. Click to review a departure pin or Ctrl-click to see the next stop. Type **/bazmap tram** to show both stations. Tripview timings are estimates."},
            {type="paragraph",text="Try **flight SW**, **fp learned** or **fp missing**. Green flight masters are confirmed on this character. Visit a flight master to update the list. **Distant** and **Unchecked** both need confirmation."},
            {type="paragraph",text="Hover over a boarding point for estimates. Type **/bazmap ship next** for departures nearby or add a port name such as Menethil. Under Key Bindings → BazMap, assign Record transport arrival and Record transport departure for one-key timing. Type **/bazmap ship arrive** when the ship stops or **/bazmap ship depart** when it moves. While aboard, **/bazmap ship offset** compares your position to the nearest estimated boat or airship. Use **/bazmap ship times** for Stormwind timings, **/bazmap ship routes** for route codes and **/bazmap ship undo** to correct a mistake."},
            {type="paragraph",text="Use **/bazmap ship replay sw** to check earlier predictions against your recorded arrivals and departures. Add the stop number for one pier. For example, **/bazmap ship replay sw 2** shows Stormwind Harbor."},
            {type="paragraph",text="Type **/bazmap ship** for an animated departure, **/bazmap ship stormwind** for the return or **/bazmap ship world** for the crossing. This is a visual preview. Close the map to end it. Use **/bazmap ship live** to restore estimated positions or **/bazmap ship off** to hide them."},
            {type="paragraph",text="In **Public transport → Travel markers**, dim distant stops or choose regional or local zoom for less clutter. Search and numbered flight plans still work at every zoom."},
            {type="paragraph",text="Plan a flight with **fp SW to IF** or Ctrl-click two flight masters. Hover the summary for stops, estimated ride time and base fare. Click the summary to fit the trip on screen. Close it to clear the preview. No ticket is purchased."},
            {type="paragraph",text="During a recognized flight, the map header shows the destination and estimated time left. If the ride takes longer, it switches to elapsed time. **Public transport → Show flight countdown** works independently of **Learn flight times**."},
            {type="paragraph",text="**Flown** means this character completed that route in the current build. Hover a trip to see how many recent rides informed its time. A **~** marks an estimate. Disable **Learn flight times** in **Public transport** to pause timing and use the original estimates."},
        }},
        {title="Caves and instances",blocks={
            {type="paragraph",text="Search **caves** or **caves Elwynn**. Select **~Entrance** to review a pin estimated from terrain. Use **Map** or Shift-click to see the interior. **Interior** entries open the chart directly. Use the arrows for more pages."},
            {type="paragraph",text="In a mapped cave, **Find Me** opens your chart and shows your position when available. Paging ahead pauses floor changes. **Back** restores the previous view. Shift-click **Find Me** to locate yourself on the surface. Turn on **Open cave maps with M** in Map view for automatic opening."},
            {type="paragraph",text="Try **SM cath**, **dungeon 30**, **raid** or **entrance Stormwind**. Hover for directions and suggested group levels. Click to review a pin at the approach. For The Drowned City choose **Dungeon** to find the dive or **Map** to see the ruins."},
            {type="paragraph",text="When an instance result has a **Map** button, click it or press Shift-Enter for a static floor plan. Use the arrows for other floors, drag to pan and scroll to zoom. **Fit** resets the view. **Back** or right-click returns to the list. Floor plans have no live player marker."},
            {type="paragraph",text="Hover over a floor or boss in **Index** to preview it. Each floor remembers its pan and zoom until you leave. **Bosses (approx.)** uses reported positions that can differ in Forever. Select one to see the skull. **Fit** clears it and resets that floor."},
            {type="paragraph",text="Inside a supported dungeon or raid, **Find Me** or **/bazmap me** opens its static plan. Choose a floor from Index if needed. **Back** returns to your surface view. Enable **Open dungeon and raid plans with M** in Map view to go straight to the plan."},
            {type="paragraph",text="Search **bg** for static battleground previews, or type **AV**, **AB**, **DSI** or **WSG**. Click a result, then use Index to browse the other maps. Use the live world map during a match for objectives and team positions."},
        }},
        {title="Explore and draw",blocks={
            {type="paragraph",text="Choose **Maps → Explore** to see discoveries on this character. Click **Fog** to shade remaining outdoor areas at local zoom. Adjust color and strength in **Map view**. Try **explore Elwynn** or **explore here**. Select an area to review a pin and see its approximate boundary. Unknown means the client did not return usable progress."},
            {type="paragraph",text="Choose **Maps → Draw** or **/bazmap draw** to sketch on a terrain map. Click **Pen** to cycle through line, arrow, circle, stamp and eraser. Drag to draw and right-drag to pan. For a stamp, click the symbol to change it, then click on the map. Right-click a tool to cycle backward."},
            {type="paragraph",text="Choose **Draw** on a pin to save the pin and add marks to it. Only this character sees them. Deleting a shared pin removes its drawings across characters. **Clear** affects only the drawing you opened. Click **Done** to browse again. Right-click **Layers** to hide extras."},
        }},
        {title="Your location",blocks={
            {type="paragraph",text="Panning or searching pauses **Follow player**. Click **Find Me** or type **/bazmap me** to resume it when enabled."},
            {type="paragraph",text="Under **Map view**, start on your character at local or previous zoom, fit your zone, open the world or restore your last view. Choose **Last view if in sight** to return to your character when you move out of view. Browsing a restored view pauses follow."},
            {type="paragraph",text="A dot means facing is unavailable. If the game cannot provide a location or the map has no coverage there, the marker disappears."},
            {type="paragraph",text="Use **Player marker** to change the arrow size or hide it."},
            {type="paragraph",text="Hard to see an icon on snow? Try **Terrain brightness** at 75% in **Map view**. Return to 100% for the original colors."},
            {type="paragraph",text="To see the road through the map, lower **Opacity while moving** in **Map view**. Point at the map to read it. While steering with the mouse, the hidden pointer won't keep it opaque."},
        }},
        {title="Window and controls",blocks={
            {type="paragraph",text="Drag the title bar to move the window or the gold grip to resize it. BazMap remembers both across reloads."},
            {type="paragraph",text="Use the arrow beside Close or double-click the title bar to toggle fullscreen."},
            {type="paragraph",text="Lock the window in settings. Use **/bazmap resetwindow** to restore its size and position. Reset on the map returns to the overview."},
            {type="paragraph",text="Under **Mouse and zoom**, choose a zoom limit, middle-click to find yourself or click to zoom. Click a name or highlighted zone to zoom in. Right-click to go back one level."},
            {type="paragraph",text="Under **Map view → Chat over the map**, choose **Typing and fullscreen chat** to keep chat windows visible while maximized. **While typing** shows only the active chat input over the map. Choose **Off** to leave layering to your chat addon."},
            {type="paragraph",text="Search for **BazMap** under **Key Bindings** to assign shortcuts. Binding **Toggle BazMap** releases the automatic M shortcut. To keep M for the world map, turn off **Use M to open BazMap**."},
            {type="paragraph",text="In battlegrounds and arenas, **M** keeps the live world map if assigned there. **/bazmap** still opens terrain. Turn off **Use the stock map in PvP matches** to keep the automatic BazMap shortcut everywhere."},
            {type="paragraph",text="BazLib starts in the addon compartment. Under Launcher choose the minimap button, compartment or Off."},
            {type="paragraph",text="Left-click the launcher for settings, right-click for the map, or middle-click to find yourself."},
        }},
        {title="Troubleshooting",blocks={
            {type="paragraph",text="**/bazmap zoom** toggles the live zoom readout. The complete map is 1.00x. Use **/bazmap zoom report** for a precise value in chat."},
            {type="paragraph",text="Type **/bazmap perf** to sample frame rate and terrain redraws. Pan and zoom, then type it again for a local summary. **/bazmap perf reset** starts a fresh sample. **/bazmap perf report** prints results without stopping. No timings are saved."},
            {type="paragraph",text="Spot a terrain issue? **Ctrl-Shift-click** the spot, or right-click **Maps** to mark the centre. Copy the link and open it in your browser while the local BazMap preview is running. The link includes the build, view and marked point. It omits your name and pin notes."},
            {type="paragraph",text="Try **/bazmap Stormwind 62 70** or **/bazmap 42.5 65.1** for Elwynn. Reset clears the temporary pin. Use **/bazmap errors** to review recorded errors."},
        }},
    } or {
        {title="Terrain preview",blocks={
            {type="paragraph",text="Drag to pan and scroll to zoom. Use **/bazmap me** to return to your character when the position is available."},
            {type="paragraph",text="Try **/bazmap Stormwind 62 70** or **/bazmap 42.5 65.1** for Elwynn. Reset clears the temporary pin."},
            {type="paragraph",text="Drag the title bar to move the window or the gold grip to resize it. Use **/bazmap resetwindow** to recover the original layout."},
        }},
    },
})

host:OnInitialize(function()
    host:RegisterOptionsTable(name,{name=name,type="group",args={}})
    host:AddToSettings(name,name)
    local key=name.."-General"
    host:RegisterOptionsTable(key,function()
        return host:BuildOptionsTableFromSpec(name,{name="General",headers=true,
            intro="Press M to open the map. Find Me returns to your character at local zoom."})
    end)
    host:AddToSettings(key,"General",name,1)
    host.launcher:Initialize()
    app.ApplySettings()
end)
host:OnSettingChanged(function(key)
    if key=="*" or key=="useMapKey" or key=="nativeMatchMap" then app.UpdateBinding() end
    if key=="*" then app.ResetWindow() end
    app.ApplySettings(key=="*")
    if host.RefreshVisibleOptions then host:RefreshVisibleOptions() end
end)
