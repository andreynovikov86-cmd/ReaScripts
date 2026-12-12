-- @description Folder Items - Background
-- @version 1.5.1
local R=reaper
local NS='AndreyNovikov.FolderItems'
local now=R.time_precise()
local hb=tonumber(R.GetExtState(NS,'heartbeat')) or -math.huge
if now>=hb and now-hb<2 then R.defer(function() end);return end
local path=debug.getinfo(1,'S').source:sub(2):match('^(.*[/\\])')
local engine=dofile(path..'FolderItems_Core.lua').new(R)
local last,lastHeartbeat=0,0
local wasDown=R.JS_Mouse_GetState(1)==1
local wasRight=R.JS_Mouse_GetState(2)==2
local marquee
local activeDrag=false
local function stop_drag()
 if not engine.drag then return end
 local project=engine.drag.proj
 local index=0
 while true do
  local open=R.EnumProjects(index)
  if not open then break end
  if open==project then engine:end_drag(true);return end
  index=index+1
 end
 engine.drag=nil
 engine.projects[project]=nil
end
local function clear_native_razor()
 local index=0
 while true do
  local project=R.EnumProjects(index)
  if not project then break end
  engine:clear_native_razor(project)
  index=index+1
 end
 R.DeleteExtState(NS,'native_razor',false)
end
local function cleanup()
 if R.GetExtState(NS,'native_razor')~='' then clear_native_razor() end
 stop_drag()
 local open={};local i=0
 while true do local p=R.EnumProjects(i);if not p then break end;open[p]=true;i=i+1 end
 for p in pairs(engine.projects) do if open[p] then engine:cleanup(p) end end
 R.DeleteExtState(NS,'heartbeat',false)
 R.DeleteExtState(NS,'drag_active',false)
end
R.atexit(cleanup)
local function mouse_time(host,mx,my)
 local cx=R.JS_Window_ScreenToClient(host,mx,my)
 local left=R.GetSet_ArrangeView2(0,false,0,0)
 return left+cx/R.GetHZoomLevel()
end
local itemModifiers = {
 [1]={snap=true}, [4]={snap=false}, [13]={snap=true}, [14]={snap=false},
 [2]={snap=true,copy=true}, [5]={snap=false,copy=true},
}
local marqueeModifiers = {
 [1]='replace', [2]='replace', [3]='replace', [6]='toggle', [7]='add',
}
local function modifier_id(context,mouseState)
 -- JS uses Command=4 and Shift=8 on macOS. REAPER's modifier API uses 2 and 1.
 local keys=((mouseState&8)>>3)|((mouseState&4)>>1)|((mouseState&16)>>2)|((mouseState&32)>>2)
 local value=R.GetMouseModifier(context,keys)
 return tonumber(value:match('^(%d+)%s+m$'))
end
local function drag_modifier(mouseState,itemContext)
 return itemModifiers[modifier_id(itemContext or 'MM_CTX_ITEM',mouseState)]
end
local function scroll_top(host)
 local ok,top=R.JS_Window_GetScrollInfo(host,'v')
 return ok and top or 0
