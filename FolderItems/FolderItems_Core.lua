-- Native silent folder blocks, derived from the descendants of a folder track.
local M={}
-- Keep recognizing blocks saved by Compact Tracks.
local TAG='P_EXT:AndreyNovikov.CompactFolder'
local PROXY_SEGMENT='P_EXT:AndreyNovikov.FolderItemsSegment'
local SEGMENT_PREFIX='P_EXT:AndreyNovikov.FolderItems_'
local PREVIEW_SOURCE='FOLDERITEMSPREVIEW'
local DRAG_PREVIEW='P_EXT:AndreyNovikov.FolderItemsDragPreview'
local NATIVE_RAZOR='P_EXT:AndreyNovikov.FolderItemsNativeRazor'
local ITEM_MUTE='P_EXT:AndreyNovikov.FolderItemsMute'
local PROXY_MUTE='P_EXT:AndreyNovikov.FolderItemsProxyMute'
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
local function mute_state(R,item)
 local raw=item_string(R,item,ITEM_MUTE)
 local manual,solo,owners=raw:match('^(%d)|(-?%d+)|(.+)$')
 if not manual then return end
 local state={manual=tonumber(manual),solo=tonumber(solo),owners={},raw=raw}
 for owner in owners:gmatch('[^|]+') do state.owners[owner]=true end
 return state
end
local function effective_solo(state)
 return state.solo==-1 and 0 or state.solo
