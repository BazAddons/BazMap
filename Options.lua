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

local Section,Add,Button=host:NewSettingsSpec()

Section("view","Opening the map",1)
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
if app.atlas then
    Add("view","openInstance","Open dungeon and raid plans with M","toggle",false,{
        desc="Inside a supported instance, open its static map. If the floor is unclear, pick one from the index. Find Me works either way."})
    Add("view","openCave","Open cave maps with M","toggle",false,{
        desc="Open the current interior when Forever reports a known cave map. Find Me works with this off. Shift-click Find Me for the surface."})
end
Section("windowControls","Window",3)
if app.atlas then
    Add("windowControls","mapChat","Chat over the map","select","typing",{
        values={typing="While typing",full="Typing and fullscreen chat",off="Off"},sorting={"typing","full","off"},
        desc="Keep the active chat input above the map. Fullscreen chat also shows the regular chat windows while maximized. Off leaves frame order alone."})
end
Add("windowControls","lockWindow","Lock window size and position","toggle",false,{
    desc="Prevent moving and resizing the window. Panning, zoom and fullscreen still work."})
Button("windowControls","resetWindow","Restore window size and position",function() app.ResetWindow() end,{
    desc="Center the window at its original size. Keep your pins and other settings."})
Section("reset","Start over",90)
Button("reset","resetAll","Reset BazMap settings",function() host:ResetSettings() end,{
    confirm=true,confirmText="Reset the map and player settings? Your pins and launcher choice are kept."})

Section("terrain","Terrain and motion",1)
Add("terrain","terrainBrightness","Terrain brightness","slider",1,{
    min=.5,max=1,step=.05,format="percent",
    desc="Dim terrain and water to make markers stand out. Labels, routes, pins and your arrow keep their original colors."})
Add("terrain","movingOpacity","Opacity while moving","slider",1,{
    min=.4,max=1,step=.05,format="percent",
    desc="Lower this to see through the map while moving. Point at the map or stop to restore full opacity."})
Add("terrain","animateStorm","Animate the Maelstrom","toggle",true,{
    desc="Turn this off to freeze the whirlpool and load only its current animation sheet."})
if app.atlas then
    if app.NewCutaways then
        Add("terrain","caveCutaways","Show underground cutaways","toggle",true,{
            desc="Reveal caves, mines and tunnels as you zoom in on the terrain."})
    end
    Add("terrain","oceanDetail","Show ocean detail","toggle",true,{
        desc="Shade the coasts and deep ocean on Azeroth. Turn this off for the original flat blue water."})
    Section("labels","Names and coordinates",2)
    Add("labels","labels","Show place names","toggle",true,{desc="Names change with the zoom level."})
    Add("labels","zoneHighlight","Highlight zones on hover","toggle",true,{
        desc="Click a highlighted zone to fit it in the map. Boundaries are approximate on tilted terrain."})
    Add("labels","coordinates","Show coordinates","toggle",true,{desc="Compare your position with the cursor. A tilde marks an estimated zone or fishing target."})
    Add("labels","fishingLevel","Fishing level","select","always",{
        values={always="Always",pole="Fishing pole equipped",never="Never"},sorting={"always","pole","never"},
        desc="Show the zone's estimated fishing skill in the cursor readout and place tooltips."})
    if app.exploreZones then
        Section("fog","Exploration fog",3)
        Add("fog","discoveryTint","Exploration fog color","select","night",{
            values={night="Midnight Blue",sepia="Sepia",blue="Blue",violet="Violet"},
            sorting={"night","sepia","blue","violet"},
            desc="Toggle fog on the map toolbar or in Maps → Explore. It shades unexplored areas at every zoom level."})
        Add("fog","discoveryOpacity","Exploration fog strength","slider",.95,{
            min=.1,max=1,step=.05,format="percent",
            desc="Lower this to see roads through the fog. At 100% it covers terrain inside estimated discovery boundaries."})
    end
end
Section("player","Player marker",4)
Add("player","showPlayer","Show player marker","toggle",true,{
    desc="Show your location and facing when the game provides them."})
Add("player","arrowSize","Arrow size","slider",40,{
    min=20,max=72,step=2,live=true,disabled=function() return not host:Get("showPlayer") end,
    desc="Size of your marker at every zoom level."})

