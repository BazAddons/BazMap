-- Original Blender artwork. One contiguous page holds the entire rocking
-- cycle for four close or eight normal boat headings. The second texture buffers a turn across pages.
local _,app=...
if not app.atlas then return end
local floor,abs,cos,sin,pi=math.floor,math.abs,math.cos,math.sin,math.pi
local root="Interface\\AddOns\\BazMapSD\\Skin\\Assets\\"
local folder=root.."Ferry"
-- Stormwind's parked ship spans about 103 yards from bowsprit to stern.
-- The rendered hull and spars fill 94-95 of the 128 texels across a pose.
-- Only overview zooms enlarge the silhouette for readability.
function app.BoatSize(scale,span)
    return math.max(38,139*scale/span)
end

local models={}
for _,name in ipairs({"Ferry","Zeppelin","Cutter"}) do
    local files={[-1]=root..name.."Small.blp"}
    for i=0,(name=="Ferry" and 7 or 1) do
        files[i]=root..name..i..".blp"
    end
    local detailPages=name=="Ferry" and 16 or 8
    for i=0,detailPages-1 do files[8+i]=(app.hdArt or root)..name.."Detail"..i..".blp" end
    models[name]=files
end

-- Rotate the sample rectangle inside one cell. Corners stay within the
-- safety margin, even at 45 degrees. A positive bearing points north.
local function wakeFrame(wake,k,angle)
    local u,v=(k%8+.5)/8,(floor(k/8)+.5)/4
    local a,b=cos(angle)*.351,sin(angle)*.351
    local x,y=a-b,a+b
    wake:SetTexCoord(u-x/8,v-y/4, u-y/8,v+x/4, u+y/8,v-x/4, u+x/8,v+y/4)
end

-- Restore the location of the original 256-square frame from the
-- transparent margins omitted by the close-up texture packer.
local function fitPose(sprite,shadow,size,crop)
    local dx,dy=-.018,6/68+.023
    if crop then
        sprite:SetSize(size*crop[3]/256,size*crop[4]/256)
        dx=dx+(crop[1]+crop[3]*.5-128)/256
        dy=dy-(crop[2]+crop[4]*.5-128)/256
    else
        sprite:SetSize(size,size)
    end
    sprite:ClearAllPoints()
    sprite:SetPoint("CENTER",shadow,"CENTER",size*dx,size*dy)
end

