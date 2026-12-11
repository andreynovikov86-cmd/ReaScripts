local script = arg[1]
local function fx(enabled, offline) return {enabled=enabled, offline=offline} end
local function item(track, channels, mode, midi)
  local t={channels=channels,mode=mode or 0,midi=midi,fx={fx(true,false),fx(false,false),fx(true,true)}}
  return {track=track,takes={t},active=t,original=t,selected=true}
end
local function run(name, options)
  options=options or {}
  local a,b={enabled=1},{enabled=0}
  local items={item(a,1), item(a,2), item(b,2,3),item(b,0,0,true),item(a,6)}
  if options.empty then items={} end
  if options.no_take then items[2].active=nil end
  local messages,rendered,refresh,begins,ends,set_calls=0,0,0,0,0,0
  local r={}
  function r.EnumProjects() return 123 end
  function r.CountSelectedMediaItems() return #items end
  function r.GetSelectedMediaItem(_,i) return items[i+1] end
  function r.GetActiveTake(i) return i.active end
  function r.TakeIsMIDI(t) return t.midi or false end
  function r.GetMediaItemTake_Source(t) return t end
  function r.GetMediaSourceNumChannels(t) return t.channels end
  function r.GetMediaItemTakeInfo_Value(t) return t.mode end
  function r.TakeFX_GetCount(t) return #t.fx end
  function r.TakeFX_GetOffline(t,i) return t.fx[i+1].offline end
  function r.TakeFX_SetOffline(t,i,value)
    set_calls=set_calls+1
    if options.offline_error and value and t==items[2].original and i==1 then return end
    t.fx[i+1].offline=value
  end
  function r.TakeFX_SetEnabled() error('Must preserve bypass flags') end
  function r.CountTakes(i) return #i.takes end
  function r.GetMediaItemTrack(i) return i.track end
  function r.GetMediaTrackInfo_Value(t) return t.enabled end
  function r.SetMediaTrackInfo_Value(t,_,v)
    if options.track_error and v==0 then return false end
    t.enabled=v return true
  end
  function r.SelectAllMediaItems(_,v) for _,i in ipairs(items) do i.selected=v end end
  function r.SetMediaItemSelected(i,v) i.selected=v end
  function r.ValidatePtr2() return true end
  function r.Main_OnCommandEx(command)
    if options.cancel and command==40209 then return end
    for _,i in ipairs(items) do
      if i.selected then
        assert(i.track.enabled==0)
        for k,f in ipairs(i.original.fx) do assert(f.offline==(k==3)) end
        local t={channels=options.wrong_channels and 7 or (command==40361 and 1 or 2),fx={fx(true,false)},midi=false}
        table.insert(i.takes,t) i.active=t rendered=rendered+1
      end
    end
  end
  function r.Undo_BeginBlock2() begins=begins+1 end
  function r.Undo_EndBlock2() ends=ends+1 end
  function r.PreventUIRefresh(v) refresh=refresh+v end
  function r.UpdateArrange() end
  function r.ShowMessageBox() messages=messages+1 end
  function r.defer() end
  local env=setmetatable({reaper=r},{__index=_G})
  assert(loadfile(script,'t',env))()
  assert(refresh==0 and begins==ends, 'Unbalanced cleanup')
  assert(a.enabled==1 and b.enabled==0,'Track states not restored')
  local failure=options.cancel or options.wrong_channels or options.offline_error or options.track_error or options.no_take
  assert(messages==(failure and 1 or 0),'Unexpected error count')
  for _,i in ipairs(items) do
    assert(i.selected,'Selection not restored')
    for k,f in ipairs(i.original.fx) do
      assert(f.enabled==(k~=2),'Bypass flags changed')
      assert(f.offline==((failure and k==3) or not failure),'Wrong original Offline state')
    end
    if not failure then
      assert(i.active~=i.original and i.active.fx[1].offline,'Rendered FX not offline')
    end
  end
  if options.empty or options.no_take then assert(begins==0 and rendered==0 and set_calls==0) end
  if not failure and not options.empty then assert(rendered==5) end
  print('PASS '..name)
end
run('mixed mono/stereo, mono channel mode, MIDI, multichannel, bypass preservation')
run('cancel second batch',{cancel=true})
run('wrong rendered channel count',{wrong_channels=true})
run('offline setter refusal restores partially offlined originals',{offline_error=true})
run('track bypass failure',{track_error=true})
run('empty selection',{empty=true})
run('empty item preflight',{no_take=true})
