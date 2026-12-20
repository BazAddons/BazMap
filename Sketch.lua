-- Sketch coordinates use projected chart widths on both axes, like the camera.
-- A stroke is a flat array of point pairs plus color and weight indices.
local _,app=...
local S=app.ink
local max,min,sqrt=math.max,math.min,math.sqrt
local colors={
    {"Gold",1,.83,.08},{"Sky",.27,.88,1},{"Rose",1,.32,.44},
    {"Lime",.52,1,.29},{"White",1,1,1},{"Violet",.85,.55,1},
}
local tools={"Pen","Line","Arrow","Circle","Stamp","Eraser"}
local symbols={"Star","Circle","Diamond","Triangle","Moon","Square","Cross","Skull"}
local target="Interface\\TargetingFrame\\UI-RaidTargetingIcon_"
local function diameter(size) return 12+size*6 end
local sizes={"Fine","Medium","Bold"}
local limit=512
-- Cache extents outside SavedVariables. Completed strokes are immutable.
local bounds=setmetatable({},{__mode="k"})
local function visible(s,x,y,rx,ry)
    local box=bounds[s]
    if not box then
        local l,r,t,b=s[1],s[1],s[2],s[2]
        for i=3,#s,2 do
            l,r=min(l,s[i]),max(r,s[i])
            t,b=min(t,s[i+1]),max(b,s[i+1])
        end
        box={l,r,t,b}
        bounds[s]=box
    end
    return box[1]<=x+rx and box[2]>=x-rx and box[3]<=y+ry and box[4]>=y-ry
end
local function valid(s)
    if type(s)~="table" or not colors[s.color] or not sizes[s.size] then return false end
    if s.mark~=nil then
        if not symbols[s.mark] or #s~=2 then return false end
    elseif #s<4 or #s>258 or #s%2~=0 then return false end
    for i=1,#s do
        if type(s[i])~="number" or not (s[i]>=-3 and s[i]<=4) then return false end
    end
    return true
end

-- Pin IDs are shared across characters. Never reattach an old drawing to
-- a different location if someone restores an earlier account backup.
local function linked(s,pins)
    if not s.pin then return true end
    for _,p in ipairs(pins) do
        if type(p)=="table" and p.uid==s.pin and p.map==s.pinMap
            and p.x==s.pinX and p.y==s.pinY then return true end
    end
    return false
end

-- Clip long lines before submitting them. A world-spanning stroke can be
-- tens of thousands of screen units across when inspecting a single road.
local function clip(a,d,bound,lo,hi)
    if d==0 then
        if math.abs(a)<=bound then return lo,hi end
        return
    end
    local p,q=(-bound-a)/d,(bound-a)/d
    if p>q then p,q=q,p end
    lo,hi=max(lo,p),min(hi,q)
    if lo<hi then return lo,hi end
end
local function near(ax,ay,bx,by)
    local dx,dy=bx-ax,by-ay
    local len=dx*dx+dy*dy
    local t=len>0 and max(0,min(1,-(ax*dx+ay*dy)/len)) or 0
    ax,ay=ax+t*dx,ay+t*dy
    return ax*ax+ay*ay
end
local function shape(s,tool,x,y,scale)
    local a,b=s[1],s[2]
    local dx,dy=x-a,y-b
    local r=sqrt(dx*dx+dy*dy)
    s[3],s[4]=x,y
    if tool=="Arrow" then
        local t=r>0 and min(.32,17/(scale*r)) or 0
        local u,v=dx*t,dy*t
        s[5],s[6]=x-u-v*.55,y-v+u*.55
        s[7],s[8]=x,y
        s[9],s[10]=x-u+v*.55,y-v-u*.55
    elseif tool=="Circle" then
        -- Keep the center in the draft, then remove it before saving.
        for j=0,32 do
            local angle=math.pi*j/16
            s[3+2*j],s[4+2*j]=a+r*math.cos(angle),b+r*math.sin(angle)
        end
    end
end
local function freehand(s,x,y,scale,final)
    local n=#s
    local dx,dy=x-s[n-1],y-s[n]
    if (dx*dx+dy*dy)*scale*scale<(final and 1 or 25) then return end
    -- Thin older points on long drags instead of cutting off the end.
    if n>=258 then
        for i=1,65 do s[2*i-1],s[2*i]=s[4*i-3],s[4*i-2] end
        for i=n,131,-1 do s[i]=nil end
        n=130
    end
    if n>=4 and near(s[n-3]-s[n-1],s[n-2]-s[n],dx,dy)*scale*scale<1 then n=n-2 end
    s[n+1],s[n+2]=x,y
    return true
end