end
local function write_mute(R,item,state,edits)
 local owners={}
 for owner in pairs(state.owners) do owners[#owners+1]=owner end
 table.sort(owners)
 local owned=#owners>0
 local raw=owned and ('%d|%d|%s'):format(state.manual,state.solo,table.concat(owners,'|')) or ''
 if raw~=state.raw then R.GetSetMediaItemInfo_String(item,ITEM_MUTE,raw,true);state.raw=raw end
 local mute,solo=owned and 1 or state.manual,owned and effective_solo(state) or state.solo
 if edits then
  edits[item]={mute=mute,solo=solo}
  return
 end
 local changed=set(R,item,'B_MUTE_ACTUAL',mute)
 return set(R,item,'C_MUTE_SOLO',solo) or changed
end
local function apply_mute_edits(R,proj,edits)
 if not next(edits) then return end
 local batches={[0]={},[1]={}}
 local playing=(R.GetPlayStateEx(proj)&1)==1
 if playing then
  for item,edit in pairs(edits) do
   if get(R,item,'B_MUTE_ACTUAL')~=edit.mute or get(R,item,'C_MUTE_SOLO')~=edit.solo then
    local batch=batches[edit.mute]
    batch[#batch+1]=item
   end
  end
 end
 if #batches[0]>0 or #batches[1]>0 then
  -- The native actions invalidate buffered playback. SetMediaItemInfo_Value
  -- alone leaves already buffered audio playing for up to the buffer length.
  local selected={}
  for i=0,R.CountSelectedMediaItems(proj)-1 do selected[#selected+1]=R.GetSelectedMediaItem(proj,i) end
  local grouped=R.GetToggleCommandStateEx(0,1156)==1
  for _,item in ipairs(selected) do R.SetMediaItemSelected(item,false) end
  R.SetExtState(NS,'applying_native_mute','1',false)
  local ok,err=xpcall(function()
   if grouped then R.Main_OnCommandEx(1156,0,proj) end
   for value,batch in pairs(batches) do
    if #batch>0 then
     for _,item in ipairs(batch) do R.SetMediaItemSelected(item,true) end
     R.Main_OnCommandEx(value==1 and 40719 or 40720,0,proj)
     for _,item in ipairs(batch) do R.SetMediaItemSelected(item,false) end
    end
   end
  end,debug.traceback)
  if grouped and R.GetToggleCommandStateEx(0,1156)~=1 then R.Main_OnCommandEx(1156,0,proj) end
  for _,batch in pairs(batches) do for _,item in ipairs(batch) do R.SetMediaItemSelected(item,false) end end
  for _,item in ipairs(selected) do R.SetMediaItemSelected(item,true) end
  R.DeleteExtState(NS,'applying_native_mute',false)
  if not ok then error(err,0) end
 end
 for item,edit in pairs(edits) do
  local changed=set(R,item,'B_MUTE_ACTUAL',edit.mute)
  if set(R,item,'C_MUTE_SOLO',edit.solo) or changed then R.UpdateItemInProject(item) end
 end
end
local function has_mute_owner(R,item,owner)
 return item_string(R,item,ITEM_MUTE):find('|'..owner,1,true)~=nil
end
local function proxy_mute_change(R,item)
 local shown=item_string(R,item,PROXY_MUTE)
 local current=get(R,item,'B_MUTE_ACTUAL')
 if shown~='' and tonumber(shown)~=current then return current==1 end
end
local function write_proxy_mute(R,item,muted)
 local changed=set(R,item,'B_MUTE_ACTUAL',muted and 1 or 0)
 local shown=muted and '1' or '0'
 if item_string(R,item,PROXY_MUTE)~=shown then
  R.GetSetMediaItemInfo_String(item,PROXY_MUTE,shown,true)
 end
 return changed
end
local function read_manual_changes(R,item,state)
 if get(R,item,'B_MUTE_ACTUAL')==0 then state.manual=0 end
 local solo=get(R,item,'C_MUTE_SOLO')
 if solo~=effective_solo(state) then state.solo=solo end
end
local function set_folder_mute(R,members,owner,enabled,edits)
 for _,member in ipairs(members) do
  local item=member.item
  local state=mute_state(R,item)
  if state and not edits[item] then read_manual_changes(R,item,state) end
  if enabled or state then
   state=state or {manual=get(R,item,'B_MUTE_ACTUAL'),solo=get(R,item,'C_MUTE_SOLO'),owners={},raw=''}
   state.owners[owner]=enabled or nil
   write_mute(R,item,state,edits)
  end
 end
end
local function razor_areas(R,track)
 local _,text=R.GetSetMediaTrackInfo_String(track,'P_RAZOREDITS_EXT','',false)
 local areas={}
 for area in text:gmatch('[^,]+') do
  local left,right,tail=area:match('^%s*(%S+)%s+(%S+)(.*)')
  local guid=tail and tail:match('^%s*"([^"]*)"')
  left,right=tonumber(left),tonumber(right)
  if left and right then
   local top,bottom=tail:match('"%s+(%S+)%s+(%S+)')
   areas[#areas+1]={left=left,right=right,media=(guid or '')=='',text=area,
    top=tonumber(top) or 0,bottom=tonumber(bottom) or 1}
  end
 end
 return areas,text
end
local function track_number(R,track)
 return math.floor(R.GetMediaTrackInfo_Value(track,'IP_TRACKNUMBER'))
end
local function segment_key(R,folder)
 return SEGMENT_PREFIX..R.GetTrackGUID(folder):gsub('[^%w]','')
end
local function collapsed_ancestor(R,track)
 local folder
 local parent=R.GetParentTrack(track)
 while parent do
  if R.GetMediaTrackInfo_Value(parent,'I_FOLDERCOMPACT')>0 then folder=parent end
  parent=R.GetParentTrack(parent)
 end
 return folder
end
function M.is_proxy(R,it)
 local _,v=R.GetSetMediaItemInfo_String(it,TAG,'',false);return v=='1'
end
function M.new(R)
 local self={projects={},drag=nil}
 local copy_chunk
 local function capture_clipboard(folder,targets)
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
  for item in pairs(targets) do
   local pos=get(R,item,'D_POSITION')
   if not capture(item,pos,pos+get(R,item,'D_LENGTH'),pos) then return end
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
  local muteChanged=false
  for ti=0,R.CountTracks(proj)-1 do
   local tr=R.GetTrack(proj,ti)
   local depth=R.GetMediaTrackInfo_Value(tr,'I_FOLDERDEPTH')
   local collapsed=R.GetMediaTrackInfo_Value(tr,'I_FOLDERCOMPACT')>0
   local hidden=false
   for _,ancestor in ipairs(stack) do if ancestor.collapsed then hidden=true;break end end
   local folder=depth>0 and {
    track=tr,guid=R.GetTrackGUID(tr),items={},visible=collapsed and not hidden and R.IsTrackVisible(tr,false),
    collapsed=collapsed,segmentKey=segment_key(R,tr),
   } or nil
   if folder then folders[#folders+1]=folder end
   for ii=0,R.CountTrackMediaItems(tr)-1 do
    local it=R.GetTrackMediaItem(tr,ii)
    if M.is_proxy(R,it) then proxies[#proxies+1]=it
    else
     local mute=mute_state(R,it)
     local ancestors=mute and {}
     for _,ancestor in ipairs(stack) do
      ancestor.items[#ancestor.items+1]=it
      if mute then ancestors[ancestor.guid]=true end
     end
     if mute then
      read_manual_changes(R,it,mute)
      for owner in pairs(mute.owners) do if not ancestors[owner] then mute.owners[owner]=nil end end
      if write_mute(R,it,mute) then muteChanged=true end
     end
    end
   end
   if folder then stack[#stack+1]=folder end
   if depth<0 then for _=1,-depth do table.remove(stack) end end
  end
  return folders,proxies,muteChanged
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
 -- Match live items in the affected folders. The cached blocks can be stale
 -- when an edit and a mute action run consecutively in the same REAPER tick.
 function self:mute_entries(proj,proxies)
  local folders,entries={},{}
  for _,proxy in ipairs(proxies) do
   local track=R.GetMediaItemTrack(proxy)
   local depth=R.GetMediaTrackInfo_Value(track,'I_FOLDERDEPTH')
   if depth>0 and R.GetMediaTrackInfo_Value(track,'I_FOLDERCOMPACT')>0
      and not collapsed_ancestor(R,track) and R.IsTrackVisible(track,false) then
    local pos=get(R,proxy,'D_POSITION')
    local finish=pos+get(R,proxy,'D_LENGTH')
    local folder=folders[track]
    if not folder then
     folder={guid=R.GetTrackGUID(track),segmentKey=segment_key(R,track),depth=depth,
      items={},ranges={},left=pos,right=finish}
     folders[track]=folder
    end
    folder.ranges[#folder.ranges+1]={proxy=proxy,pos=pos,finish=finish,segment=item_string(R,proxy,PROXY_SEGMENT)}
    folder.left=math.min(folder.left,pos)
    folder.right=math.max(folder.right,finish)
   end
  end
  for track,folder in pairs(folders) do
   local depth=folder.depth
   for i=track_number(R,track),R.CountTracks(proj)-1 do
    local child=R.GetTrack(proj,i)
    for j=0,R.CountTrackMediaItems(child)-1 do
     local item=R.GetTrackMediaItem(child,j)
     local pos=get(R,item,'D_POSITION')
     if pos<folder.right-EPS and pos+get(R,item,'D_LENGTH')>folder.left+EPS and not M.is_proxy(R,item) then
      folder.items[#folder.items+1]=item
     end
    end
    depth=depth+R.GetMediaTrackInfo_Value(child,'I_FOLDERDEPTH')
    if depth<=0 then break end
   end
   local blocks=self:blocks(folder)
   table.sort(folder.ranges,function(a,b) return a.pos<b.pos end)
   local first=1
   for _,range in ipairs(folder.ranges) do
    while blocks[first] and blocks[first].pos<range.pos-EPS do first=first+1 end
    for i=first,#blocks do
     local block=blocks[i]
     if block.pos>range.pos+EPS then break end
     if block.segment==range.segment and math.abs(block.finish-range.finish)<EPS then
      local muted=true
      for _,member in ipairs(block.members) do
       if not has_mute_owner(R,member.item,folder.guid) then muted=false;break end
      end
      entries[range.proxy]={members=block.members,folderGUID=folder.guid,muted=muted}
      break
     end
    end
   end
  end
  return entries
 end
 function self:rebuild(proj)
  local folders,proxies,muteChanged=self:scan(proj)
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
  local retained,entries,lookup,byFolder={},{},{},{}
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
  local changed=muteChanged
  local muteEdits={}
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
    else
     local pending=proxy_mute_change(R,proxy)
     if pending~=nil then
      set_folder_mute(R,b.members,folder.guid,pending,muteEdits)
      changed=true
     end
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
    local muted=true
    for _,member in ipairs(b.members) do
     if not has_mute_owner(R,member.item,folder.guid) then muted=false;break end
    end
    if write_proxy_mute(R,proxy,muted) then changed=true end
    -- Native item gestures cannot move this block vertically or create a
    -- new-track drag preview. The service handles only its horizontal motion.
    update(proxy,'C_LOCK',1)
    local entry={
     proxy=proxy,track=folder.track,pos=b.pos,len=b.finish-b.pos,members=b.members,
     segment=b.segment,segmentKey=folder.segmentKey,folderGUID=folder.guid,muted=muted,
    }
    entries[#entries+1]=entry;lookup[proxy]=entry
    local trackEntries=byFolder[folder.track] or {}
    trackEntries[#trackEntries+1]=entry
    byFolder[folder.track]=trackEntries
   end
  end end
  for _,it in ipairs(proxies) do if not retained[it] then R.DeleteTrackMediaItem(R.GetMediaItemTrack(it),it);changed=true end end
  apply_mute_edits(R,proj,muteEdits)
  R.PreventUIRefresh(-1)
  local state={entries=entries,lookup=lookup,byFolder=byFolder,change=R.GetProjectStateChangeCount(proj)}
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
 function self:mute_with_action(proj,command,mode)
  if R.GetExtState(NS,'applying_native_mute')=='1' then return false end
  if command==40183 and R.GetCursorContext2(true)~=1 then return false end
  local selected,ordinary,proxies={},0,{}
  for i=0,R.CountSelectedMediaItems(proj)-1 do
   local item=R.GetSelectedMediaItem(proj,i)
   local proxy=M.is_proxy(R,item)
   local managed=proxy or mute_state(R,item)
   if managed then
    selected[#selected+1]={item=item,proxy=proxy}
    if proxy then proxies[#proxies+1]=item end
   else
    ordinary=ordinary+1
   end
  end
  if #selected==0 then return false end
  local entries=self:mute_entries(proj,proxies)
  local function wanted(current)
   if mode==10 then return not current end
   return mode==11
  end
  R.Undo_BeginBlock2(proj)
  R.PreventUIRefresh(1)
  local ok,message=xpcall(function()
   local edits={}
   if ordinary>0 then
    for _,target in ipairs(selected) do
     if R.ValidatePtr2(proj,target.item,'MediaItem*') then R.SetMediaItemSelected(target.item,false) end
    end
    R.Main_OnCommandEx(command,0,proj)
   end
   -- Explicitly selected media can keep a manual mute underneath the folder mute.
   for _,target in ipairs(selected) do
    if not target.proxy and R.ValidatePtr2(proj,target.item,'MediaItem*') then
     local mute=mute_state(R,target.item)
     if mute then
      read_manual_changes(R,target.item,mute)
      mute.manual=wanted(mute.manual==1) and 1 or 0
      mute.solo=0
      write_mute(R,target.item,mute,edits)
     else
      set(R,target.item,'B_MUTE',wanted(get(R,target.item,'B_MUTE')==1) and 1 or 0)
     end
    end
   end
   for proxy,entry in pairs(entries) do
    local pending=proxy_mute_change(R,proxy)
    local current=entry.muted
    if pending~=nil then current=pending end
    local enabled=wanted(current)
    set_folder_mute(R,entry.members,entry.folderGUID,enabled,edits)
    write_proxy_mute(R,proxy,enabled)
   end
   apply_mute_edits(R,proj,edits)
  end,debug.traceback)
  for _,target in ipairs(selected) do
   if R.ValidatePtr2(proj,target.item,'MediaItem*') then R.SetMediaItemSelected(target.item,true) end
  end
  R.PreventUIRefresh(-1)
  R.Undo_EndBlock2(proj,'Mute or unmute Folder Items',4)
  R.UpdateArrange()
  return true,not ok and message or nil
 end
 function self:sync_clicked_mute(proj,track)
  local state=self.projects[proj]
  local entries=state and state.byFolder[track]
  if not entries or state.change==R.GetProjectStateChangeCount(proj) then return false end
  local proxies,pending={},{}
  for _,entry in ipairs(entries) do
   local item=entry.proxy
   if R.ValidatePtr2(proj,item,'MediaItem*') and R.GetMediaItemTrack(item)==track then
    local mute=proxy_mute_change(R,item)
    if mute~=nil then
     proxies[#proxies+1]=item
     pending[item]=mute
    end
   end
  end
  if #proxies==0 then return false end
  local matched=self:mute_entries(proj,proxies)
  if not next(matched) then return false end
  R.PreventUIRefresh(1)
  local edits={}
  for proxy,entry in pairs(matched) do
   set_folder_mute(R,entry.members,entry.folderGUID,pending[proxy],edits)
   write_proxy_mute(R,proxy,pending[proxy])
  end
  apply_mute_edits(R,proj,edits)
  R.PreventUIRefresh(-1)
  R.UpdateArrange()
  return true
 end
 function self:clear_native_razor(proj)
  for i=0,R.CountTracks(proj)-1 do
   local track=R.GetTrack(proj,i)
   local _,tag=R.GetSetMediaTrackInfo_String(track,NATIVE_RAZOR,'',false)
   if tag=='1' then
    local envelopes={}
    for _,area in ipairs(razor_areas(R,track)) do
     if not area.media then envelopes[#envelopes+1]=area.text end
    end
    R.GetSetMediaTrackInfo_String(track,'P_RAZOREDITS_EXT',table.concat(envelopes,','),true)
    R.GetSetMediaTrackInfo_String(track,NATIVE_RAZOR,'',true)
   end
  end
 end
 function self:prepare_native_razor(proj)
  local stack={}
  local relevant=false
  for i=0,R.CountTracks(proj)-1 do
   local track=R.GetTrack(proj,i)
   local depth=R.GetMediaTrackInfo_Value(track,'I_FOLDERDEPTH')
   local inherited=stack[#stack]
   local areas,original=razor_areas(R,track)
   local media={}
   for _,area in ipairs(areas) do
    if area.media then media[#media+1]=('%.17g %.17g "" 0 1'):format(area.left,area.right) end
   end
   if inherited and #inherited>0 and #media==0 then
    local combined=table.concat(inherited,',')
    if original~='' then combined=original..','..combined end
    R.GetSetMediaTrackInfo_String(track,NATIVE_RAZOR,'1',true)
    R.GetSetMediaTrackInfo_String(track,'P_RAZOREDITS_EXT',combined,true)
   end
   if depth>0 then
    if inherited and #inherited>0 then
     stack[#stack+1]=inherited
    elseif #media>0 and R.GetMediaTrackInfo_Value(track,'I_FOLDERCOMPACT')>0 and R.IsTrackVisible(track,false) then
     stack[#stack+1]=media
     relevant=true
    else
     stack[#stack+1]={}
    end
   elseif depth<0 then
    for _=1,-depth do table.remove(stack) end
   end
  end
  return relevant
 end
 function self:begin_native_razor(proj,track,time)
  for _,area in ipairs(razor_areas(R,track)) do
   if time>=area.left-EPS and time<=area.right+EPS then
    return self:prepare_native_razor(proj)
   end
  end
  return false
 end
 function self:edit_with_action(proj,command,mode)
  if R.GetExtState(NS,'native_razor')=='down' then return false end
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
  if usesRazor and not deleteTake then
   local relevant=self:prepare_native_razor(proj)
   if relevant then
    if not isCopy then R.Undo_BeginBlock2(proj) end
    local nativeCommand=command
    if isCopy and (command==40698 or command==40060) then nativeCommand=40057 end
    if isCut and command==40699 then nativeCommand=40059 end
    if context~=1 then R.SetCursorContext(1,nil) end
    local ok,message=xpcall(function()
     R.Main_OnCommandEx(nativeCommand,0,proj)
    end,debug.traceback)
    if context>=0 and context~=1 then R.SetCursorContext(context,nil) end
    self:clear_native_razor(proj)
    if not isCopy then
     self:rebuild(proj)
     R.Undo_EndBlock2(proj,'Edit folder Razor areas',-1)
    end
    if ok and isClipboard then R.SetExtState(NS,'folder_clipboard','native_razor',false) end
    return true,not ok and message or nil
   end
  end
  if not hasProxy then return false end
  local state=self:rebuild(proj)
  local targets,tracks,folders={},{},{}
  local priorHidden={}
  local copiedFirst,copiedLast
  for _,entry in ipairs(state.entries) do
   if originalSelection[entry.proxy] then
    folders[entry.track]=true
    for _,member in ipairs(entry.members) do
     targets[member.item]=true
     tracks[member.track]=true
     if isClipboard then
      local number=track_number(R,member.track)
      copiedFirst=math.min(copiedFirst or number,number)
      copiedLast=math.max(copiedLast or number,number)
     end
    end
   end
  end
  if not next(targets) then return false end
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
  end
  local snapshot
  if isClipboard and sourceFolder then snapshot=capture_clipboard(sourceFolder,targets) end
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
  -- Folder scope replaces temporary item grouping for the native command.
  if grouping then R.Main_OnCommandEx(1156,0,proj) end
  -- The folder block explicitly targets media even when the TCP held focus.
  local focusRemove=label and (label:find('Remove items/tracks/env',1,true) or
   label:find('Remove tracks/items/env',1,true))
  local forceItemFocus=isClipboard or removeFolderContents or focusRemove
  local nativeCommand=command
  if removeFolderContents then nativeCommand=40006 end
  if forceItemFocus and context~=1 then R.SetCursorContext(1,nil) end
  local ok,err=xpcall(function()
   R.Main_OnCommandEx(nativeCommand,0,proj)
   -- Host removal can skip the selected media on hidden tracks. Finish
   -- removing the remaining members of the selected block in the same Undo.
   if removeFolderContents then
    for item in pairs(targets) do
     if R.ValidatePtr2(proj,item,'MediaItem*') and get(R,item,'C_LOCK')%2==0 then
      R.DeleteTrackMediaItem(R.GetMediaItemTrack(item),item)
     end
    end
   end
  end,debug.traceback)
  if forceItemFocus and context>=0 and context~=1 then R.SetCursorContext(context,nil) end
  if grouping then R.Main_OnCommandEx(1156,0,proj) end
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
    local folder=track or collapsed_ancestor(R,packet.track)
    if folder then
     local key=segment_key(R,folder)
     local bySegment=segments[key] or {}
     segments[key]=bySegment
     bySegment[packet.segment]=bySegment[packet.segment] or R.genGuid()
     R.GetSetMediaItemInfo_String(item,key,bySegment[packet.segment],true)
    end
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
 local function paste_snapshot(proj,folder,destinations,payload)
  R.Undo_BeginBlock2(proj)
  R.PreventUIRefresh(1)
  local ok,pasted,message=xpcall(function()
   return paste_clipboard(proj,folder,destinations,R.GetCursorPositionEx(proj),payload)
  end,debug.traceback)
  if ok and pasted then
   for i=R.CountSelectedMediaItems(proj)-1,0,-1 do R.SetMediaItemSelected(R.GetSelectedMediaItem(proj,i),false) end
   local represented={}
   for _,entry in ipairs(self:rebuild(proj).entries) do
    if not folder or entry.track==folder then
     for _,member in ipairs(entry.members) do
      if pasted[member.item] then
       represented[member.item]=true
       R.SetMediaItemSelected(entry.proxy,true)
      end
     end
    end
   end
   if not folder then
    for item in pairs(pasted) do if not represented[item] then R.SetMediaItemSelected(item,true) end end
   end
  end
  R.PreventUIRefresh(-1)
  R.Undo_EndBlock2(proj,'Paste collapsed folder contents',4)
  R.UpdateArrange()
  return true,not ok and pasted or message
 end
 function self:paste_with_action(proj,command)
  local metadata=R.GetExtState(NS,'folder_clipboard')
  local payload=R.GetExtState(NS,'folder_payload')
  if metadata=='native_razor' then
   if command~=42398 and command~=40058 then return false end
   local context=R.GetCursorContext2(true)
   R.Undo_BeginBlock2(proj)
   if context~=1 then R.SetCursorContext(1,nil) end
   R.Main_OnCommandEx(40058,0,proj)
   if context>=0 and context~=1 then R.SetCursorContext(context,nil) end
   self:rebuild(proj)
   R.Undo_EndBlock2(proj,'Paste Razor areas including hidden tracks',-1)
   return true
  end
  local guid,offset,span=metadata:match('^([^|]+)|(%d+)|(%d+)$')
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
  if payload~='' and (command==42398 or command==40058) then
   return paste_snapshot(proj,track,byOffset,payload)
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
  if not d.copy and R.GetProjectStateChangeCount(proj)~=d.change then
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
  if d.copy then return true end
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
  for _,member in ipairs(d.members or e.members) do
   if not R.ValidatePtr2(d.proj,member.item,'MediaItem*')
    or (not d.copy and get(R,member.item,'C_LOCK')%2==1)
    or math.abs(get(R,member.item,'D_POSITION')-member.pos)>EPS then return end
   local ok,chunk=R.GetItemStateChunk(member.item,'',false)
   if not ok then return end
   plan[#plan+1]={item=member.item,track=member.track,pos=member.pos,chunk=chunk}
  end
  if not d.undo then R.Undo_BeginBlock2(d.proj) end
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
    set(R,item,'D_POSITION',get(R,item,'D_POSITION')+d.delta)
    R.SetMediaItemSelected(item,false)
    if d.copy then
     local source=d.owner and d.owner[step.item] or e
     segments[source]=segments[source] or R.genGuid()
     R.GetSetMediaItemInfo_String(item,source.segmentKey,segments[source],true)
    end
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
  if not d.undo then R.Undo_EndBlock2(d.proj,'Copy collapsed folder contents',4) end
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
  if d.copy then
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
 local function discard_stale_previews(proj)
  for i=0,R.CountTracks(proj)-1 do
   local track=R.GetTrack(proj,i)
   local _,razor=R.GetSetMediaTrackInfo_String(track,DRAG_PREVIEW,'',false)
   if razor~='' then
    R.GetSetMediaTrackInfo_String(track,'P_RAZOREDITS_EXT',razor,true)
    R.GetSetMediaTrackInfo_String(track,DRAG_PREVIEW,'',true)
   end
   for j=R.CountTrackMediaItems(track)-1,0,-1 do
    local item=R.GetTrackMediaItem(track,j)
    if item_string(R,item,DRAG_PREVIEW)=='1' then R.DeleteTrackMediaItem(track,item) end
   end
  end
 end
 function self:update(proj,mouseDown,now)
  if self.drag then return end
  local state=self.projects[proj]
  if not state then
   if not mouseDown then
    discard_stale_previews(proj)
    self:clear_native_razor(proj)
    return self:rebuild(proj)
   end
   return
  end
  if not mouseDown and state.change~=R.GetProjectStateChangeCount(proj) and now>=(state.nextScan or 0) then
   self:clear_native_razor(proj)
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
