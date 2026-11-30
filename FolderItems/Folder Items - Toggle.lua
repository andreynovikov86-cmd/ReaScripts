-- @description Folder Items - Toggle
-- @version 1.3.0
local R=reaper
local NS='AndreyNovikov.FolderItems'
local _,path,section,command=R.get_action_context()
local enabled=R.GetExtState(NS,'enabled')~='1'
if enabled and not (R.JS_Mouse_GetState and R.JS_Window_FindChildByID and R.JS_Window_ScreenToClient) then
 R.MB('Для перетаскивания Folder Items нужен js_ReaScriptAPI.','Folder Items',0)
 return
end
R.SetExtState(NS,'enabled',enabled and '1' or '0',true)
R.SetToggleCommandState(section,command,enabled and 1 or 0)
R.RefreshToolbar2(section,command)
if enabled then
 local directory=assert(path:match('^(.*[/\\])'))
 local worker=R.AddRemoveReaScript(true,0,directory..'Folder Items - Background.lua',true)
 if worker>0 then R.Main_OnCommand(worker,0) end
else
 R.DeleteExtState(NS,'folder_clipboard',false)
 R.DeleteExtState(NS,'folder_payload',false)
end
R.defer(function() end)
