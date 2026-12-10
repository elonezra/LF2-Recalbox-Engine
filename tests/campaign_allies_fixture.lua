-- Campaign ally lifecycle; actual native AI and assets require smoke tests.
package.path="OpenLF2-1.2.0/scripts/?.lua;"..package.path
local constants=require("base/game/constants")
package.preload["base/i18n/i18n"]=function()return {}end
package.preload["base/game/sounds"]=function()return {}end
package.preload["base/game/music"]=function()return {}end
package.preload["base/game/objects"]=function()return {
 place=function(state,index,id)
    local v={record={id=id,kind=constants.record_kinds.character},pair_rest={}}
    state.items[index]=v
    return v
 end
}end
local stage=require("base/game/stage")
local state={items={[0]={human=true,hp=500,record={id=8},x_int=50,z_int=400,pair_rest={}}},
 stage={width=1200,zboundary={350,480}},stage_bound=1200}
local run=stage.create(9)
local specs={{id=8,name="Freeze",hp=300},{id=7,name="Firen",hp=300}}
stage.join_campaign_allies(state,run,specs)
local index=constants.first_spawned_slot
local ally=state.items[index]
assert(ally and ally.record.id==7 and ally.hp==300 and ally.team==1 and not ally.human)
assert(ally.campaign_ally_name=="Firen" and run.joined_allies[8])
stage.join_campaign_allies(state,run,specs)
assert(state.items[index]==ally and not state.items[index+1])
ally.hp=0
stage.join_campaign_allies(state,run,specs)
assert(ally.hp==0)
state.items[index]=nil
stage.join_campaign_allies(state,run,specs)
assert(not state.items[index])
local next_run=stage.create(9)
stage.join_campaign_allies(state,next_run,specs)
assert(state.items[index] and state.items[index].hp==300)
print("campaign ally fixture passed")