Section("follow","Centering and zoom",1)
Add("follow","followPlayer","Follow player","toggle",true,{
    desc="Keep your character centered after opening at your position or using Find Me. Pan or browse to pause."})
Add("follow","openingZoom","Local zoom","slider",1,{
    min=.5,max=2,step=.1,format="percent",
    desc="Zoom used when centering on you, including Find Me. Cities start closer."})
if app.atlas then
    Section("mouse","Mouse controls",2)
    Add("follow","zoomLimit","Maximum zoom","select","normal",{
        values={wide="Wider (75%)",normal="Normal (100%)",close="Closer (150%)",extra="Closest (200%)"},
        sorting={"wide","normal","close","extra"},
        desc="Closer views enlarge the terrain. Fine details may look softer."})
    Add("mouse","clickZoom","Left-click empty terrain to zoom","toggle",false,{
        desc="Zoom in at the pointer even away from place names and highlighted zones."})
    Add("mouse","zoomBack","Right-click to zoom out","toggle",true,{
        desc="Return to the previous view after clicking a place. After manual navigation, zoom out one step at the pointer."})
    Add("mouse","middleFind","Middle-click to find me","toggle",false,{
        desc="Center on your character at the current zoom. A different map uses local zoom."})
    Section("navigation","Pins and destinations",3)
    Add("navigation","showPins","Show saved pins","toggle",true,{desc="You can still find hidden pins in search."})
    Add("navigation","trackNew","Track newly saved pins","toggle",false,{
        desc="Start tracking when you save a new pin. With BazGPS enabled this replaces its current destination."})
    Add("navigation","useMeters","Show distance in meters","toggle",false,{
        desc="Show straight-line distance in meters instead of yards in the map header."})

    Section("markers","Map icons",1)
    Add("markers","poiSize","Map icon size","select","normal",{
        values={small="Small",normal="Normal",large="Large"},sorting={"small","normal","large"},
        desc="Set the size and spacing of services, transport and instance markers."})
    Add("markers","questMarkers","Show quest markers","toggle",true,{desc="Zoom in and hover to preview quest areas. Click to track a quest, then click it again to stop."})
    Add("markers","questAreaScope","Blue quest areas","select","all",{
        values={all="All Zones",current="Current Zone Only"},sorting={"all","current"},
        disabled=function() return not host:Get("questMarkers") end,
        desc="Current Zone Only follows your character as you travel. Panning the map keeps the same zone. Quest pins and routes stay visible."})
    Add("markers","entrances","Dungeon and raid approaches","select","off",{
        values={off="Hidden",all="Both",dungeons="Dungeons",raids="Raids"},sorting={"off","all","dungeons","raids"},
        desc="Show where to approach an instance. Click a shared entrance to choose a wing. Search works with markers hidden."})
    Section("people","Players and groups",2)
    Add("people","groupMembers","Party and raid members","select","off",{
        values={off="Hidden",both="Party and raid",party="Party only",raid="Raid only"},sorting={"off","both","party","raid"},
        desc="Show class-colored dots for current group members on the surface map. No location messages are sent."})
    if app.NewPeople then
        Add("people","friendZones","In-game friends","toggle",false,{
            desc="Count online friends by roster zone. Hover the count for character names. BazMap sends no messages."})
        Add("people","battleZones","Battle.net friends","toggle",false,{
            desc="Include characters on the same game version and faction. Only character names appear."})
        Add("people","guildZones","Guild members","toggle",false,{
            desc="Count online guildmates in known zones. A character on several lists counts once. Open the guild roster if it is out of date."})
    end
    if app.gatherOptions then
        Section("gathering","Gathering",10)
        for _,s in ipairs(app.gatherOptions) do
            Add("gathering",s[1],s[2],"toggle",false,{desc=s[4].." Historical locations only."})
        end
    end

    Section("routes","Markers and routes",1)
    Add("routes","travelZoom","Travel markers","select","all",{
        values={all="All zoom levels",dim="Dim at a distance",regional="Regional zoom",["local"]="Local zoom"},
        sorting={"all","dim","regional","local"},
        desc="Choose when enabled stops, flight masters and instance entrances appear. Search and numbered flight plans stay available at every zoom."})
    Add("routes","transportRoutes","Preview routes on hover","toggle",true,{
        desc="Trace the selected sailing or flight. Faint dots link separate stretches of a journey across Azeroth."})
    Section("flights","Flight paths",2)
    Add("flights","flightMasters","Flight masters","select","off",{
        values={off="Hidden",all="All",learned="Learned only",unconfirmed="Unconfirmed only"},
        sorting={"off","all","learned","unconfirmed"},
        desc="Green means learned by this character. Open a flight master's map to update. Search includes hidden stops."})
    Add("flights","flightCountdown","Show flight countdown","toggle",true,{
        desc="Show the destination and estimated time left on the open map. If the estimate runs out, show elapsed time. Works with flight learning off."})
    Add("flights","personalFlightTimes","Learn flight times","toggle",true,{
        desc="Time completed rides on this character. Use recent trips for matching routes in this build. Turn off to stop recording and use built-in estimates."})
    Section("transport","Scheduled transport",3)
    Add("transport","boats","Boats","toggle",false,{desc="Show ferry docks and sea crossings available to your faction."})
    Add("transport","zeppelins","Zeppelins","toggle",false,{desc="Show Horde zeppelin towers."})
    Add("transport","airships","Airships","toggle",false,{desc="Show airship stops serving Zephras Isle."})
    Add("transport","trams","Deeprun Tram","toggle",false,{desc="Show the projected underground route and stations between Stormwind and Ironforge."})
    Add("transport","shipEstimates","Animated transport estimates","toggle",true,{
        desc="Animate boats, airships and trains using server time. All countdowns are estimates. Actual arrivals may differ."})

    if app.ForeverServices then
        Section("services","Local services",4)
        Add("services","serviceZoom","Show services at","select","local",{
            values={early="Wider view",["local"]="Local zoom",close="Close zoom"},sorting={"early","local","close"},
            desc="Choose when nearby service icons appear as you zoom in."})
        Section("vendors","Vendors and repairs",6)
        Add("services","mailboxes","Show mailboxes","toggle",false,{
            desc="Show nearby mailboxes at local zoom. Search for mail even while icons are hidden."})
        Add("vendors","repairs","Show repair vendors","toggle",false,{
            desc="Show nearby repairs at local zoom. Search for repair or a vendor name. Positions are approximate."})
        Section("town","Town services",5)
        for _,s in ipairs(app.serviceLayers or {}) do
            Add(s[2]=="vendors" and "vendors" or "town",s[2],s[3],"toggle",false,{desc=s[4]})
        end
        if app.ammo then
            local s=app.ammo.option
            Add("vendors",s[1],s[2],"select","off",{values=s[4],sorting=s[3],desc=s[5]})
        end
        if app.training then
            Section("trainers","Class and profession trainers",1)
            for _,s in ipairs(app.training.options) do
                Add("trainers",s[1],s[2],"select","off",{values=s[4],sorting=s[3],
                    desc="Filter trainer icons at local zoom. Search includes hidden trainers."})
            end
            Section("specialists","Specialist trainers",2)
            for _,s in ipairs(app.training.switches) do
                Add("specialists",s[1],s[2],"toggle",false,{desc=s[4]})
            end
        end
    end