function app.AttachVessel(self,view,model)
    local air=model and model~="Ferry"
    local files=models[model or "Ferry"]
    local outlines=app.boatBounds
    if air then outlines=app.airBounds and app.airBounds[model] end
    local closeAcross=air and 8 or 4
    local closePages=64/closeAcross
    local hasDetail=air and outlines or not air and app.boatDetail
    local across=air and 32 or 8
    local pages=64/across
    local phases=air and 8 or 32
    local front,active,pending,lastSize,lastCell,lastHeading,lastX,lastY,lastAlpha,lastText
    local blocked,waitingSince
    local wakeCell,wakeAngle,above,shift,lift,lastTimer,titleWidth,timerWidth
    local function sprite(order)
        local s=view:CreateTexture(nil,"ARTWORK",nil,order)
        if s.SetSnapToPixelGrid then s:SetSnapToPixelGrid(false) end
        if s.SetTexelSnappingBias then s:SetTexelSnappingBias(0) end
        s:Hide()
        return s
    end
    local function load()
        if not self.pages then
            self.shadow=sprite(3)
            self.wake=sprite(3)
            self.pages={sprite(4),sprite(4)}
            -- Forever truncates a newline in a single no-wrap FontString.
            -- Give each row its own unconstrained measurement and anchor.
            local function line(color)
                local f=app.ink.text(view,12,color,"CENTER","OUTLINE")
                f:SetHeight(16)
                f:SetShadowColor(0,0,0,1)
                f:SetShadowOffset(1,-1)
                f:Hide()
                return f
            end
            self.label=line(app.ink.gold)
            self.timer=line({1,.96,.85})
            self.timer:SetPoint("TOP",self.label,"BOTTOM",0,0)
        end
        self.shadow:SetTexture(folder.."Shadow.blp")
        self.loaded=true
    end
    local function bind(index)
        if pending==index or active==index then return end
        local slot=self.pages[front and 3-front or 1]
        local ok=slot:SetTexture(files[index])
        if index>=8 and ok==false then
            pending,blocked=nil,true
            return false
        end
        pending=index
    end
    function self:hide()
        if not self.shown then return end
        for _,s in ipairs(self.pages) do s:Hide() end
        self.wake:Hide()
        if self.leader then self.leader:Hide() end
        self.labelDX,self.labelDY=nil,nil
        self.shadow:Hide()
        self.label:Hide()
        self.timer:Hide()
        self.captionVisible,self.slot,self.reflow=nil,nil,nil
        self.shown=false
        lastAlpha=nil
    end
    function self:release()
        self.landing,self.untilLanding=nil,nil
        self:hide()
        if not self.loaded then return end
        for _,s in ipairs(self.pages) do s:SetTexture(nil) end
        self.wake:SetTexture(nil)
        self.shadow:SetTexture(nil)
        self.loaded=false
        self.small,self.detail,self.outline=nil,nil,nil
        blocked,waitingSince=nil,nil
        front,active,pending,lastCell=nil,nil,nil,nil
        wakeCell,lastHeading=nil,nil
    end
    local function measure(row,text)
        row:SetWidth(0)
        row:SetText(text)
        local width=math.ceil(row:GetStringWidth())+6
        row:SetWidth(width)
        return width
    end
    function self:placeLabel(top,dx,dy)
        if not self.captionVisible then
            self.label:Show()
            self.timer:SetShown(lastTimer~=nil)
            self.captionVisible=true
        end
        if top and lastTimer then dy=dy+16 end
        if above~=top or abs(shift-dx)>.01 or abs(lift-dy)>.01 then
            above,shift,lift=top,dx,dy
            self.label:ClearAllPoints()
            self.label:SetPoint(top and "BOTTOM" or "TOP",self.shadow,"CENTER",dx,dy)
        end
    end
    function self:pointToLabel()
        local dx,dy=self.labelDX,self.labelDY
        local tx=dx-math.max(-self.halfWidth,math.min(self.halfWidth,dx))
        local ty=dy-math.max(-16,math.min(16,dy))
        local len=math.sqrt(tx*tx+ty*ty)
        if len<self.radius+11 then
            if self.leader then self.leader:Hide() end
            return
        end
        if not self.leader then
            self.leader=view:CreateLine(nil,"ARTWORK",nil,3)
            self.leader:SetThickness(1.25)
            self.leader:SetColorTexture(.75,.92,1,.78)
        end
        local x,y=tx-self.size*.018,ty+self.size*.023
        if x~=self.endX or y~=self.endY then
            self.leader:SetStartPoint("CENTER",self.shadow,-self.size*.018,self.size*.023)
            self.leader:SetEndPoint("CENTER",self.shadow,x,y)
            self.endX,self.endY=x,y
        end
        self.leader:Show()
    end
    function self:render(x,y,angle,fade,size,caption,w,viewHeight,managed,timer)
        if not self.loaded then load() end
        local h=floor(angle*32/pi+.5)%64
        -- At world scale one small page contains every heading. Hysteresis
        -- prevents repeated texture switches around the zoom boundary.
        local small=size<=(self.small and 48 or 42)
        if small~=self.small then
            self.small=small
            if not air then self.wake:SetTexture(small and folder.."FoamSmall.blp" or (app.hdArt or root).."FerryWake.blp") end
        end
        -- Start on an ordinary sheet so a newly installed close-up file
        -- can load asynchronously, even when opening directly at a pier.
        local close=hasDetail and not small and active and not blocked and
            size*view:GetEffectiveScale()>=(self.detail and 144 or 176)
        local page=small and -1 or close and 8+floor(h/closeAcross) or floor(h/across)
        local k=floor(self.clock*24)%phases
        local shadow,wake=self.shadow,self.wake
        local resized=lastSize~=size
        if resized then
            self.size=size
            lastSize=size
            shadow:SetSize(size,size)
            if air then
                for _,s in ipairs(self.pages) do s:SetSize(size,size) end
            end
            wake:SetSize(size*2.48*.702,size*2.48*.702)
        end
        if air then
            -- The projected flight path already includes world elevation.
            -- Center the original render at its six-unit camera offset.
            local elevation=size*(6/68+.023+.009*sin(self.clock*2))
            for _,s in ipairs(self.pages) do
                s:SetPoint("CENTER",shadow,"CENTER",-.018*size,elevation)
            end
        end
        if x~=lastX or y~=lastY or resized then
            shadow:ClearAllPoints()
            shadow:SetPoint("CENTER",view,"CENTER",x+size*.018,y-size*.023)
            lastX,lastY=x,y
        end
        if small and active==page and pending then
            self.pages[3-front]:SetTexture(nil)
            pending=nil
        end
        if active~=page then
            if bind(page)==false then
                close,page=false,floor(h/across)
                bind(page)
            end
        end
        if active==page then
            waitingSince=nil
        else
            local slot=front and 3-front or 1
            local s=self.pages[slot]
            if not active or not s.IsObjectLoaded or s:IsObjectLoaded() then
                if front then
                    self.pages[front]:Hide()
                    if small then self.pages[front]:SetTexture(nil) end
                end
                front=slot
                pending,active,lastCell=active,page,nil
                if small then pending=nil end
                waitingSince=nil
                s:Show()
            elseif close then
                waitingSince=waitingSince or self.clock
                if self.clock-waitingSince>1 then blocked=true end
            end
        end
        local ship=self.pages[front]
        -- Keep the visible page's geometry and UVs while the next loads.
        if resized or lastCell==nil then
            self.detail=active>=8 and (air or app.boatDetail[active-7]) or nil
            if not air then fitPose(ship,shadow,size,self.detail) end
        end
        if active==page then
            local cell=small and k*64+h or close and k*closeAcross+h%closeAcross or k*across+h%across
            if cell~=lastCell then
                if small then
                    ship:SetTexCoord(h/64,(h+1)/64,k/phases,(k+1)/phases)
                elseif close then
                    if air then
                        local col=h%closeAcross
                        ship:SetTexCoord(col/8,(col+1)/8,k/8,(k+1)/8)
                    else
                        local c=self.detail
                        local u,v=(cell%c[5])*c[3],floor(cell/c[5])*c[4]
                        ship:SetTexCoord(u/2048,(u+c[3])/2048,v/2048,(v+c[4])/2048)
                    end
                    local index=page-8
                    if h%closeAcross==0 then bind(8+(index-1)%closePages)
                    elseif h%closeAcross==closeAcross-1 then bind(8+(index+1)%closePages) end
                else
                    local col,row=cell%16,floor(cell/16)
                    ship:SetTexCoord(col/16,(col+1)/16,row/16,(row+1)/16)
                    if h%across==0 then bind((page+pages-1)%pages)
                    elseif h%across==across-1 then bind((page+1)%pages) end
                end
                local outline=outlines and outlines[h+1] or nil
                if outline~=self.outline and size>128 then self.reflow=true end
                self.outline=outline
                lastCell=cell
            end
        end
        if caption~=lastText or timer~=lastTimer then
            if caption~=lastText then titleWidth=measure(self.label,caption) end
            if timer~=lastTimer then
                timerWidth=timer and measure(self.timer,timer) or 0
                self.timer:SetShown(self.captionVisible and timer~=nil or false)
            end
            self.halfWidth=math.max(titleWidth,timerWidth or 0)*.5
            lastText,lastTimer=caption,timer
            self.reflow=true
        end
        self.wakeBelow=not air and fade>.5 and sin(angle)>.6
        if not managed then
            if self.leader then self.leader:Hide() end
            local top=viewHeight and (y-size*.36-37 < -viewHeight*.5 or
                (self.wakeBelow and y+size*.45+38 < viewHeight*.5)) or false
            local dx=w and math.max(self.halfWidth-w*.5-x,math.min(0,w*.5-self.halfWidth-x)) or 0
            self:placeLabel(top,dx-.018*size,top and (size*(air and .57 or .45)+4) or (-size*.337-4))
        end
        if not self.shown then
            ship:Show()
            shadow:Show()
            self.reflow=true
            self.shown=true
        end
        local heading=math.atan2(.8660254*sin(angle),cos(angle))
        if not lastHeading or abs(heading-lastHeading)>.003 then
            shadow:SetRotation(heading)
            lastHeading=heading
        end
        if not air and fade>0 then
            if wakeCell~=k or resized or not lastAlpha or abs(heading-wakeAngle)>.008 then
                wakeCell,wakeAngle=k,heading
                wakeFrame(wake,k,heading)
                wake:ClearAllPoints()
                wake:SetPoint("CENTER",shadow,"CENTER",size*(-.35*cos(heading)-.018),size*(-.35*sin(heading)+.023))
            end
            if not lastAlpha then wake:Show() end
            if fade~=lastAlpha then wake:SetAlpha(fade);lastAlpha=fade end
        elseif lastAlpha then
            wake:Hide()
            lastAlpha=nil
        end
    end
end
