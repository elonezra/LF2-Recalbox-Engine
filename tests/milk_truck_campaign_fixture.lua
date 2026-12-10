-- Validate authored campaign tuning, props, references and co-op scenes.
package.path="OpenLF2-1.2.0/scripts/?.lua;"..package.path
local campaign=require("base/game/campaign")
local definitions=require("base/game/campaign_data")
local def
for _,entry in ipairs(definitions) do
 if entry.id=="the-missing-milk-truck" then def=entry end
end
assert(def and #def.chapters==5)
local maps,fighters,seen={},{},{}
local function actor(ref)
 if ref.id and not seen[ref.id] then
  seen[ref.id]=true
  fighters[#fighters+1]={id=ref.id,name=ref.name}
 end
end
local count,scenes,props,full=0,0,0,0
for i,ch in ipairs(def.chapters) do
 local m=ch.map
 maps[m.resolved_row]={id=m.resolved_id,path=m.resolved_path}
 for _,lines in ipairs({ch.intro,ch.outro}) do
  for _,l in ipairs(lines) do actor(l.speaker) end
 end
 for _,w in ipairs(ch.waves) do
  count=count+1
  for _,e in ipairs(w.enemies) do actor(e);if e.full_mp then full=full+1;assert(e.id==52) end end
  for _,a in ipairs(w.allies or {}) do actor(a) end
  props=props+#(w.props or {})
  if w.scene then
   scenes=scenes+1
   for _,a in ipairs(w.scene.actors) do actor(a.speaker) end
  end
 end
end
assert(count==17 and scenes==17 and props>0 and full==1)
local valid=assert(campaign.validate(def,maps,fighters))
local session=assert(campaign.create(valid,{11,9}))
assert(campaign.advance_dialogue(session)=="battle")
assert(campaign.wave_options(session).enemies[1].count==6)
local w=def.chapters[1].waves[1]
local old=w.props;w.props={999999};assert(not campaign.validate(def,maps,fighters));w.props=old
w.enemies[1].hp=1001;assert(not campaign.validate(def,maps,fighters));w.enemies[1].hp=nil
w.enemies[1].full_mp="yes";assert(not campaign.validate(def,maps,fighters));w.enemies[1].full_mp=nil
assert(campaign.validate(def,maps,fighters))
print("milk truck campaign fixture passed")