end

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
    host:AddCommand("tiles","toggle tile borders or use on or off",function(query) app.MapCommand("tiles "..(query or "")) end)
    if app.ReportQuestAreas then
        host:AddCommand("areas","report quest areas and trace counts, optionally for one quest ID",app.ReportQuestAreas)
    end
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

-- Use BazLib's manual blocks. Keep examples in the left column so players
-- can scan for a command without reading every explanation.
local function reference(left,right,rows)
    return {type="table",columns={left,right},columnWidths={.36,.64},rows=rows}
end
local function steps(items) return {type="list",ordered=true,items=items} end
local function note(style,text) return {type="note",style=style,text=text} end
local function paragraph(text) return {type="paragraph",text=text} end

host:RegisterUserGuide(name,{
    title=name,
    intro="Press **M** or type **/bazmap** to open the map. Use **/bazmap settings** to customize it and **/bazmap guide** to come back here.",
    pages=app.atlas and {
        {title="Quick start",blocks={
            steps({
                "Type **Goldshire** in the search box and press **Enter**. Scroll over the inn to zoom in. Drag to pan.",
                "**Shift-click** the terrain, name the pin and choose **Save**. Open **Pins** beside search to find it again.",
                "Click **Find Me** to return to your character. Hold **Shift** to keep your zoom on the same map.",
            }),
            reference("On the map","What happens",{
                {"Click a name or highlighted zone","Zoom in on that place. Right-click to go back one level."},
                {"**Maps**","Jump to a continent, the Maelstrom or Zephras Isle, or open Explore and Draw."},
                {"**Reset**","Return to the overview and clear the temporary pin."},
                {"Right-click **Find Me**","Check your Hearthstone location. Last bind marks where you stood when you set it."},
            }),
            note("tip","Try **bank IF** to find a banker in Ironforge. You can search for services even when their icons are hidden."),
        }},
        {title="Find places",blocks={
            paragraph("Use the arrow keys to select a result and **Enter** to open it. Shift-click a place to review a pin. Press **Escape** to cancel."),
            reference("Try in search","What to look for",{
                {"**SW**, **IF**, **STV**","Stormwind, Ironforge or Stranglethorn Vale. Try **/bazmap ironforge** directly in chat."},
                {"**Crystal Lake**, **Elwynn mine**","Areas by name or zone. OpenMap supplies approximate centers."},
                {"**level**, **level 30**","Zones for your level or a future level. Gold means in range, red means below it and green means above it."},
                {"**SW red bank**","Saved pins matching the zone, color, name or note in any word order."},
                {"**SW 62 70**","Review the location before saving. Coordinate searches need an exact zone name or shortcut."},
            }),
            note("tip","Paste one coordinate pair into search, including lines like **/way #1429 42.5 65.1 Crossroads**. Check the zone before saving."),
            paragraph("Check **Did you mean?** for misspellings. A **~** marks an approximate location or boundary. Fishing numbers are suggested skill levels."),
        }},
        {title="Pins and sharing",blocks={
            steps({
                "Shift-click a spot or type **/bazmap pin** to use your position.",
                "Name the pin. Press **Tab** for a private note, choose a color and tick **Favorite** to keep it at the top.",
                "Choose **Save**. Click the marker or select it under **Pins** to edit or delete it.",
            }),
            reference("In Pins","How to use it",{
                {"**Favorites**","Right-click Pins or type **/bazmap favorites**. Choose All Pins to widen the same search."},
                {"**Near Me**","Sort by direct distance with other maps last. The order stays fixed as you move. **Reset Sort** restores it."},
                {"**Copy**","Copy the name and coordinates. Paste a received location into search or Pins to review it."},
                {"**Set waypoint**","Where supported, use Copy to place a game waypoint. Choose Replace to confirm changing an existing one."},
            }),
            note("info","**Copy → Chat draft** fills an empty chat box. Check the channel before sending. Your pin notes stay private."),
        },children={
            {title="Follow a destination",blocks={
                paragraph("Choose **Track** to follow a pin on this map. With BazGPS installed, **Navigate** saves the pin and sends its name and location to BazGPS."),
                paragraph("Click the direction and distance in the header to visit the pin. Right-click to stop tracking and keep the pin. Under **Controls**, use {setting:trackNew} or {setting:useMeters}."),
                paragraph("Hover a quest marker for a second to read the details. Blue areas show where to complete objectives when available. Click to route with BazGPS and click again to stop. Under **Layers**, use {setting:questMarkers} to toggle pins and {setting:questAreaScope} to limit blue areas to your current zone."),
            }},
        }},
        {title="Layers and presets",blocks={
            paragraph("Click the tracking magnifier beside Pins and choose **Presets**. A **+** marks a temporary preset. Right-click the preset name or close the map to return to Personal."),
            reference("Preset","When to use it",{
                {"**Personal**","Show the layers you saved."},
                {"**Travel**","Compare flights, transport routes and instance entrances at world zoom."},
                {"**Town**","Zoom in near a city center to see local services."},
                {"**Training**","Find class, profession, weapon and riding trainers."},
            }),
            note("tip","Right-click the magnifier for a clear view. An asterisk means extras are hidden. Right-click again to restore them. Your position, destination and planned flight can stay visible."),
            paragraph("Shift-click a layer to add a shortcut. Shift-click the shortcut to remove it. Right-click a choice to cycle backward. Click the page number for more shortcuts."),
        },children={
            {title="Find friends and group members",blocks={
                paragraph("Choose **Layers → Group** for party or raid dots. Hover for names. A number groups nearby players. A line connects an offset dot to its position."),
                paragraph("Enable friends or guildmates under **Settings → Layers → Players and groups**. Search **online** or **online SW**. Select a zone or hover its blue count to see names."),
                note("info","Friend and guild counts cover the entire zone. Open the roster to refresh stale information. BazMap sends no location messages."),
            }},
        }},
        {title="Services and trainers",blocks={
            paragraph("Open **Layers → Services** or **Layers → Trainers** for icons. Click a numbered icon to choose from nearby results."),
            reference("Search for","Examples",{
                {"Bank or auction house","**bank IF**, **AH SW**"},
                {"Town services","**inn Goldshire**, **mail**, **stable**, **spirit**"},
                {"Shops and repairs","**vendor**, **repair SW** or a vendor name"},
                {"Ammunition","**arrows Booty Bay**, **bullets IF**, **Jagged Arrow SW**"},
                {"Class or profession","**my trainer**, **mage trainer SW**, **mining IF**"},
                {"Weapon lessons","**2h swords**"},
            }),
            paragraph("Cycle **Ammunition** to filter sellers by arrows or bullets. Hover to check reported stock."),
            note("info","**?** means faction access is unconfirmed. Service locations, stock and weapon lessons can be incomplete. Service data comes from Efficient Games via Waypoint Tracker and BazGPS."),
        }},
        {title="Getting around",blocks={
            reference("Try in search","What you can do",{
                {"**boat to Auberdine**","Hover a dock for the next stop, onward leg and departure time."},
                {"**zeppelin**, **airship**","Click to review the boarding point. Ctrl-click to see the next stop."},
                {"**tram**","Use **/bazmap tram** to see both Deeprun Tram stations."},
            }),
            paragraph("Use **Travel → {setting:travelZoom}** to dim distant stops or limit markers by zoom. Search and flight plans work at every zoom."),
            note("tip","Type **/bazmap ship next** for nearby departures or **/bazmap ship next Menethil** for a specific port. Tripview times are estimates."),
        },children={
            {title="Plan a flight",blocks={
                steps({
                    "Search **flight SW**, **fp learned** or **fp missing**. Green means learned. Visit a flight master to confirm Distant or Unchecked stops.",
                    "Search **fp SW to IF** or Ctrl-click two flight masters. Hover the summary for stops, ride time and base fare.",
                    "Click the summary to fit the route. Close it to clear the preview. Planning a flight never buys a ticket.",
                }),
                paragraph("Under **Travel**, {setting:flightCountdown} shows time left, then elapsed time if the flight runs long. **Flown** marks routes completed by this character in this build. Hover for the number of rides. Turn off {setting:personalFlightTimes} to use built-in times."),
            }},
        }},
        {title="Caves and instances",blocks={
            reference("Search","Open a map",{
                {"**caves Elwynn**","Choose ~Entrance for a pin. Use Map or Shift-click for the interior. Interior results open directly."},
                {"**SM cath**, **dungeon 30**, **raid**","Hover for directions and levels. Click for the approach or use Map or Shift-Enter for a floor plan."},
                {"**entrance Stormwind**","For The Drowned City, choose Dungeon for the dive or Map for the ruins."},
                {"**bg**, **AV**, **AB**, **DSI**, **WSG**","Browse battleground previews. Use the live game map during a match for team positions and objectives."},
            }),
            paragraph("Inside a supported cave or instance, click **Find Me** or type **/bazmap me**. For automatic opening, use {setting:openCave} or {setting:openInstance} under **General**."),
            note("info","Cave charts can show your position. Paging ahead pauses floor changes. Shift-click Find Me for the surface. Dungeon and raid plans are static."),
        },children={
            {title="Read a floor plan",blocks={
                {type="list",items={
                    "Hover a floor or boss in **Index** to preview it. Select a boss to mark its reported position with a skull.",
                    "Use the arrows to change floors. Each floor keeps its pan and zoom until you leave.",
                    "**Fit** clears the skull and resets the floor. **Back** or right-click returns to the previous view.",
                }},
            }},
        }},
        {title="Explore and draw",blocks={
            paragraph("Open **Maps → Explore** or search **explore here** or **explore Elwynn**. Select an area to see its approximate boundary and review a pin. Unknown means the game has no progress to report."),
            paragraph("Turn on **Fog of war** on the toolbar to shade undiscovered outdoor areas. Adjust the color and strength under **Display**."),
        },children={
            {title="Sketch a route",blocks={
                steps({
                    "Open **Maps → Draw** or type **/bazmap draw**. Choose **Draw** on a pin to save it and attach a sketch.",
                    "Click **Pen** to cycle through lines, arrows, circles, stamps and the eraser. Right-click to cycle backward.",
                    "Drag to draw and right-drag to pan. For a stamp, choose a symbol and click the map. Click **Done** to browse again.",
                }),
                note("warning","Only this character sees the drawing. **Clear** affects the open drawing. Deleting a shared pin removes its drawings across characters."),
            }},
        }},
        {title="Your location",blocks={
            paragraph("Panning or searching pauses {setting:followPlayer}. Click **Find Me** or type **/bazmap me** to resume following when enabled."),
            reference("In settings","What to change",{
                {"**General**","{setting:openView} defaults to {default:openView}. Choose Last view if in sight to return to your character after moving offscreen."},
                {"**Controls**","Change {setting:openingZoom} or {setting:zoomLimit}. Enable {setting:middleFind} for quick recentering."},
                {"**Display**","Adjust {setting:arrowSize} or toggle {setting:showPlayer}. A dot means facing is unknown. The marker disappears if location is unavailable."},
            }),
            note("tip","On snow, lower {setting:terrainBrightness} from {default:terrainBrightness} to 75%. To see the road while running, lower {setting:movingOpacity}. Point at the map to read it at full opacity."),
        }},
        {title="Window and controls",blocks={
            reference("Action","How",{
                {"Move or resize","Drag the title bar or the gold corner grip. Use **General → {setting:lockWindow}** to keep the layout."},
                {"Toggle fullscreen","Double-click the title bar or click the arrow beside Close."},
                {"Restore the window","Type **/bazmap resetwindow**. Your pins stay saved."},
                {"Keep chat visible","Under **General → {setting:mapChat}**, choose Typing and fullscreen chat. While typing shows just the input box."},
                {"Change shortcuts","Search for BazMap in **Key Bindings**. Binding Toggle BazMap releases the automatic M shortcut."},
                {"Change the launcher","Under **General → Launcher**, choose the addon compartment, minimap button or Off. Left-click for settings, right-click for the map or middle-click to find yourself."},
            }),
            note("info","Turn off {setting:useMapKey} to keep M for the game map. With {setting:nativeMatchMap} enabled, M keeps its world map binding during matches. **/bazmap** still opens terrain."),
        }},
        {title="Transport timing",blocks={
            paragraph("Use these optional commands in chat. Under **Key Bindings → BazMap** you can also bind Record transport arrival and Record transport departure."),
            reference("After **/bazmap ship**","What it does",{
                {"**arrive** or **depart**","Record when the ship stops or moves. Use **undo** to correct a mistake."},
                {"**offset**","Compare your position aboard with the nearest predicted boat or airship."},
                {"**times** or **routes**","Review Stormwind timings or list route codes."},
                {"**replay sw 2**","Compare previous predictions with recorded events at Stormwind Harbor. Omit 2 for all stops."},
                {"**stormwind** or **world**","Preview the return or the crossing. Use **/bazmap ship** alone for a departure."},
                {"**live** or **off**","Restore estimated positions or hide them. Closing the map ends a preview."},
            }),
        }},
        {title="Troubleshooting",blocks={
            reference("In chat","What it does",{
                {"**/bazmap help**","List commands. **/bazmap guide** opens this manual."},
                {"**/bazmap errors**","Review recorded errors."},
                {"**/bazmap zoom**","Toggle the zoom readout. The world is 1.00x. Add **report** for a precise value."},
                {"**/bazmap perf**","Start sampling, pan and zoom, then run again for a summary. Add **report** to keep sampling or **reset** to start over. Timings stay in memory."},
                {"**/bazmap Stormwind 62 70**","Check a temporary pin. Try **/bazmap 42.5 65.1** for Elwynn. Reset clears it."},
            }),
            note("info","With the local terrain preview running, Ctrl-Shift-click an issue or right-click Maps to mark the center. Open the copied link in your browser. It includes the build, view and marked point, without your name or notes."),
        }},
        {title="Recent changes",blocks={
            {type="list",items={
                "Search **online** for occupied zones or **online SW** for Stormwind. Enable friends and guildmates under **Layers**.",
                "Try the **Town** and **Travel** presets. Panning now checks fewer markers.",
                "Keep chat visible in fullscreen and review a pin with **Copy → Chat draft** before sending.",
            }},
        }},
    } or {
        {title="Terrain preview",blocks={
            reference("Action","How",{
                {"Browse","Drag to pan and scroll to zoom. Use **/bazmap me** to find your character when available."},
                {"Preview a pin","Try **/bazmap Stormwind 62 70** or **/bazmap 42.5 65.1** for Elwynn. Reset clears it."},
                {"Adjust the window","Drag the title bar to move or the gold grip to resize."},
            }),
            note("tip","Type **/bazmap resetwindow** to restore the original layout."),
        }},
    },
})