end
local function tick()
 if R.GetExtState(NS,'enabled')~='1' then return end
 local t=R.time_precise()
 if t-lastHeartbeat>.5 then R.SetExtState(NS,'heartbeat',tostring(t),false);lastHeartbeat=t end
 if t-last>=1/60 then
  last=t
  local proj=R.EnumProjects(-1)
  local mouseState=R.JS_Mouse_GetState(127);local down=(mouseState&1)==1
  local right=(mouseState&2)==2
  local ok,err=xpcall(function()
   if engine.drag and (engine.drag.proj~=proj) then stop_drag() end
   if marquee and marquee.proj~=proj then marquee=nil end
   if R.GetExtState(NS,'native_razor')=='released' then clear_native_razor() end
   if proj then
    local syncedMute=false
    if wasDown and not down and not right and not engine.drag then
     local mx,my=R.GetMousePosition()
     local track=R.GetTrackFromPoint(mx,my)
     if track then syncedMute=engine:sync_clicked_mute(proj,track) end
    end
    if not syncedMute then
     engine:update(proj,down or right or marquee~=nil or R.GetExtState(NS,'native_razor')=='down',t)
    end
    local host
    local newDrag=down and not wasDown and (mouseState&66)==0
    local newMarquee=right and not wasRight and not down
    if newDrag or engine.drag or newMarquee or marquee then
     host=R.JS_Window_FindChildByID(R.GetMainHwnd(),1000)
    end
    if host then
     local mx,my=R.GetMousePosition()
     local at=mouse_time(host,mx,my)
     if newMarquee then
      local mode=marqueeModifiers[modifier_id('MM_CTX_ARRANGE_RMOUSE',mouseState)]
      local _,zone=R.GetThingFromPoint(mx,my)
      if mode and zone=='arrange' then
       marquee=engine:begin_marquee(proj,mode)
       if marquee then
        local _,y=R.JS_Window_ScreenToClient(host,mx,my)
        marquee.x,marquee.y,marquee.time,marquee.startY=mx,my,at,y+scroll_top(host)
       end
      end
     end
     if marquee and not right then
      local box=marquee
      marquee=nil
      if math.abs(mx-box.x)>=3 or math.abs(my-box.y)>=3 then
       local _,y=R.JS_Window_ScreenToClient(host,mx,my)
       y=y+scroll_top(host)
       local top=scroll_top(host)
       engine:finish_marquee(box,math.min(box.time,at),math.max(box.time,at),
        math.min(box.startY,y)-top,math.max(box.startY,y)-top+1)
      end
     end
     local pressX,pressY,mediaContext
     if newDrag then
      -- The native mouse-down event identifies the window that received the click.
      pressX,pressY,mediaContext=R.GetExtState(NS,'arrange_press'):match('^(-?%d+) (-?%d+) ?([%u_]*)$')
      if pressX then R.DeleteExtState(NS,'arrange_press',false) end
     end
     if pressX then
      pressX,pressY=tonumber(pressX),tonumber(pressY)
      local pressTime=mouse_time(host,pressX,pressY)
      local item=R.GetItemFromPoint(pressX,pressY,true)
      local itemContext=mediaContext~='' and mediaContext or nil
      local modifier=drag_modifier(mouseState,itemContext)
      if modifier and item then engine:begin_drag(proj,item,pressTime,pressX,modifier.copy,itemContext~=nil) end
      if engine.drag then
       engine.drag.snap=modifier.snap
       engine.drag.mouseState=mouseState
       engine.drag.itemContext=itemContext
      end
     end
     if engine.drag then
      if R.JS_VKeys_GetState and R.JS_VKeys_GetState(0):byte(27)~=0 then engine:end_drag(true)
      elseif not down then engine:end_drag(false)
      else
       local drag=engine.drag
       if mouseState~=drag.mouseState then
        local modifier=drag_modifier(mouseState,drag.itemContext)
        if modifier and modifier.copy==drag.copy then drag.snap=modifier.snap end
        drag.mouseState=mouseState
       end
       engine:move_drag(proj,at,mx,drag.snap and R.GetToggleCommandStateEx(0,1157)==1)
      end
     end
    end
   end
  end,debug.traceback)
  wasDown=down
  wasRight=right
  local dragging=engine.drag~=nil and engine.drag.started==true
  if dragging~=activeDrag then
   activeDrag=dragging
   if dragging then R.SetExtState(NS,'drag_active','1',false)
   else R.DeleteExtState(NS,'drag_active',false) end
  end
  if not ok then R.SetExtState(NS,'enabled','0',true);R.MB(tostring(err),'Folder Items',0);return end
 end
 R.defer(tick)
end
R.defer(tick)
