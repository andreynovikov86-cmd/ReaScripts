-- @description Folder Items - Service
-- @version 1.5.1
local R=reaper
local NS='AndreyNovikov.FolderItems'
local command,mode,time,guid=R.GetExtState(NS,'split_request'):match('^(%d+)|(%d+)|([^|]+)|(.*)$')
if not command then return end

-- This action is called synchronously by the extension during the original
-- command. Replaying that command here runs the ordinary REAPER/SWS edit.
R.SetExtState(NS,'split_handled','1',false)
local ok,handled,message=xpcall(function()
 local directory=debug.getinfo(1,'S').source:sub(2):match('^(.*[/\\])')
 local core=dofile(directory..'FolderItems_Core.lua')
 local engine=core.new(R)
 local project=R.EnumProjects(-1)
 mode,command=tonumber(mode),tonumber(command)
 if mode==9 then
  R.SetExtState(NS,'split_handled','0',false)
  local x,y=guid:match('^(-?%d+) (-?%d+)$')
  if not x then return false end
  x,y=tonumber(x),tonumber(y)
  local track=R.GetTrackFromPoint(x,y)
  local host=R.JS_Window_FindChildByID(R.GetMainHwnd(),1000)
  if not track or not host then return false end
  local px=R.JS_Window_ScreenToClient(host,x,y)
  local zoom=R.GetHZoomLevel()
  local left=R.GetSet_ArrangeView2(project,false,0,0)
  if R.GetExtState(NS,'native_razor')=='released' then engine:clear_native_razor(project) end
  return engine:begin_native_razor(project,track,left+px/zoom)
 end
 if mode==8 then return engine:paste_with_action(project,command) end
 if mode>=10 then return engine:mute_with_action(project,command,mode) end
 if mode==1 or mode>=5 then return engine:edit_with_action(project,command,mode) end
 local item=R.BR_GetMediaItemByGUID and R.BR_GetMediaItemByGUID(project,guid)
 if not item then
  for _,entry in ipairs(engine:rebuild(project).entries) do
   local _,id=R.GetSetMediaItemInfo_String(entry.proxy,'GUID','',false)
   if id==guid then item=entry.proxy;break end
  end
 end
 if item then return engine:split(project,tonumber(time),item,mode) end
 return true
end,debug.traceback)
if not ok or message then
 local detail=tostring(not ok and handled or message)
 R.SetExtState(NS,'last_edit_error',detail,false)
 R.ShowConsoleMsg('Folder Items: '..detail..'\n')
end
if ok and handled~=nil then R.SetExtState(NS,'split_handled',handled and '1' or '0',false) end