-- General also picks up the launcher and any future unassigned sections.
local pages={
    {name="General",skip={},style="tip",
     text="Double-click the title bar to switch between windowed and fullscreen mode."},
    {name="Display",only={terrain=true,labels=true,fog=true,player=true},style="tip",
     text="If icons blend into snow, try setting Terrain brightness to 75%."},
    {name="Controls",only={follow=true,mouse=true,navigation=true},style="tip",
     text=app.atlas and "Scroll to zoom at the pointer. Click a place name to zoom in, or Shift-click the terrain to save a pin."
         or "Drag to pan. Use Find Me to center the map on your character."},
    {name="Layers",only={markers=true,people=true,gathering=true},style="tip",
     text="Shift-click a setting in the map's Layers panel to add a shortcut. Shift-click the shortcut to remove it."},
    {name="Travel",only={routes=true,flights=true,transport=true},style="info",
     text="Open a flight master's map to update your learned stops. Green icons mark stops this character knows."},
    {name="Services",only={services=true,town=true,vendors=true},style="tip",
     text="Search for bank SW or inn Goldshire to find services even when their icons are hidden."},
    {name="Trainers",only={trainers=true,specialists=true},style="info",
     text="These filters control trainer icons at local zoom. Search still finds trainers you hide."},
}

for i=2,#pages do
    for section in pairs(pages[i].only) do pages[1].skip[section]=true end
