-- Native silent folder blocks, derived from the descendants of a folder track.
local M={}
-- Keep recognizing blocks saved by Compact Tracks.
local TAG='P_EXT:AndreyNovikov.CompactFolder'
local PROXY_SEGMENT='P_EXT:AndreyNovikov.FolderItemsSegment'
local SEGMENT_PREFIX='P_EXT:AndreyNovikov.FolderItems_'
local PREVIEW_SOURCE='FOLDERITEMSPREVIEW'
local BLANK_LABEL=utf8.char(0x2060)
local EPS=0.0000001
local NS='AndreyNovikov.FolderItems'
local function item_string(R,item,key)
 local _,value=R.GetSetMediaItemInfo_String(item,key,'',false)
 return value
end
local function get(R,it,k) return R.GetMediaItemInfo_Value(it,k) end
local function set(R,it,k,v)
 if math.abs(get(R,it,k)-v)>EPS then R.SetMediaItemInfo_Value(it,k,v);return true end
 return false
end
local function razor_areas(R,track)
 local _,text=R.GetSetMediaTrackInfo_String(track,'P_RAZOREDITS_EXT','',false)
 local areas={}
 for area in text:gmatch('[^,]+') do
  local left,right,tail=area:match('^%s*(%S+)%s+(%S+)(.*)')
  local guid=tail and tail:match('^%s*"([^"]*)"')
  left,right=tonumber(left),tonumber(right)
  if left and right then areas[#areas+1]={left=left,right=right,media=(guid or '')=='',text=area} end
 end
 return areas,text
end
local function track_number(R,track)
 return math.floor(R.GetMediaTrackInfo_Value(track,'IP_TRACKNUMBER'))
end
local function segment_key(R,folder)
 return SEGMENT_PREFIX..R.GetTrackGUID(folder):gsub('[^%w]','')
end
function M.is_proxy(R,it)
 local _,v=R.GetSetMediaItemInfo_String(it,TAG,'',false);return v=='1'
end
function M.new(R)
 local self={projects={},drag=nil}
 local copy_chunk
 local function capture_clipboard(folder,targets,razors)
  local packets={}
  local first=track_number(R,folder)
  local anchor=math.huge
  local key=segment_key(R,folder)
  local function capture(item,left,right,origin)
   local pos=get(R,item,'D_POSITION')
   local finish=pos+get(R,item,'D_LENGTH')
   left,right=math.max(left,pos),math.min(right,finish)
   if right<=left+EPS then return true end
   local ok,chunk=R.GetItemStateChunk(item,'',false)
   if not ok or chunk=='' then return false end
   local track=track_number(R,R.GetMediaItemTrack(item))-first
   local segment=item_string(R,item,key) or ''
   anchor=math.min(anchor,origin)
   packets[#packets+1]={track=track,left=left,right=right,segment=segment,chunk=chunk}
   return true
  end
  if next(razors) then
   for track,areas in pairs(razors) do
    for i=0,R.CountTrackMediaItems(track)-1 do
     local item=R.GetTrackMediaItem(track,i)
     if not M.is_proxy(R,item) then for area in pairs(areas) do
      if not capture(item,area.left,area.right,area.left) then return end
     end end
    end
   end
  else
   for item in pairs(targets) do
    local pos=get(R,item,'D_POSITION')
    if not capture(item,pos,pos+get(R,item,'D_LENGTH'),pos) then return end
   end
  end
  if #packets==0 then return end
  local lines={('%.17g\n'):format(anchor)}
  for _,packet in ipairs(packets) do
   lines[#lines+1]=('%d|%.17g|%.17g|%s|%d\n'):format(packet.track,packet.left,packet.right,packet.segment,#packet.chunk)
   lines[#lines+1]=packet.chunk
  end
  return table.concat(lines)
 end
 function self:scan(proj)
  local folders,stack,proxies={},{},{}
  for ti=0,R.CountTracks(proj)-1 do
   local tr=R.GetTrack(proj,ti)
   local depth=R.GetMediaTrackInfo_Value(tr,'I_FOLDERDEPTH')
   local collapsed=R.GetMediaTrackInfo_Value(tr,'I_FOLDERCOMPACT')>0
   local hidden=false
   for _,ancestor in ipairs(stack) do if ancestor.collapsed then hidden=true;break end end
   local folder=depth>0 and {
    track=tr,items={},visible=collapsed and not hidden and R.IsTrackVisible(tr,false),
    collapsed=collapsed,segmentKey=segment_key(R,tr),
   } or nil
   if folder then folders[#folders+1]=folder end
   for ii=0,R.CountTrackMediaItems(tr)-1 do
    local it=R.GetTrackMediaItem(tr,ii)
    if M.is_proxy(R,it) then proxies[#proxies+1]=it
    else for _,ancestor in ipairs(stack) do ancestor.items[#ancestor.items+1]=it end end
   end
   if folder then stack[#stack+1]=folder end
   if depth<0 then for _=1,-depth do table.remove(stack) end end
  end
  return folders,proxies
 end
 function self:blocks(folder)
  local all={}
  for _,it in ipairs(folder.items) do
   local p=get(R,it,'D_POSITION');local len=get(R,it,'D_LENGTH')
   if len>EPS then
    all[#all+1]={item=it,pos=p,finish=p+len,segment=item_string(R,it,folder.segmentKey)}
   end
  end
  table.sort(all,function(a,b)
   if a.segment~=b.segment then return a.segment<b.segment end
   if a.pos==b.pos then return a.finish<b.finish end
   return a.pos<b.pos
  end)
  local blocks={}
  for _,v in ipairs(all) do
   local b=blocks[#blocks]
   -- A common end/start is a boundary, including splits made while expanded.
   if not b or b.segment~=v.segment or v.pos>=b.finish-EPS then
    b={pos=v.pos,finish=v.finish,members={},segment=v.segment}
    blocks[#blocks+1]=b
   end
   b.finish=math.max(b.finish,v.finish)
   b.members[#b.members+1]={item=v.item,pos=v.pos,track=R.GetMediaItemTrack(v.item)}
  end
  table.sort(blocks,function(a,b)
   if a.pos~=b.pos then return a.pos<b.pos end
   return a.segment<b.segment
  end)
  return blocks
 end
 function self:rebuild(proj)
  local folders,proxies=self:scan(proj)
  local byTrack={}
  for _,proxy in ipairs(proxies) do
   local track=R.GetMediaItemTrack(proxy)
   local cache=byTrack[track] or {}
   byTrack[track]=cache
   local x=math.floor(get(R,proxy,'D_POSITION')/EPS)
   local bucket=cache[x] or {}
   cache[x]=bucket
   bucket[#bucket+1]=proxy
  end
  local retained,entries,lookup={},{},{}
  local function existing(track,block)
   local cache=byTrack[track]
   if not cache then return nil end
   local x=math.floor(block.pos/EPS)
   for i=x-1,x+1 do
    for _,proxy in ipairs(cache[i] or {}) do
     if not retained[proxy] and math.abs(get(R,proxy,'D_POSITION')-block.pos)<EPS
       and math.abs(get(R,proxy,'D_LENGTH')-(block.finish-block.pos))<EPS
       and item_string(R,proxy,PROXY_SEGMENT)==block.segment then
      local take=R.GetActiveTake(proxy)
      if take then
       local source=R.GetMediaItemTake_Source(take)
       if R.TakeIsMIDI(take) or (source and R.GetMediaSourceType(source,'')==PREVIEW_SOURCE) then return proxy end
      end
     end
    end
   end
  end
  local changed=false
  local function update(it,key,value) if set(R,it,key,value) then changed=true end end
  R.PreventUIRefresh(1)
  for _,folder in ipairs(folders) do if folder.visible then
   local color=R.GetMediaTrackInfo_Value(folder.track,'I_CUSTOMCOLOR')
   for _,b in ipairs(self:blocks(folder)) do
    local proxy=existing(folder.track,b)
    if not proxy then
     proxy=assert(R.CreateNewMIDIItemInProj(folder.track,b.pos,b.finish,false))
     R.SetMediaItemSelected(proxy,false)
     changed=true
     R.GetSetMediaItemInfo_String(proxy,TAG,'1',true)
     R.GetSetMediaItemInfo_String(proxy,PROXY_SEGMENT,b.segment,true)
     set(R,proxy,'D_POSITION',b.pos);set(R,proxy,'D_LENGTH',b.finish-b.pos)
    end
    retained[proxy]=true
    -- The zero-width take name suppresses REAPER's fallback label.
    local take=R.GetActiveTake(proxy)
    local oldSource=R.GetMediaItemTake_Source(take)
    if oldSource and R.GetMediaSourceType(oldSource,'')==PREVIEW_SOURCE then
     local midi=R.PCM_Source_CreateFromType('MIDI')
     if midi then
      if R.SetMediaItemTake_Source(take,midi) then
       R.PCM_Source_Destroy(oldSource)
       changed=true
      else
       R.PCM_Source_Destroy(midi)
      end
     end
    end
    local _,oldName=R.GetSetMediaItemTakeInfo_String(take,'P_NAME','',false)
    if oldName~=BLANK_LABEL then
     R.GetSetMediaItemTakeInfo_String(take,'P_NAME',BLANK_LABEL,true)
     changed=true
    end
    local _,notes=R.GetSetMediaItemInfo_String(proxy,'P_NOTES','',false)
    if notes~='' then R.GetSetMediaItemInfo_String(proxy,'P_NOTES','',true);changed=true end
    update(proxy,'I_CUSTOMCOLOR',color);update(proxy,'B_LOOPSRC',0)
    update(proxy,'I_GROUPID',0)
    update(proxy,'C_BEATATTACHMODE',0);update(proxy,'I_MIXFLAG',1)
    update(proxy,'D_FADEINLEN',0);update(proxy,'D_FADEOUTLEN',0)
    update(proxy,'D_SNAPOFFSET',0)
    -- Native item gestures cannot move this block vertically or create a
    -- new-track drag preview. The service handles only its horizontal motion.
    update(proxy,'C_LOCK',1)
    local entry={
     proxy=proxy,track=folder.track,pos=b.pos,len=b.finish-b.pos,members=b.members,
     segment=b.segment,segmentKey=folder.segmentKey,
    }
    entries[#entries+1]=entry;lookup[proxy]=entry
   end
  end end
  for _,it in ipairs(proxies) do if not retained[it] then R.DeleteTrackMediaItem(R.GetMediaItemTrack(it),it);changed=true end end
  R.PreventUIRefresh(-1)
  local state={entries=entries,lookup=lookup,change=R.GetProjectStateChangeCount(proj)}
  self.projects[proj]=state
  if changed then R.UpdateArrange() end
  return state
 end
 function self:split(proj,at,underMouse,selectionMode)
  -- Snapshot the selected proxies before rebuilding, which may replace stale blocks.
  local selected={}
  if underMouse then
   if M.is_proxy(R,underMouse) then selected[underMouse]=true end
  else
   for i=0,R.CountSelectedMediaItems(proj)-1 do
    local item=R.GetSelectedMediaItem(proj,i)
    if M.is_proxy(R,item) then selected[item]=true end
   end
  end
  if not next(selected) then return false end
  if self.drag or R.GetExtState(NS,'drag_active')=='1' then return true end

  local state=self:rebuild(proj)
  local plan,selectedSegments={},{}
  for _,entry in ipairs(state.entries) do
   if selected[entry.proxy] and at>entry.pos+EPS and at<entry.pos+entry.len-EPS then
    local leftId,rightId=R.genGuid(),R.genGuid()
    if selectionMode==2 or (selectionMode==4 and R.IsMediaItemSelected(entry.proxy)) then
     selectedSegments[leftId]=true
    elseif selectionMode~=4 then
     selectedSegments[rightId]=true
    end
    for _,member in ipairs(entry.members) do
     local item,pos=member.item,member.pos
     local finish=pos+get(R,item,'D_LENGTH')
     local crosses=pos<at-EPS and finish>at+EPS
     local step={item=item,key=entry.segmentKey,segment=entry.segment}
     if crosses then
      if get(R,item,'C_LOCK')%2==1 then
       return true,'В точке разреза есть заблокированный айтем.'
      end
      local ok,chunk=R.GetItemStateChunk(item,'',true)
      if not ok then return true,'REAPER не смог прочитать один из айтемов.' end
      step.chunk=chunk
      step.rightId=rightId
     end
     step.leftId=pos<at-EPS and leftId or rightId
     plan[#plan+1]=step
    end
   end
  end
  if #plan==0 then return true end

  R.Undo_BeginBlock2(proj)
  R.PreventUIRefresh(1)
  local applied={}
  local ok,err=xpcall(function()
   for _,step in ipairs(plan) do
    if step.chunk then
     step.right=assert(R.SplitMediaItem(step.item,at),'REAPER could not split a folder item')
    end
    applied[#applied+1]=step
    assert(R.GetSetMediaItemInfo_String(step.item,step.key,step.leftId,true))
    if step.right then
     assert(R.GetSetMediaItemInfo_String(step.right,step.key,step.rightId,true))
    end
   end
   for _,entry in ipairs(self:rebuild(proj).entries) do
    if selectedSegments[entry.segment] then R.SetMediaItemSelected(entry.proxy,true) end
   end
  end,debug.traceback)
  if not ok then
   for i=#applied,1,-1 do
    local step=applied[i]
    if step.right then
     R.DeleteTrackMediaItem(R.GetMediaItemTrack(step.right),step.right)
     R.SetItemStateChunk(step.item,step.chunk,true)
    else
     R.GetSetMediaItemInfo_String(step.item,step.key,step.segment,true)
    end
   end
  end
  R.PreventUIRefresh(-1)
  R.Undo_EndBlock2(proj,'Split collapsed folder contents',4)
  R.UpdateArrange()
  if not ok then return true,err end
  return true
 end
 function self:edit_with_action(proj,command,mode)
  local label=R.kbd_getTextFromCmd(command,0)
  local usesRazor=mode~=1 or (label and label:lower():find('razor edit',1,true))
  local isCopy=mode==5
  local isCut=mode==6
  local isClipboard=isCopy or isCut
  local deleteTake=command==40129 or command==40130
  local removeFolderContents=command==40697 or deleteTake
  local context=R.GetCursorContext2(true)
  local originalSelection={}
  local hasProxy=false
  for i=0,R.CountSelectedMediaItems(proj)-1 do
   local item=R.GetSelectedMediaItem(proj,i)
   originalSelection[item]=true
   hasProxy=hasProxy or M.is_proxy(R,item)
  end
  if not hasProxy then
   if deleteTake then return false end
   if not usesRazor then return false end
   local hasFolderArea=false
   for i=0,R.CountTracks(proj)-1 do
    local tr=R.GetTrack(proj,i)
    if R.GetMediaTrackInfo_Value(tr,'I_FOLDERDEPTH')>0 and
       R.GetMediaTrackInfo_Value(tr,'I_FOLDERCOMPACT')>0 and R.IsTrackVisible(tr,false) then
     for _,area in ipairs(razor_areas(R,tr)) do
      if area.media then hasFolderArea=true;break end
     end
    end
    if hasFolderArea then break end
   end
   if not hasFolderArea then return false end
  end
  local state=self:rebuild(proj)
  local targets,tracks,folders={}, {}, {}
  local razorForTrack,originalRazors,folderRazors={},{},{}
  local razorFolder={}
  local priorHidden={}
  local copiedFirst,copiedLast
  local function include_track(track)
   local number=track_number(R,track)
   copiedFirst=math.min(copiedFirst or number,number)
   copiedLast=math.max(copiedLast or number,number)
  end
  local function folder_razors(track)
   if folderRazors[track] then return folderRazors[track] end
   local areas=razor_areas(R,track)
   folderRazors[track]=areas
   return areas
  end
  local useFolderRazor=false
  if usesRazor then
   for _,entry in ipairs(state.entries) do
    for _,area in ipairs(folder_razors(entry.track)) do
     if area.media and area.left<entry.pos+entry.len-EPS and area.right>entry.pos+EPS then
      useFolderRazor=true
      break
     end
    end
    if useFolderRazor then break end
   end
  end
  for _,entry in ipairs(state.entries) do
   local ranges={}
   if usesRazor then
    for _,area in ipairs(folder_razors(entry.track)) do
     if area.media and area.left<entry.pos+entry.len-EPS and area.right>entry.pos+EPS then
      ranges[#ranges+1]=area
     end
    end
   end
   local selected=originalSelection[entry.proxy] and not useFolderRazor
   if selected or #ranges>0 then
    folders[entry.track]=true
    if #ranges>0 then razorFolder[entry.track]=true end
    for _,member in ipairs(entry.members) do
     if selected then targets[member.item]=true end
     tracks[member.track]=true
     if selected and isClipboard then include_track(member.track) end
     for _,area in ipairs(ranges) do
      if member.pos<area.right-EPS and member.pos+get(R,member.item,'D_LENGTH')>area.left+EPS then
       local list=razorForTrack[member.track] or {}
       razorForTrack[member.track]=list
       list[area]=true
       if isClipboard then include_track(member.track) end
      end
     end
    end
   end
  end
  if not next(targets) and not next(razorForTrack) then return useFolderRazor end
  if R.GetExtState(NS,'drag_active')=='1' then
   if not removeFolderContents or (R.JS_Mouse_GetState and R.JS_Mouse_GetState(1)==1) then return true end
   R.DeleteExtState(NS,'drag_active',false)
  end
  local grouping=R.GetToggleCommandStateEx(0,1156)==1
  for item in pairs(originalSelection) do
   if R.ValidatePtr2(proj,item,'MediaItem*') and not M.is_proxy(R,item) then
    local parent=R.GetParentTrack(R.GetMediaItemTrack(item))
    while parent do
     if R.GetMediaTrackInfo_Value(parent,'I_FOLDERCOMPACT')>0 then
      priorHidden[item]=true
      break
     end
     parent=R.GetParentTrack(parent)
    end
   end
  end
  local sourceFolder=next(folders)
  if sourceFolder and next(folders,sourceFolder) then sourceFolder=nil end
  if isClipboard and sourceFolder then
   for item in pairs(originalSelection) do
    if R.ValidatePtr2(proj,item,'MediaItem*') and not M.is_proxy(R,item)
      and not priorHidden[item] and not targets[item] then
     sourceFolder=nil;break
    end
   end
   if sourceFolder and next(razorForTrack) then
    for i=0,R.CountTracks(proj)-1 do
     local track=R.GetTrack(proj,i)
     if track~=sourceFolder and #razor_areas(R,track)>0 then sourceFolder=nil;break end
    end
   end
  end
  local snapshot
  if isClipboard and sourceFolder then snapshot=capture_clipboard(sourceFolder,targets,razorForTrack) end
  if command==40130 and R.MB('Удалить содержимое выбранного блока папки?','Folder Items',4)~=6 then
   return true
  end
  if not isCopy then R.Undo_BeginBlock2(proj) end
  R.PreventUIRefresh(1)
  for item in pairs(originalSelection) do
   if R.ValidatePtr2(proj,item,'MediaItem*') and (M.is_proxy(R,item) or priorHidden[item] or deleteTake) then
    R.SetMediaItemSelected(item,false)
   end
  end
  for item in pairs(targets) do R.SetMediaItemSelected(item,true) end
  for track,areas in pairs(razorForTrack) do
   local _,old=R.GetSetMediaTrackInfo_String(track,'P_RAZOREDITS_EXT','',false)
   local ranges={}
   originalRazors[track]=old
   if old~='' then ranges[#ranges+1]=old end
   for area in pairs(areas) do ranges[#ranges+1]=('%.17g %.17g "" 0 1'):format(area.left,area.right) end
   R.GetSetMediaTrackInfo_String(track,'P_RAZOREDITS_EXT',table.concat(ranges,','),true)
  end
  -- Keep generated MIDI blocks out of the native clipboard and razor edits.
  for track in pairs(razorFolder) do
   local kept={}
   local pureFolder=true
   for i=0,R.CountTrackMediaItems(track)-1 do
    if not M.is_proxy(R,R.GetTrackMediaItem(track,i)) then pureFolder=false;break end
   end
   if pureFolder then
    local areas,original=razor_areas(R,track)
    for _,area in ipairs(areas) do if not area.media then kept[#kept+1]=area.text end end
    originalRazors[track]=original
    R.GetSetMediaTrackInfo_String(track,'P_RAZOREDITS_EXT',table.concat(kept,','),true)
   else
    sourceFolder=nil
   end
  end
  -- Folder scope replaces temporary item grouping for the native command.
  if grouping then R.Main_OnCommandEx(1156,0,proj) end
  -- The folder block explicitly targets media even when the TCP held focus.
  local focusRemove=label and (label:find('Remove items/tracks/env',1,true) or
   label:find('Remove tracks/items/env',1,true))
  local forceItemFocus=isClipboard or removeFolderContents or focusRemove
  local nativeCommand=command
  if removeFolderContents then nativeCommand=40006 end
  if useFolderRazor and isCopy and (command==40698 or command==40060) then nativeCommand=40057 end
  if useFolderRazor and isCut and command==40699 then nativeCommand=40059 end
  if forceItemFocus and context~=1 then R.SetCursorContext(1,nil) end
  local ok,err=xpcall(function()
   R.Main_OnCommandEx(nativeCommand,0,proj)
   -- Host removal can skip the selected media on hidden tracks. Finish
   -- removing the remaining members of the selected block in the same Undo.
   if removeFolderContents and not useFolderRazor then
    for item in pairs(targets) do
     if R.ValidatePtr2(proj,item,'MediaItem*') and get(R,item,'C_LOCK')%2==0 then
      R.DeleteTrackMediaItem(R.GetMediaItemTrack(item),item)
     end
    end
   end
  end,debug.traceback)
  if forceItemFocus and context>=0 and context~=1 then R.SetCursorContext(context,nil) end
  if grouping then R.Main_OnCommandEx(1156,0,proj) end
  for track,old in pairs(originalRazors) do
   R.GetSetMediaTrackInfo_String(track,'P_RAZOREDITS_EXT',old,true)
  end
  local selectedAfter={}
  for track in pairs(tracks) do
   for i=0,R.CountTrackMediaItems(track)-1 do
    local item=R.GetTrackMediaItem(track,i)
    if R.IsMediaItemSelected(item) then
     selectedAfter[item]=true
     R.SetMediaItemSelected(item,false)
    end
   end
  end
  for item in pairs(priorHidden) do
   if R.ValidatePtr2(proj,item,'MediaItem*') then R.SetMediaItemSelected(item,true) end
  end
  if deleteTake then
   for item in pairs(originalSelection) do
    if R.ValidatePtr2(proj,item,'MediaItem*') and not M.is_proxy(R,item) then R.SetMediaItemSelected(item,true) end
   end
  end
  local rebuilt=self:rebuild(proj)
  for _,entry in ipairs(rebuilt.entries) do
   if isCopy then
    R.SetMediaItemSelected(entry.proxy,originalSelection[entry.proxy]==true)
   elseif folders[entry.track] then
    for _,member in ipairs(entry.members) do
     if selectedAfter[member.item] then
      R.SetMediaItemSelected(entry.proxy,true)
      break
     end
    end
   end
  end
  if ok and isClipboard and sourceFolder and copiedFirst then
   local offset=copiedFirst-track_number(R,sourceFolder)
   R.SetExtState(NS,'folder_clipboard',('%s|%d|%d'):format(
    R.GetTrackGUID(sourceFolder),offset,copiedLast-copiedFirst),false)
   if snapshot then R.SetExtState(NS,'folder_payload',snapshot,false) end
  end
  R.PreventUIRefresh(-1)
  if not isCopy then
   R.Undo_EndBlock2(proj,mode==1 and 'Split collapsed folder contents' or 'Edit collapsed folder contents',4)
  end
  R.UpdateArrange()
  return true,not ok and err or nil
 end
 local function paste_clipboard(proj,track,destinations,at,payload)
  local anchor,stop=payload:match('^([^\n]+)\n()')
  anchor=assert(tonumber(anchor),'Invalid folder clipboard')
  local packets={}
  while stop<=#payload do
   local offset,left,right,segment,length,body=payload:match(
    '^(%d+)|([^|]+)|([^|]+)|([^|]*)|(%d+)\n()',stop)
   assert(body,'Invalid folder clipboard entry')
   stop=body+tonumber(length)
   local destination=assert(destinations[tonumber(offset)],'Folder clipboard destination changed')
   packets[#packets+1]={track=destination,left=tonumber(left),right=tonumber(right),
    segment=segment,chunk=payload:sub(body,stop-1)}
  end
  local key=segment_key(R,track)
  local created,pasted,segments={},{},{}
  local ok,err=xpcall(function()
   for _,packet in ipairs(packets) do
    local item=copy_chunk(packet.track,packet.chunk)
    created[#created+1]=item
    local oldPosition=get(R,item,'D_POSITION')
    local oldEnd=oldPosition+get(R,item,'D_LENGTH')
    local lock=get(R,item,'C_LOCK')
    set(R,item,'C_LOCK',0)
    if packet.right<oldEnd-EPS then
     local right=assert(R.SplitMediaItem(item,packet.right))
     created[#created+1]=right
     R.DeleteTrackMediaItem(packet.track,right)
    end
    if packet.left>oldPosition+EPS then
     local left=item
     item=assert(R.SplitMediaItem(item,packet.left))
     created[#created+1]=item
     R.DeleteTrackMediaItem(packet.track,left)
    end
    set(R,item,'D_POSITION',at+packet.left-anchor)
    set(R,item,'C_LOCK',lock)
    segments[packet.segment]=segments[packet.segment] or R.genGuid()
    R.GetSetMediaItemInfo_String(item,key,segments[packet.segment],true)
    R.SetMediaItemSelected(item,false)
    pasted[item]=true
   end
  end,debug.traceback)
  if not ok then
   for _,item in ipairs(created) do
    if R.ValidatePtr2(proj,item,'MediaItem*') then
     R.DeleteTrackMediaItem(R.GetMediaItemTrack(item),item)
    end
   end
   return nil,err
  end
  return pasted
 end
 function self:paste_with_action(proj,command)
  local guid,offset,span=R.GetExtState(NS,'folder_clipboard'):match('^([^|]+)|(%d+)|(%d+)$')
  if not guid then return false end
  offset,span=tonumber(offset),tonumber(span)
  local track=R.GetSelectedTrack(proj,0)
  if track and R.GetMediaTrackInfo_Value(track,'I_FOLDERDEPTH')<=0 then track=nil end
  if not track then
   for i=0,R.CountTracks(proj)-1 do
    local candidate=R.GetTrack(proj,i)
    if R.GetTrackGUID(candidate)==guid then track=candidate;break end
   end
  end
  if not track then return false end
  local first=track_number(R,track)
  local depth=R.GetMediaTrackInfo_Value(track,'I_FOLDERDEPTH')
  if depth<=0 then return false end
  local destination,existing,byOffset={},{},{}
  for i=first,first+offset+span-1 do
   local child=R.GetTrack(proj,i)
   if not child or depth<=0 then
    return true,'В папке назначения недостаточно дорожек для вставки.'
   end
   depth=depth+R.GetMediaTrackInfo_Value(child,'I_FOLDERDEPTH')
   if i>=first+offset-1 then
    destination[child]=true
    byOffset[i-first+1]=child
    for index=0,R.CountTrackMediaItems(child)-1 do existing[R.GetTrackMediaItem(child,index)]=true end
   end
  end
  local selected={}
  for i=0,R.CountSelectedTracks(proj)-1 do selected[#selected+1]=R.GetSelectedTrack(proj,i) end
  local context=R.GetCursorContext2(true)
  local payload=R.GetExtState(NS,'folder_payload')
  if payload~='' and (command==42398 or command==40058) then
   R.Undo_BeginBlock2(proj)
   R.PreventUIRefresh(1)
   local ok,pasted,message=xpcall(function()
    return paste_clipboard(proj,track,byOffset,R.GetCursorPositionEx(proj),payload)
   end,debug.traceback)
   if ok and pasted then
    for i=R.CountSelectedMediaItems(proj)-1,0,-1 do R.SetMediaItemSelected(R.GetSelectedMediaItem(proj,i),false) end
    for _,entry in ipairs(self:rebuild(proj).entries) do
     if entry.track==track then for _,member in ipairs(entry.members) do
      if pasted[member.item] then R.SetMediaItemSelected(entry.proxy,true);break end
     end end
    end
   end
   R.PreventUIRefresh(-1)
   R.Undo_EndBlock2(proj,'Paste collapsed folder contents',4)
   R.UpdateArrange()
   return true,not ok and pasted or message
  end
  R.Undo_BeginBlock2(proj)
  R.PreventUIRefresh(1)
  R.SetOnlyTrackSelected(R.GetTrack(proj,first+offset-1))
  R.SetCursorContext(1,nil)
  local ok,message=xpcall(function() R.Main_OnCommandEx(command,0,proj) end,debug.traceback)
  local pasted,segments={},{}
  local key=segment_key(R,track)
  for i=R.CountSelectedMediaItems(proj)-1,0,-1 do
   local item=R.GetSelectedMediaItem(proj,i)
   if not existing[item] and destination[R.GetMediaItemTrack(item)] and not M.is_proxy(R,item) then
    local original=item_string(R,item,key) or ''
    segments[original]=segments[original] or R.genGuid()
    R.GetSetMediaItemInfo_String(item,key,segments[original],true)
    pasted[item]=true
    R.SetMediaItemSelected(item,false)
   end
  end
  for i=R.CountSelectedTracks(proj)-1,0,-1 do
   R.SetTrackSelected(R.GetSelectedTrack(proj,i),false)
  end
  for _,current in ipairs(selected) do R.SetTrackSelected(current,true) end
  if context>=0 then R.SetCursorContext(context,nil) end
  local rebuilt=self:rebuild(proj)
  for _,entry in ipairs(rebuilt.entries) do
   if entry.track==track then
    for _,member in ipairs(entry.members) do
     if pasted[member.item] then R.SetMediaItemSelected(entry.proxy,true);break end
    end
   end
  end
  R.PreventUIRefresh(-1)
  R.Undo_EndBlock2(proj,'Paste collapsed folder contents',4)
  R.UpdateArrange()
  return true,not ok and message or nil
 end
 function self:begin_marquee(proj,mode)
  local state=self.projects[proj]
  if not state or #state.entries==0 then return end
  local before={}
  if mode~='replace' then
   for i=0,R.CountSelectedMediaItems(proj)-1 do
    local item=R.GetSelectedMediaItem(proj,i)
    if state.lookup[item] then before[item]=true end
   end
  end
  return {proj=proj,mode=mode,before=before}
 end
 function self:finish_marquee(box,left,right,top,bottom)
  local state=self.projects[box.proj]
  if not state then return end
  local changed,hit=false,false
  local rows={}
  for _,entry in ipairs(state.entries) do
   if R.ValidatePtr2(box.proj,entry.proxy,'MediaItem*') then
    if rows[entry.track]==nil then
     local y=R.GetMediaTrackInfo_Value(entry.track,'I_TCPY')
     local h=R.GetMediaTrackInfo_Value(entry.track,'I_TCPH')
     rows[entry.track]=h>0 and y<bottom and y+h>top
    end
    local inside=rows[entry.track] and entry.pos<right and entry.pos+entry.len>left
    local before=box.before[entry.proxy]==true
    local selected=inside
    if box.mode=='add' then selected=inside or before end
    if box.mode=='toggle' then selected=inside~=before end
    if R.IsMediaItemSelected(entry.proxy)~=selected then
     R.SetMediaItemSelected(entry.proxy,selected)
     changed=true
    end
    hit=hit or inside
   end
  end
  if hit then R.SetCursorContext(1,nil) end
  if changed then R.UpdateArrange() end
 end
 copy_chunk=function(track,chunk)
  local clone=assert(R.AddMediaItemToTrack(track))
  local ids={}
  chunk=chunk:gsub('(\n%s*I?GUID%s+)({[^}\r\n]+})',function(prefix)
   return prefix..R.genGuid()
  end):gsub('(\n%s*POOLEDEVTS%s+)({[^}\r\n]+})',function(prefix,id)
   ids[id]=ids[id] or R.genGuid()
   return prefix..ids[id]
  end)
  if not R.SetItemStateChunk(clone,chunk,false) then
   R.DeleteTrackMediaItem(track,clone)
   error('REAPER could not copy a folder item')
  end
  return clone
 end
 function self:razor_hit(track,mouseTime,pixelsPerSecond)
  if not track or R.GetMediaTrackInfo_Value(track,'I_FOLDERCOMPACT')<=0 then return end
  for _,area in ipairs(razor_areas(R,track)) do
   if area.media then
    local edge=math.min(6/pixelsPerSecond,(area.right-area.left)/4)
    if mouseTime>area.left+edge and mouseTime<area.right-edge then return area,true end
    if mouseTime>=area.left-edge and mouseTime<=area.right+edge then return nil,true end
   end
  end
 end
 function self:begin_razor_drag(proj,track,area,mouseTime,mouseX,copy)
  local state=self.projects[proj]
  if not state then return false end
  local members={}
  for _,entry in ipairs(state.entries) do
   if entry.track==track and entry.pos<area.right-EPS and entry.pos+entry.len>area.left+EPS then
    for _,m in ipairs(entry.members) do
     local finish=m.pos+get(R,m.item,'D_LENGTH')
     if finish>area.left+EPS and m.pos<area.right-EPS then
      if not copy and get(R,m.item,'C_LOCK')%2==1 then return false end
      members[#members+1]=m
     end
    end
   end
  end
  if #members==0 then return false end
  local _,original=razor_areas(R,track)
  self.drag={proj=proj,entry={track=track,pos=area.left,members=members,segmentKey=segment_key(R,track)},razor=area,
   originalRazor=original,offset=mouseTime-area.left,startX=mouseX,delta=0,copy=copy}
  return true
 end
 function self:begin_drag(proj,item,mouseTime,mouseX,copy,mediaAnchor)
  local state=self.projects[proj]
  if not state or not R.ValidatePtr2(proj,item,'MediaItem*') then return false end
  local e=state.lookup[item]
  if not e and (not mediaAnchor or copy or M.is_proxy(R,item)
    or not R.IsMediaItemSelected(item) or get(R,item,'C_LOCK')%2==1) then return false end
  local entries=e and {e} or {}
  local moveSelection=R.IsMediaItemSelected(item)
  if moveSelection then
   for _,entry in ipairs(state.entries) do
    if entry~=e and R.ValidatePtr2(proj,entry.proxy,'MediaItem*') and R.IsMediaItemSelected(entry.proxy) then
     entries[#entries+1]=entry
    end
   end
  end
  if #entries==0 then return false end
  e=e or {pos=get(R,item,'D_POSITION'),snapOffset=get(R,item,'D_SNAPOFFSET')}
  local members,owner,earliest={},{},e.pos
  for _,entry in ipairs(entries) do
   earliest=math.min(earliest,entry.pos)
   for _,m in ipairs(entry.members) do
    if not R.ValidatePtr2(proj,m.item,'MediaItem*') or (not copy and get(R,m.item,'C_LOCK')%2==1) then
     return false
    end
    if not owner[m.item] then
     members[#members+1]=m
     owner[m.item]=entry
    end
   end
  end
  if moveSelection and not copy then
   for i=0,R.CountSelectedMediaItems(proj)-1 do
    local selected=R.GetSelectedMediaItem(proj,i)
    if not owner[selected] and not M.is_proxy(R,selected) and get(R,selected,'C_LOCK')%2==0 then
     local pos=get(R,selected,'D_POSITION')
     members[#members+1]={item=selected,pos=pos,track=R.GetMediaItemTrack(selected)}
     earliest=math.min(earliest,pos)
    end
   end
  end
  if not copy then table.sort(members,function(a,b) return a.pos<b.pos end) end
  self.drag={proj=proj,entry=e,entries=entries,members=members,owner=owner,
   earliest=earliest,offset=mouseTime-e.pos,startX=mouseX,delta=0,undo=false,copy=copy,
   change=R.GetProjectStateChangeCount(proj)}
  R.SetCursorContext(1,nil)
  return true
 end
 local function member_at(d,m)
  return R.ValidatePtr2(d.proj,m.item,'MediaItem*') and R.GetMediaItemTrack(m.item)==m.track
   and math.abs(get(R,m.item,'D_POSITION')-(m.pos+d.delta))<EPS
 end
 function self:move_drag(proj,mouseTime,mouseX,snap)
  local d=self.drag;if not d or d.proj~=proj then return false end
  local e=d.entry
  for _,entry in ipairs(d.entries or {}) do
   if not R.ValidatePtr2(proj,entry.proxy,'MediaItem*') then self:end_drag(true);return false end
  end
  if not d.razor and not d.copy and R.GetProjectStateChangeCount(proj)~=d.change then
   for _,m in ipairs(d.members) do
    if not member_at(d,m) or get(R,m.item,'C_LOCK')%2==1 then self:end_drag(true);return false end
   end
  end
  if not d.started and math.abs(mouseX-d.startX)<3 then return false end
  if not d.started and e.proxy then R.SetMediaItemSelected(e.proxy,true) end
  d.started=true
  local target=math.max(0,mouseTime-d.offset)
  if snap then
   local snapOffset=e.snapOffset or 0
   target=math.max(0,R.SnapToGrid(proj,target+snapOffset)-snapOffset)
  end
  if d.earliest then target=math.max(e.pos-d.earliest,target) end
  local delta=target-e.pos
  if math.abs(delta-d.delta)<EPS then return false end
  local movingRight=delta>d.delta
  d.delta=delta
  if d.razor or d.copy then return true end
  if not d.undo then R.Undo_BeginBlock2(proj);d.undo=true end
  -- Move the media along with its folder block so the native folder peaks
  -- and every selected item follow the same offset.
  R.PreventUIRefresh(1)
  local first,last,step=1,#d.members,1
  if movingRight then first,last,step=last,first,-1 end
  for i=first,last,step do
   local m=d.members[i]
   R.SetMediaItemPosition(m.item,m.pos+delta,false)
  end
  for _,entry in ipairs(d.entries) do
   R.SetMediaItemPosition(entry.proxy,entry.pos+delta,false)
   if R.GetMediaItemTrack(entry.proxy)~=entry.track then R.MoveMediaItemToTrack(entry.proxy,entry.track) end
  end
  R.PreventUIRefresh(-1)
  R.UpdateArrange()
  d.change=R.GetProjectStateChangeCount(proj)
  return true
 end
 local function commit_drag(d)
  local e=d.entry
  local plan={}
  local area=d.razor
  for _,member in ipairs(d.members or e.members) do
   if not R.ValidatePtr2(d.proj,member.item,'MediaItem*')
    or (not d.copy and get(R,member.item,'C_LOCK')%2==1)
    or math.abs(get(R,member.item,'D_POSITION')-member.pos)>EPS then return end
   local ok,chunk=R.GetItemStateChunk(member.item,'',false)
   if not ok then return end
   plan[#plan+1]={item=member.item,track=member.track,pos=member.pos,chunk=chunk}
  end
  R.Undo_BeginBlock2(d.proj)
  R.PreventUIRefresh(1)
  local applied={}
  local segments={}
  local ok,err=xpcall(function()
   for _,step in ipairs(plan) do
    local item=step.item
    step.created={}
    applied[#applied+1]=step
    if d.copy then
     item=copy_chunk(step.track,step.chunk)
     step.created[#step.created+1]=item
     set(R,item,'C_LOCK',0)
    end
    if area then
     if area.right<step.pos+get(R,item,'D_LENGTH')-EPS then
      step.created[#step.created+1]=assert(R.SplitMediaItem(item,area.right))
     end
     if area.left>step.pos+EPS then
      item=assert(R.SplitMediaItem(item,area.left))
      step.created[#step.created+1]=item
     end
     if d.copy then
      for _,part in ipairs(step.created) do
       if part~=item then R.DeleteTrackMediaItem(step.track,part) end
      end
     end
    end
    set(R,item,'D_POSITION',get(R,item,'D_POSITION')+d.delta)
    R.SetMediaItemSelected(item,false)
    if d.copy then
     local source=d.owner and d.owner[step.item] or e
     segments[source]=segments[source] or R.genGuid()
     R.GetSetMediaItemInfo_String(item,source.segmentKey,segments[source],true)
    end
   end
   if area then
    local kept={}
    for text in d.originalRazor:gmatch('[^,]+') do
     if d.copy or text~=area.text then kept[#kept+1]=text end
    end
    kept[#kept+1]=('%.17g %.17g "" 0 1'):format(area.left+d.delta,area.right+d.delta)
    R.GetSetMediaTrackInfo_String(e.track,'P_RAZOREDITS_EXT',table.concat(kept,','),true)
   end
  end,debug.traceback)
  if not ok then
   for _,step in ipairs(applied) do
    for _,item in ipairs(step.created) do
     if R.ValidatePtr2(d.proj,item,'MediaItem*') then R.DeleteTrackMediaItem(step.track,item) end
    end
    if not d.copy then R.SetItemStateChunk(step.item,step.chunk,false) end
   end
  end
  R.PreventUIRefresh(-1)
  R.Undo_EndBlock2(d.proj,d.copy and 'Copy collapsed folder contents' or 'Move folder razor area',4)
  R.UpdateArrange()
  if not ok then error(err) end
 end
 local function join_dragged_blocks(d,state)
  local moved,parents={},{}
  for _,entry in ipairs(d.entries) do
   moved[entry]=true
   parents[entry.track]=parents[entry.track] or {}
  end
  for _,entry in ipairs(state.entries) do
   local entries=parents[entry.track]
   if entries then
    local start=entry.pos+(moved[entry] and d.delta or 0)
    entries[#entries+1]={entry=entry,start=start,finish=start+entry.len}
   end
  end
  local joined={}
  local function join_component(component)
   local moving,stationary=false,false
   for _,node in ipairs(component) do
    if moved[node.entry] then moving=true else stationary=true end
   end
   if not moving or not stationary then return end
   local segment=R.genGuid()
   local byTrack={}
   for _,node in ipairs(component) do
    for _,member in ipairs(node.entry.members) do
     local item=member.item
     if R.ValidatePtr2(d.proj,item,'MediaItem*') then
      R.GetSetMediaItemInfo_String(item,node.entry.segmentKey,segment,true)
      local take=R.GetActiveTake(item)
      if take and not R.TakeIsMIDI(take) then
       local list=byTrack[member.track] or {}
       byTrack[member.track]=list
       local start=get(R,item,'D_POSITION')
       list[#list+1]={item=item,start=start,finish=start+get(R,item,'D_LENGTH'),
        moved=moved[node.entry]==true,lane=get(R,item,'I_FIXEDLANE')}
      end
     end
    end
   end
   for _,items in pairs(byTrack) do
    table.sort(items,function(a,b) return a.start==b.start and a.finish<b.finish or a.start<b.start end)
    for i,left in ipairs(items) do
     for j=i+1,#items do
      local right=items[j]
      local overlap=left.finish-right.start
      if overlap<=EPS then break end
      if left.moved~=right.moved and left.lane==right.lane and left.finish<=right.finish+EPS then
       set(R,left.item,'D_FADEOUTLEN_AUTO',overlap)
       set(R,right.item,'D_FADEINLEN_AUTO',overlap)
       break
      end
     end
    end
   end
   joined[segment]=true
  end
  for _,entries in pairs(parents) do
   table.sort(entries,function(a,b) return a.start<b.start end)
   local component,finish={},-math.huge
   for _,node in ipairs(entries) do
    if node.start>=finish-EPS then
     join_component(component)
     component,finish={},-math.huge
    end
    component[#component+1]=node
    finish=math.max(finish,node.finish)
   end
   join_component(component)
  end
  return joined
 end
 function self:end_drag(cancel)
  local d=self.drag;if not d then return end
  if d.razor or d.copy then
   self.drag=nil
   local state=self.projects[d.proj]
   if state then state.change=-1 end
   if not cancel and math.abs(d.delta)>EPS then commit_drag(d) end
   return
  end
  local replacedBlocks={}
  if not cancel and math.abs(d.delta)>EPS then
   for _,m in ipairs(d.members) do
    if not member_at(d,m) or get(R,m.item,'C_LOCK')%2==1 then cancel=true;break end
   end
  end
  if cancel then
   if math.abs(d.delta)>EPS then
    for _,m in ipairs(d.members) do
     if member_at(d,m) then set(R,m.item,'D_POSITION',m.pos) end
    end
   end
   for _,entry in ipairs(d.entries) do
    if R.ValidatePtr2(d.proj,entry.proxy,'MediaItem*') then set(R,entry.proxy,'D_POSITION',entry.pos) end
   end
   R.UpdateArrange()
  elseif math.abs(d.delta)>EPS then
   local selected={}
   for i=0,R.CountSelectedMediaItems(d.proj)-1 do selected[#selected+1]=R.GetSelectedMediaItem(d.proj,i) end
   local grouped=R.GetToggleCommandStateEx(0,1156)==1
   local ripple=R.GetToggleCommandStateEx(0,40311)==1 and 40311 or (R.GetToggleCommandStateEx(0,40310)==1 and 40310 or 40309)
   R.PreventUIRefresh(1)
   local ok,err=xpcall(function()
    -- Apply the native edit from the starting positions once for envelopes
    -- and crossfades, with both position changes in the same UI refresh.
    for _,m in ipairs(d.members) do set(R,m.item,'D_POSITION',m.pos) end
    for _,it in ipairs(selected) do R.SetMediaItemSelected(it,false) end
    for _,m in ipairs(d.members) do R.SetMediaItemSelected(m.item,true) end
    -- Scope the native batch operation to these members, even if a source is
    -- also grouped with media elsewhere. Restore both modes in this call.
    if grouped then R.Main_OnCommand(1156,0) end
    if ripple~=40309 then R.Main_OnCommand(40309,0) end
    if R.GetToggleCommandStateEx(0,1156)==0 and R.GetToggleCommandStateEx(0,40309)==1 then
     R.ApplyNudge(d.proj,0,0,1,math.abs(d.delta),d.delta<0,0)
    end
    -- ApplyNudge skips some source-less empty items.
    for _,m in ipairs(d.members) do set(R,m.item,'D_POSITION',m.pos+d.delta) end
   end,debug.traceback)
   if grouped and R.GetToggleCommandStateEx(0,1156)~=1 then R.Main_OnCommand(1156,0) end
   if ripple~=40309 then R.Main_OnCommand(ripple,0) end
   for _,m in ipairs(d.members) do if R.ValidatePtr2(d.proj,m.item,'MediaItem*') then
    if not ok then set(R,m.item,'D_POSITION',m.pos) end
    R.SetMediaItemSelected(m.item,false)
   end end
   for _,it in ipairs(selected) do if R.ValidatePtr2(d.proj,it,'MediaItem*') then R.SetMediaItemSelected(it,true) end end
   if not ok then cancel=true;d.error=err end
   for _,entry in ipairs(d.entries) do
    if R.ValidatePtr2(d.proj,entry.proxy,'MediaItem*') then
     set(R,entry.proxy,'D_POSITION',entry.pos+(cancel and 0 or d.delta))
    else
     replacedBlocks[#replacedBlocks+1]=entry
    end
   end
   R.PreventUIRefresh(-1);R.UpdateArrange()
  end
  if not cancel then
   local state=self.projects[d.proj]
   local joined
   if state and math.abs(d.delta)>EPS then joined=join_dragged_blocks(d,state) end
   for _,entry in ipairs(d.entries) do entry.pos=entry.pos+d.delta end
   for _,m in ipairs(d.members) do m.pos=m.pos+d.delta end
   if (joined and next(joined)) or #replacedBlocks>0 then
    for _,entry in ipairs(self:rebuild(d.proj).entries) do
     local selected=joined and joined[entry.segment]
     if not selected then
      for _,previous in ipairs(replacedBlocks) do
       if previous.track==entry.track and math.abs(previous.pos-entry.pos)<EPS
        and math.abs(previous.len-entry.len)<EPS then selected=true;break end
      end
     end
     if selected then R.SetMediaItemSelected(entry.proxy,true) end
    end
   end
  end
  if d.undo then R.Undo_EndBlock2(d.proj,'Move collapsed folder contents',4) end
  self.drag=nil
  local state=self.projects[d.proj]
  if state then state.change=-1 end
  if d.error then error(d.error) end
 end
 function self:update(proj,mouseDown,now)
  if self.drag then return end
  local state=self.projects[proj]
  if not state then if not mouseDown then return self:rebuild(proj) end;return end
  if not mouseDown and state.change~=R.GetProjectStateChangeCount(proj) and now>=(state.nextScan or 0) then
   state=self:rebuild(proj);state.nextScan=now+.15
  end
 end
 function self:cleanup(proj)
  if self.drag and self.drag.proj==proj then self:end_drag(true) end
  local _,proxies=self:scan(proj)
  if #proxies>0 then
   R.PreventUIRefresh(1)
   for _,it in ipairs(proxies) do R.DeleteTrackMediaItem(R.GetMediaItemTrack(it),it) end
   R.PreventUIRefresh(-1);R.UpdateArrange()
  end
  self.projects[proj]=nil
 end
 return self
end
return M
