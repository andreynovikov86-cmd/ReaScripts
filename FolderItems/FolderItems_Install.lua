-- @description Install Folder Items
-- @version 1.5.1
local R=reaper
local NS='AndreyNovikov.FolderItems'
local LEGACY='AndreyNovikov.CompactTracks'
local resource=R.GetResourcePath()
local scripts=resource..'/Scripts/'
local destination=scripts..'FolderItems/'
local source=debug.getinfo(1,'S').source:sub(2):match('^(.*[/\\])')

local function read(path)
 local file=io.open(path,'rb')
 if not file then return nil end
 local contents=file:read('*a')
 file:close()
 return contents
end
local function write(path,contents)
 local temporary=path..'.folderitems-next'
 local file=assert(io.open(temporary,'wb'))
 assert(file:write(contents))
 assert(file:close())
 assert(os.rename(temporary,path))
end
local function register(name)
 local command=R.AddRemoveReaScript(true,0,destination..name,true)
 assert(command>0,'Не удалось добавить действие '..name)
 return command
end

local startupHook=[=[
-- Folder Items startup: BEGIN
reaper.defer(function()
 local ns='AndreyNovikov.FolderItems'
 local directory=reaper.GetResourcePath()..'/Scripts/FolderItems/'
 if reaper.GetExtState(ns,'native_split_ready')=='1' then
  local dispatch=reaper.AddRemoveReaScript(true,0,directory..'Folder Items - Service.lua',true)
  if dispatch>0 then
   reaper.SetExtState(ns,'dispatch_command',tostring(dispatch),false)
   for _,old in ipairs({'Folder Items - Split.lua','Folder Items - Split under mouse.lua'}) do
    reaper.AddRemoveReaScript(false,0,directory..old,true)
   end
  end
 end
 local toggle=reaper.AddRemoveReaScript(true,0,directory..'Folder Items - Toggle.lua',true)
 local enabled=reaper.GetExtState(ns,'enabled')=='1'
 if toggle>0 then
  reaper.SetToggleCommandState(0,toggle,enabled and 1 or 0)
  reaper.RefreshToolbar2(0,toggle)
 end
 if enabled then
  local worker=reaper.AddRemoveReaScript(true,0,directory..'Folder Items - Background.lua',true)
  if worker>0 then reaper.Main_OnCommand(worker,0) end
 end
end)
-- Folder Items startup: END
]=]

local function restore_legacy_appearance()
 local theme=R.GetLastColorThemeFile()
 local original=R.GetExtState(LEGACY,'original_theme')
 if theme and theme:match('[/\\]My Theme %- Compact%.ReaperTheme') and original~='' and read(original) then
  R.OpenColorThemeFile(original)
 end
 if R.SNM_GetIntConfigVar and R.SNM_SetIntConfigVar then
  local applied={peaks_minheight=0,itemlabel_hideheight=0,itemlabel_minheight=50}
  for key,value in pairs(applied) do
   local previous=tonumber(R.GetExtState(LEGACY,'original_'..key))
   if previous and R.SNM_GetIntConfigVar(key,-1)==value then
    R.SNM_SetIntConfigVar(key,previous)
   end
  end
 end
 -- Restore just the mono-peak flag owned by the legacy theme action.
 local saved=tonumber(R.GetExtState(LEGACY,'original_showpeaks'))
 if saved and saved&0x80000==0 and R.GetToggleCommandStateEx(0,42626)==1 then
  R.Main_OnCommand(42626,0)
 end
end

local function run()
 assert(R.JS_Mouse_GetState and R.JS_Window_FindChildByID and R.JS_Window_ScreenToClient,
  'Для Folder Items нужен js_ReaScriptAPI.')
 assert(R.GetOS()=='OSX-arm64','Для этой сборки Folder Items требуется REAPER для Mac с Apple Silicon.')
 local extension='reaper_folderitems-arm64.dylib'
 local binary=assert(read(source..extension),'Не найден '..extension)
 local files={'FolderItems_Core.lua','Folder Items - Background.lua','Folder Items - Toggle.lua','Folder Items - Service.lua'}
 local payload={}
 for _,name in ipairs(files) do
  payload[name]=assert(read(source..name),'Не найден '..name)
  assert(load(payload[name],'@'..name))
 end

 local startupPath=scripts..'__startup.lua'
 local oldStartup=read(startupPath) or ''
 local startup=oldStartup:gsub('%-%- Compact Tracks startup: BEGIN.-%-%- Compact Tracks startup: END[^\r\n]*[\r\n]*','')
 startup=startup:gsub('%-%- Folder Items startup: BEGIN.-%-%- Folder Items startup: END[^\r\n]*[\r\n]*','')
 startup=startupHook..startup
 assert(load(startup,'@__startup.lua'),'Не удалось проверить существующий автозапуск.')

 R.RecursiveCreateDirectory(destination,0)
 local plugins=resource..'/UserPlugins/'
 R.RecursiveCreateDirectory(plugins,0)
 write(plugins..extension,binary)
 for _,name in ipairs(files) do write(destination..name,payload[name]) end
 if startup~=oldStartup then
  if oldStartup~='' then
   local backup=destination..'Backups/'
   R.RecursiveCreateDirectory(backup,0)
   write(backup..os.date('%Y%m%d-%H%M%S')..'-__startup.lua',oldStartup)
  end
  write(startupPath,startup)
 end
 local toggle=register('Folder Items - Toggle.lua')
 local dispatch=register('Folder Items - Service.lua')
 local background=register('Folder Items - Background.lua')
 R.SetExtState(LEGACY,'enabled','0',true)
 local previouslyEnabled=R.GetExtState(NS,'enabled')~='0'
 R.SetExtState(NS,'enabled','0',true)

 local began=R.time_precise()
 local function activate()
  local heartbeat=tonumber(R.GetExtState(LEGACY,'heartbeat'))
  local previousWorker=tonumber(R.GetExtState(NS,'heartbeat'))
  if ((heartbeat and R.time_precise()-heartbeat<2)
   or (previousWorker and R.time_precise()-previousWorker<2)) and R.time_precise()-began<3 then
   R.defer(activate)
   return
  end
  local ok,err=xpcall(function()
   if R.GetExtState(LEGACY,'installed_version')~='' and R.GetExtState(NS,'legacy_migrated')~='1' then
    restore_legacy_appearance()
    R.SetExtState(NS,'legacy_migrated','1',true)
   end
   local nativeReady=R.GetExtState(NS,'native_split_ready')=='1'
   if nativeReady then
    R.SetExtState(NS,'dispatch_command',tostring(dispatch),false)
    for _,old in ipairs({'Folder Items - Split.lua','Folder Items - Split under mouse.lua'}) do
     R.AddRemoveReaScript(false,0,destination..old,true)
    end
   end
   R.SetExtState(NS,'enabled',previouslyEnabled and '1' or '0',true)
   R.SetToggleCommandState(0,toggle,previouslyEnabled and 1 or 0)
   R.RefreshToolbar2(0,toggle)
   if previouslyEnabled then R.Main_OnCommand(background,0) end
   R.TrackList_AdjustWindows(false)
   R.UpdateArrange()
   R.MB('Folder Items 1.5.1 установлен.\n\nПерезапустите REAPER, чтобы загрузить обновление.','Folder Items',0)
  end,debug.traceback)
  if not ok then R.MB(err,'Folder Items',0) end
 end
 R.defer(activate)
end

local ok,err=xpcall(run,debug.traceback)
if not ok then R.MB(err,'Folder Items',0) end