end

local function registerPage(page,order)
    local key=name.."-"..page.name
    host:RegisterOptionsTable(key,function()
        local group=host:BuildOptionsTableFromSpec(name,page)
        -- Spec notes become plain descriptions. Use BazLib's styled page block.
        group.args._hint={type="note",style=page.style,text=page.text,order=0}
        return group
    end)
    host:AddToSettings(key,page.name,name,order)
end

host:OnInitialize(function()
    host:RegisterOptionsTable(name,{name=name,type="group",args={}})
    host:AddToSettings(name,name)
    local order=0
    for _,page in ipairs(pages) do
        local available=not page.only
        for section in pairs(page.only or {}) do
            if host.settingsSpec.sections[section] then available=true end
        end
        if available then
            order=order+1
            registerPage(page,order)
        end
    end
    host.launcher:Initialize()
    app.ApplySettings()
end)
host:OnSettingChanged(function(key)
    if key=="*" or key=="useMapKey" or key=="nativeMatchMap" then app.UpdateBinding() end
    if key=="*" then app.ResetWindow() end
    if key=="questAreaScope" and app.RefreshQuestAreas then
        app.RefreshQuestAreas()
    else
        app.ApplySettings(key=="*")
    end
    if host.RefreshVisibleOptions then host:RefreshVisibleOptions() end
end)