function app.NewSketch(view,redraw)
    local edit={active=false}
    local key,cx,cy,scale,w,h,aspect,hidden
    local board,history,pool={}, {}, {}
    local icons,shown={},0
    local filter,showLinked,lastScope
    local count,used,base=0,0,0
    local panel,status,mode,swatch,weight,clear
    local tool,color,size,symbol=1,1,2,8
    local draft,confirm,elapsed
    local function scope() return edit.pin and edit.pin.uid end
    function edit:countFor(uid)
        local n=0
        for _,s in ipairs(board) do if s.pin==uid then n=n+1 end end
        return n
    end
    local function message(note)
        if not panel then return end
        local n=edit:countFor(scope())
        local action=tools[tool]=="Eraser" and "Click to erase"
            or tools[tool]=="Stamp" and "Click to place "..symbols[symbol] or "Drag to draw"
        local label=edit.pin and "Pin "..edit.pin.name or "Right-drag to pan"
        status:SetText(note or action.."   •   "..n..(n==1 and " mark" or " marks").."   •   "..label)
    end
    local function resetConfirm()
        if confirm then clear:SetText("Clear");confirm=nil end
    end
    local function loadBoard(city)
        local db=BazMapCharacter
        local lists=type(db)=="table" and db.sketches
        if city and type(lists)=="table" and type(lists.forge)=="table" then
            local world=type(lists.world)=="table" and lists.world or {}
            for i=1,min(64,#lists.forge) do
                local s=lists.forge[i]
                if valid(s) then
                    for j=1,#s,2 do
                        s[j],s[j+1]=city.x+s[j]*city.width,city.y+s[j+1]*city.width
                    end
                    world[#world+1]=s
                end
            end
            lists.world,lists.forge=world,nil
        end
        local saved=type(lists)=="table" and lists[key]
        board,history,count,lastScope={},{},0,nil
        if type(saved)~="table" then return end
        local pins=BazMapDB and BazMapDB.pins
        local orphan
        -- Allow both old boards to survive a merge, even when full.
        local capacity=city and 2 or 1
        for i=1,min(64*capacity,#saved) do
            local s=saved[i]
            if valid(s) and count+#s/2-1<=limit*capacity then
                if linked(s,type(pins)=="table" and pins or {}) then
                    board[#board+1]=s
                    count=count+#s/2-1
                else orphan=true end
            end
        end
        if orphan and type(pins)=="table" then lists[key]=#board>0 and board or nil end
    end
    local function persist()
        local db=BazMapCharacter
        if type(db)~="table" then db={};BazMapCharacter=db end
        if type(db.sketches)~="table" then db.sketches={} end
        db.sketches[key]=#board>0 and board or nil
        count=0
        for _,s in ipairs(board) do count=count+#s/2-1 end
        message()
    end
    local function segment(x,y,a,b,s)
        local dx,dy=a-x,b-y
        local lo,hi=clip(x,dx,w/2,0,1)
        if not lo then return end
        lo,hi=clip(y,dy,h/2,lo,hi)
        if not lo or (hi-lo)^2*(dx*dx+dy*dy)<.36 then return end
        used=used+1
        local pair=pool[used]
        if not pair then
            pair={}
            for j=1,2 do
                local line=view:CreateLine(nil,"ARTWORK",nil,j+2)
                if j==1 then line:SetColorTexture(.075,.04,.015,.92) end
                pair[j]=line
            end
            pool[used]=pair
        end
        if pair.size~=s.size then
            pair.size=s.size
            pair[1]:SetThickness(s.size*2+1)
            pair[2]:SetThickness(s.size*2-1)
        end
        if pair.color~=s.color then
            pair.color=s.color
            local c=colors[s.color]
            pair[2]:SetColorTexture(c[2],c[3],c[4],1)
        end
        for j=1,2 do
            local line=pair[j]
            line:SetStartPoint("CENTER",view,x+lo*dx,-y-lo*dy)
            line:SetEndPoint("CENTER",view,x+hi*dx,-y-hi*dy)
            line:Show()
        end
    end
    local function paint(s,start)
        local x,y=(s[start]-cx)*scale,(s[start+1]-cy)*scale
        if s.mark then
            shown=shown+1
            local icon=icons[shown]
            if not icon then
                icon=view:CreateTexture(nil,"OVERLAY",nil,0)
                icons[shown]=icon
            end
            if icon.mark~=s.mark then icon:SetTexture(target..s.mark);icon.mark=s.mark end
            local d=diameter(s.size)
            icon:SetSize(d,d)
            icon:ClearAllPoints()
            icon:SetPoint("CENTER",view,"CENTER",x,-y)
            icon:Show()
            return
        end
        for i=start+2,#s,2 do
            local a,b=(s[i]-cx)*scale,(s[i+1]-cy)*scale
            if (x-a)^2+(y-b)^2>=.36 then
                segment(x,y,a,b,s)
                x,y=a,b
            end
        end
    end
    local function render(preview)
        local old=used
        if not preview then
            local oldIcons=shown
            shown=0
            used=0
            if not hidden and #board>0 then
                local rx,ry=w/(2*scale),h/(2*scale)
                for _,s in ipairs(board) do
                    local display
                    if filter then display=(s.pin or "chart")==filter
                    else display=showLinked or not s.pin end
                    local pad=s.mark and diameter(s.size)/(2*scale) or 0
                    if display and visible(s,cx,cy,rx+pad,ry+pad) then paint(s,1) end
                end
            end
            for i=shown+1,oldIcons do icons[i]:Hide() end
            base=used
        end
        used=base
        if draft and #draft>=4 and not hidden then paint(draft,tools[tool]=="Circle" and 3 or 1) end
        for i=used+1,old do pool[i][1]:Hide();pool[i][2]:Hide() end
    end
    local function change()
        resetConfirm()
        if #history>=12 then table.remove(history,1) end
        local previous=board
        history[#history+1]=previous
        board={unpack(previous)}
    end
    function edit:dropPin(pin)
        if not pin.uid then return end
        -- Remove linked marks from undo snapshots too, leaving unrelated
        -- edits intact if the player later returns to the same drawing.
        if lastScope==pin.uid then history={};lastScope=nil end
        local function removeFrom(list)
            for i=#list,1,-1 do
                if list[i].pin==pin.uid then table.remove(list,i) end
            end
        end
        for _,previous in ipairs(history) do removeFrom(previous) end
        local n=#board
        removeFrom(board)
        if #board==n then return end
        persist()
        render()
    end
    local function add(s)
        local pin=edit.pin
        if pin then s.pin,s.pinMap,s.pinX,s.pinY=pin.uid,pin.map,pin.x,pin.y end
        change()
        board[#board+1]=s
        persist()
        render()
    end
    local function erase(x,y)
        for i=#board,1,-1 do
            local s=board[i]
            if s.pin==scope() then
                local hit=s.mark and ((s[1]-x)^2+(s[2]-y)^2)*scale*scale<=(diameter(s.size)/2+2)^2
                for j=3,#s,2 do
                    if near(s[j-2]-x,s[j-1]-y,s[j]-x,s[j+1]-y)*scale*scale<=100 then
                        hit=true
                        break
                    end
                end
                if hit then
                    change()
                    table.remove(board,i)
                    persist()
                    render()
                    return
                end
            end
        end
        message("Click closer to a mark to erase it.")
    end
    function edit:cancel()
        if draft then draft=nil;render(true) end
        self.drawing=nil
        self.panning=nil
        resetConfirm()
    end
    function edit:close()
        if not self.active then return end
        self:cancel()
        self.active=false
        self.pin=nil
        panel:Hide()
    end
    function edit:camera(layers,x,y,z,W,H,quiet,floor,pinsVisible)
        local chart=layers[2] and "world" or "isle"
        if floor or key~=chart then self:close() end
        local hide=floor or (quiet and not self.active)
        local focus=self.active and (scope() or "chart") or nil
        if key~=chart or self.owner~=BazMapCharacter then
            self:cancel()
            self.owner=BazMapCharacter
            key=chart
            loadBoard(layers.city)
        elseif cx==x and cy==y and scale==z and w==W and h==H and hidden==hide
            and filter==focus and showLinked==pinsVisible then
            return
        end
        aspect=layers[2] and 43/68 or layers[1].data.aspect
        cx,cy,scale,w,h=x,y,z,W,H
        hidden=hide
        filter,showLinked=focus,pinsVisible
        render()
    end
    function edit:begin(dx,dy)
        self:cancel()
        local x,y=cx+dx/scale,cy+dy/scale
        if x<0 or x>1 or y<0 or y>aspect then message("Start inside the chart.");return end
        if tools[tool]=="Eraser" then return erase(x,y) end
        if #board>=64 then message("Chart full. Undo or erase a mark.");return end
        if tools[tool]=="Stamp" then return add({x,y,color=color,size=size,mark=symbol}) end
        if count>=limit then message("Drawing full. Undo or erase a mark.");return end
        draft={x,y,color=color,size=size}
        elapsed=0
        self.drawing=true
        message()
    end
    function edit:move(dt,dx,dy,final)
        if not draft then return end
        elapsed=elapsed+dt
        if elapsed<1/40 and not final then return end
        elapsed=0
        local x=max(0,min(1,cx+max(-w/2,min(w/2,dx))/scale))
        local y=max(0,min(aspect,cy+max(-h/2,min(h/2,dy))/scale))
        local kind=tools[tool]
        if kind=="Pen" then
            if not freehand(draft,x,y,scale,final) and not final then return end
        else
            shape(draft,kind,x,y,scale)
        end
        if not final then return render(true) end
        local s=draft
        self:cancel()
        if #s<4 or (kind~="Pen" and ((s[1]-x)^2+(s[2]-y)^2)*scale*scale<4) then return end
        if kind=="Circle" then table.remove(s,1);table.remove(s,1) end
        if count+#s/2-1>limit then message("Too much detail. Erase a mark or try a shorter stroke.");return end
        add(s)
    end
    local function create()
        panel=CreateFrame("Frame",nil,view,"InsetFrameTemplate")
        panel:SetSize(436,56)
        panel:SetPoint("BOTTOM",view,"BOTTOM",0,8)
        panel:SetFrameLevel(view:GetFrameLevel()+6)
        panel:EnableMouse(true)
        S.backing(panel)
        status=S.text(panel,12,S.paper,"CENTER")
        status:SetPoint("TOP",panel,"TOP",0,-7)
        status:SetWidth(422)
        local offset=8
        local function control(text,width,tip,action)
            local b=S.button(panel,text,width,23,function(_,which)
                if draft then return end
                if text~="Clear" then resetConfirm() end
                message()
                action(which=="RightButton" and -1 or 1)
            end)
            b:SetPoint("BOTTOMLEFT",panel,"BOTTOMLEFT",offset,7)
            offset=offset+width+4
            b:SetScript("OnEnter",function(self)
                GameTooltip:SetOwner(self,"ANCHOR_TOP")
                GameTooltip:SetText(tip)
                GameTooltip:Show()
            end)
            b:SetScript("OnLeave",function(self) if GameTooltip:IsOwned(self) then GameTooltip:Hide() end end)
            return b
        end
        local tint
        mode=control(tools[tool],78,"Pen, line, arrow, circle, raid stamp or eraser. Right-click to go back.",function(d)
            tool=(tool-1+d)%#tools+1
            mode:SetText(tools[tool])
            tint()
            message()
        end)
        local icon
        tint=function()
            icon:SetShown(tools[tool]=="Stamp")
            if tools[tool]=="Stamp" then
                swatch:SetText("")
                icon:SetTexture(target..symbol)
                return
            end
            local c=colors[color]
            swatch:SetText(string.format("|cff%02x%02x%02x%s|r",
                math.floor(c[2]*255),math.floor(c[3]*255),math.floor(c[4]*255),c[1]))
        end
        swatch=control("",68,"Click to change ink or raid symbol. Right-click to go back.",function(d)
            if tools[tool]=="Stamp" then symbol=(symbol-1+d)%#symbols+1
            else color=(color-1+d)%#colors+1 end
            tint()
            message()
        end)
        icon=swatch:CreateTexture(nil,"OVERLAY")
        icon:SetSize(19,19)
        icon:SetPoint("CENTER")
        tint()
        weight=control(sizes[size],77,"Click to change line width. Right-click to go back.",function(d)
            size=(size-1+d)%#sizes+1
            weight:SetText(sizes[size])
        end)
        for _,b in ipairs({mode,swatch,weight}) do b:RegisterForClicks("LeftButtonUp","RightButtonUp") end
        control("Undo",57,"Undo a mark, erasure or clear in this drawing.",function()
            if #history>0 then board=table.remove(history)
            else
                local i=#board
                while i>0 and board[i].pin~=scope() do i=i-1 end
                if i==0 then message("Nothing to undo.");return end
                table.remove(board,i)
            end
            persist()
            render()
        end)
        clear=control("Clear",62,"Clear only the marks in this drawing.",function()
            if edit:countFor(scope())==0 then message("No marks in this drawing.");return end
            if not confirm then
                confirm=true
                clear:SetText("Sure?")
                message(edit.pin and "Click Sure? to clear your marks for this pin."
                    or "Click Sure? to clear the marks outside pins on this chart.")
                return
            end
            change()
            for i=#board,1,-1 do if board[i].pin==scope() then table.remove(board,i) end end
            persist()
            render()
        end)
        control("Done",58,"Return to browsing. Marks are saved on this character.",function()
            edit:close()
            redraw()
        end)
    end
    function edit:open(pin)
        if not panel then create() end
        self.pin=pin
        if lastScope~=scope() then history={};lastScope=scope() end
        self.active=true
        self:cancel()
        panel:Show()
        redraw()
        message()
    end
    return edit
end
