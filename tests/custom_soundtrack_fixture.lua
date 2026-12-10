-- Custom soundtrack routing, with no audio assets required.
package.path="OpenLF2-1.2.0/scripts/?.lua;"..package.path
local music=require("base/game/music")
local calls={}
local ctx={music=function(kind,value)calls[#calls+1]={kind,value}end}
for _,track in ipairs(music.tracks) do music.play(track) end
music.play("BGM\\STAGE3.WMA")
music.play_selected()
music.flush(ctx)
local played=0
for _,call in ipairs(calls) do
    if call[1]=="play" then assert(call[2]=="bgm/main.wma");played=played+1 end
end
assert(played==#music.tracks+1)
music.stop();music.resume();music.flush(ctx)
assert(calls[#calls-1][1]=="stop" and calls[#calls][1]=="resume")
print("custom soundtrack fixture passed")
