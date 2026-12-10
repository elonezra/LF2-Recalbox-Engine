-- Campaign wave formation with a full enemy wave and a downed player.
package.path="OpenLF2-1.2.0/scripts/?.lua;"..package.path
local c=require("base/game/constants")
for _,name in ipairs({"sounds","music","objects"}) do package.preload["base/game/"..name]=function()return {}end end
package.preload["base/i18n/i18n"]=function()return {}end
local stage=require("base/game/stage")
local function fighter(team,human,hp,name)
 return {record={kind=c.record_kinds.character},team=team,human=human,hp=hp,mp=77,campaign_ally_name=name,x_int=750,z_int=410}
end
for _,width in ipairs({794,1200,2500}) do
 local a,b,ally=fighter(1,true,250),fighter(1,true,0),fighter(1,false,175,"John")
 local s={items={[0]=a,[1]=b,[20]=ally},stage={width=width,zboundary={350,480}},stage_bound=width,camera=400,camera_step=5}
 for i=21,40 do s.items[i]=fighter(c.teams.enemies,false,180) end
 stage.campaign_formation(s)
 assert(s.camera==0 and s.camera_step==0 and a.hp==250 and b.hp==0 and ally.hp==175 and a.mp==77)
 for i=21,40 do
  local e=s.items[i]
  for _,f in ipairs({a,b,ally}) do assert(e.x_int-f.x_int>=280) end
  assert(e.x_int<794 and e.z_int>=350 and e.z_int<=480)
 end
end
print("campaign formation fixture passed")
