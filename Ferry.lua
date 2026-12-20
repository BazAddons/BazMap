-- Original Blue Tern. Only explicit previews advance on the demonstration clock.
local _,app=...
if not app.atlas then return end
local T=app.timetable
local dwell,sailing=8,56
local leg=dwell+sailing

local function position(paths,time,now,vessel)
    local r=T.byCode.sw
    local i,waiting,elapsed,duration
    if now then
        i,waiting,elapsed,duration=T.state(r,T.phase(r,now))
    else
        i=time%(2*leg)>=leg and 2 or 1
        local t=time%leg
        waiting=t<dwell
        elapsed=waiting and t or t-dwell
        duration=waiting and dwell or sailing
    end
    local age=not now and not waiting and elapsed*paths[i].total/sailing or elapsed
    local x,y,angle,fade=T.position(paths,i,waiting,age,now and vessel,now)
    return x,y,angle,fade,i,waiting,duration-elapsed
end

function app.NewFerry(view,project,player)
    local self={player=player}
    self.fleet=app.NewFleet(view,project,self)
    app.AttachVessel(self,view)
    function self:close()
        self:release()
        self.fleet:close()
        self.preview,self.time,self.enabled=nil,nil,nil
    end
    function self:start(layers,mode)
        self.paths=self.paths or T.paths(T.byCode.sw,layers,project)
        self.preview=mode
        self.time=(mode=="stormwind" and leg or 0)+5
        return position(self.paths,self.time)
    end
    function self:paint()
        local now
        if not self.preview then
            now=T.now()
            if not now then self:hide();return end
        end
        local x,y,angle,fade,i,waiting,seconds=position(self.paths,self.time,now,self)
        local size=app.BoatSize(self.scale,self.span)
        x,y=(x-self.cx)*self.scale,(self.cy-y)*self.scale
        if math.abs(x)>self.w/2+size or math.abs(y)>self.h/2+size then
            self:hide()
            return
        end
        self.mapX,self.mapY=x,y
        self.x,self.y=x,y
        if self.preview and not waiting then seconds=seconds/(self.preview=="world" and 2 or .42) end
        local caption,timer=T.caption(self,T.byCode.sw,i,waiting,seconds,size,self.preview~=nil)
        self:render(x,y,angle,fade,size,caption,self.w,self.h,not self.preview,timer)
    end
    function self:camera(layers,cx,cy,scale,w,h,ambient)
        self.enabled=layers and (self.preview or (ambient and not self.off and GetServerTime~=nil))
        self.w,self.h=w,h
        if self.enabled and layers[1].data==app.atlas.isle then
            self:hide()
            self.fleet:camera(ambient and not self.preview and layers,cx,cy,scale,w,h)
            self.onIsle=true
            return
        end
        self.onIsle=false
        if not self.enabled then self:hide();self.fleet:close();return end
        self.paths=self.paths or T.paths(T.byCode.sw,layers,project)
        self.clock=self.clock or 0
        self.time=self.time or 5
        self.span=layers[1].data.size*1600/3/layers[1].width
        self.cx,self.cy,self.scale=cx,cy,scale
        self:paint()
        self.fleet:camera(not self.preview and layers,cx,cy,scale,w,h)
    end
    function self:tick(dt)
        if not self.enabled then return end
        if self.onIsle then self.fleet:tick(dt);return end
        self.clock=self.clock+dt
        if self.preview then
            local speed=self.preview=="world" and 2 or .42
            self.time=(self.time+dt*(self.time%leg<dwell and 1 or speed))%(leg*2)
        end
        self.elapsed=(self.elapsed or 0)+dt
        -- Let the hull travel at display cadence. Offscreen ships need
        -- only occasional checks until the camera or their position changes.
        if self.shown or self.elapsed>=.1 then
            self.elapsed=0
            self:paint()
        end
        self.fleet:tick(dt)
    end
    return self
end
