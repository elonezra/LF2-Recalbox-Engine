-- Run with Lua 5.1/LuaJIT from repository root.
package.path = "OpenLF2-1.2.0/scripts/?.lua;" .. package.path
package.preload["base/ui/font"] = function() return {} end
local campaign = require("base/game/campaign")
local dialogue = require("base/ui/campaign_dialogue")
local fighters = {{id=1,name="Deep"},{id=30,name="Bandit"}}
local maps = {{id=7,path="bg/example.dat"}}
local function chapter(id,next_id)
    return {id=id,title=id,map={resolved_row=1,resolved_id=7,resolved_path="bg/example.dat"},
        intro={{speaker={role="player_1"},text="Hello"}},outro={},
        waves={{enemies={{id=30,name="Bandit",solo=2,coop=4}}},
               {boss=true,enemies={{id=30,name="Bandit",solo=1,coop=2}}}},next=next_id}
end
local def={schema_version=1,id="test",chapters={chapter("one","two"),chapter("two",nil)}}
engine = {read_resource = function(path)
    if path == "data/data.txt" then
        return "<object>\nid: 30 type: 0 file: data/bandit.txt\n<object_end>"
    end
    return "<bmp_begin>\nname: Bandit\160Variant\nhead: sprite/bandit.bmp\n<bmp_end>"
end}
local authored_fighters = require("base/game/catalog").load()
assert(authored_fighters[1].name == "Bandit\160Variant")
assert(authored_fighters[1].catalog_name == "Bandit")
assert(campaign.validate(def, maps, authored_fighters))
def.chapters[1].waves[1].enemies[1].name = "Hunter"
assert(not campaign.validate(def, maps, authored_fighters))
def.chapters[1].waves[1].enemies[1].name = "Bandit"
local validated=assert(campaign.validate(def,maps,fighters))
for n=1,4 do
    local ids={}
    for i=1,n do ids[i]=1 end
    local party=assert(campaign.create(validated,ids))
    assert(#party.fighters==n)
    assert(campaign.create(validated,ids,campaign.checkpoint(party)))
    assert(campaign.advance_dialogue(party)=="battle")
    assert(campaign.wave_options(party).enemies[1].count==2*n)
end
assert(not campaign.create(validated,{1,1,1,1,1}))
local wave={enemies={{id=30,solo=3,coop=10},{id=30,solo=2,coop=8}},props={122,100}}
local enemies,props=campaign.scaled_wave(wave,4)
assert(enemies[1].count+enemies[2].count==20 and #props==4)
assert(wave.enemies[1].coop==10 and #wave.props==2)
local boss={boss=true,enemies={{id=30,solo=1,coop=1,hp=500}},props={100}}
local b,p=campaign.scaled_wave(boss,4)
assert(b[1].count==1 and b[1].hp==750 and #p==1)
assert(campaign.player_role("player_4")==4 and not campaign.player_role("player_5"))
local session=assert(campaign.create(validated,{1,1}))
assert(session.phase=="intro")
assert(campaign.advance_dialogue(session)=="battle")
assert(campaign.wave_options(session).enemies[1].count==4)
assert(campaign.battle_result(session,"victory")=="battle")
assert(session.wave==2)
assert(campaign.battle_result(session,"defeat")=="defeat")
assert(campaign.defeat_choice(session,"retry_chapter")=="intro" and session.wave==1)
campaign.advance_dialogue(session)
campaign.battle_result(session,"victory")
assert(campaign.battle_result(session,"victory")=="outro")
assert(campaign.advance_dialogue(session)=="intro" and session.chapter==2)
local saved=campaign.checkpoint(session)
assert(campaign.create(validated,{1,1},saved).chapter==2)
assert(not campaign.create(validated,{1},saved))
campaign.advance_dialogue(session)
campaign.battle_result(session,"defeat")
assert(not campaign.defeat_choice(session,"restart_campaign",false))
assert(campaign.defeat_choice(session,"restart_campaign",true)=="intro" and session.chapter==1)
def.chapters[1].map.resolved_id=999
assert(not campaign.validate(def,maps,fighters))
local box=dialogue.create({{name="John",text="Hello there"},{name="John",text="Bye"}})
dialogue.update(box,false)
dialogue.update(box,true)
assert(box.index==1 and box.visible==11)
dialogue.update(box,true)
assert(box.index==1)
dialogue.update(box,false)
dialogue.update(box,true)
assert(box.index==2 and not box.done)
print("campaign state and dialogue fixture passed")
