-- SPDX-License-Identifier: MIT
local C=require("base/game/constants")
local catalog=require("base/game/catalog")
local navigation=require("base/ui/input")
local font=require("base/ui/font")
local S={}
local presets={
    {name="Bandits FC",ids={30,31,31,33,32}},
    {name="Ninja United",ids={5,5,5,5,5}},
    {name="Fire & Ice FC",ids={7,8,51,34,34}},
    {name="Royal Knights",ids={6,1,37,37,50}},
    {name="Purple Devils",ids={52,68,39,39,39}}
}
local jokes={
    "The Bandits stole the referee's whistle. Play on!",
    "Rudolf insists that his clones count as one player.",
    "Firen: The ball is not a barbecue. Freeze: Not anymore.",
    "Louis: Armour is mandatory. Deep: Even for the referee?",
    "Julian: I demand a rematch before we even start."
}
local function safe(s) return tostring(s):gsub("[^ -~]","?"):sub(1,60) end
local function wrap(n,d,max) return (n-1+d)%max+1 end
local function reset_input(s) s.input=navigation.create() end
local function preset(s,side,index)
    s.preset[side]=index
    s.rosters[side]={}
    for i,id in ipairs(presets[index].ids) do s.rosters[side][i]=assert(s.by_id[id],"missing standard fighter "..id) end
end
function S.create()
    local s={fighters=catalog.load(),maps=catalog.backgrounds(),by_id={},objects={},rosters={},preset={1,2},
        teams={1,1,1,1},players=1,size=5,mode=1,field=1,ball=1,cursor=1,round=1,phase="setup"}
    for i,f in ipairs(s.fighters) do if not s.by_id[f.id] then s.by_id[f.id]=i end end
    preset(s,1,1);preset(s,2,2)
    -- Exact asset identification needs local visual inspection. Only clear filename hints are auto-listed.
    local seen={}
    for _,o in ipairs(catalog.objects().list) do
        local p=o.path:lower()
        if (o.kind==1 or o.kind==2 or o.kind==4) and not seen[o.id]
            and (p:find("soccer",1,true) or p:find("football",1,true) or p:find("foot_ball",1,true)) then
            s.objects[#s.objects+1]={id=o.id,name="Football candidate: "..p};seen[o.id]=true
        end
    end
    local function add(id,name)
        if catalog.objects().by_id[id] and not seen[id] then
            s.objects[#s.objects+1]={id=id,name=name};seen[id]=true
        end
    end
    add(C.item_ids.stone,"Rockball");add(C.item_ids.baseball,"Baseball");add(C.item_ids.wooden_box,"Crateball")
    -- Explicitly permit other native pickup items, even with generic filenames.
    for _,o in ipairs(catalog.objects().list) do
        if o.kind==1 or o.kind==2 or o.kind==4 then add(o.id,"Item "..o.id.." "..o.path) end
    end
    assert(#s.objects>0,"no usable ball items")
    s.fields={}
    for i,m in ipairs(s.maps) do
        if m.path=="bg/e/085/bg.dat" or m.path=="bg/e/027/bg.dat" or i==1 then
            s.fields[#s.fields+1]={row=i-1,name=m.path=="bg/e/085/bg.dat" and "Arena" or
                (m.path=="bg/e/027/bg.dat" and "C. Exam Arena" or "HK Coliseum")}
        end
    end
    assert(#s.fields>0)
    reset_input(s)
    return s
end
local function team_name(s,side)
    return s.preset[side]==0 and "Custom Team" or presets[s.preset[side]].name
end
local function rows(s)
    local r={}
    local function add(name,value,change) r[#r+1]={name=name,value=value,change=change} end
    add("Mode",s.mode==1 and "Free match" or "World Cup",function(d) s.mode=3-s.mode;if s.mode==2 then for i=1,4 do s.teams[i]=1 end end end)
    add("Local players",s.players,function(d) s.players=wrap(s.players,d,4);s.size=math.max(s.size,s.players) end)
    add("Players per side",s.size,function(d) s.size=wrap(s.size-2,d,3)+2;s.players=math.min(s.players,s.size) end)
    add("Field",s.fields[s.field].name,function(d) s.field=wrap(s.field,d,#s.fields) end)
    add("Ball",s.objects[s.ball].name,function(d) s.ball=wrap(s.ball,d,#s.objects) end)
    add("Blue team",team_name(s,1),function(d) preset(s,1,wrap(math.max(1,s.preset[1]),d,#presets)) end)
    if s.mode==1 then add("Red team",team_name(s,2),function(d) preset(s,2,wrap(math.max(1,s.preset[2]),d,#presets)) end) end
    for i=1,s.players do
        local p=i
        add("P"..p.." side",s.teams[p]==1 and "BLUE" or "RED",function()
            if s.mode==1 then s.teams[p]=3-s.teams[p] end
        end)
    end
    for side=1,(s.mode==1 and 2 or 1) do
        for i=1,s.size do
            local a,b=side,i
            add((a==1 and "Blue " or "Red ")..b,s.fighters[s.rosters[a][b]].name,function(d)
                s.rosters[a][b]=wrap(s.rosters[a][b],d,#s.fighters);s.preset[a]=0
            end)
        end
    end
    add("START","A to confirm")
    return r
end
function S.match_options(s)
    local slots,counts={}, {0,0}
    for p=1,s.players do
        local side=s.mode==2 and 1 or s.teams[p]
        counts[side]=counts[side]+1
        assert(counts[side]<=s.size,"Too many humans on one side")
        slots[p-1]={kind="human",fighter=s.rosters[side][counts[side]],team=side}
    end
    local slot=s.players
    for side=1,2 do
        for i=counts[side]+1,s.size do
            slots[slot]={kind="computer",fighter=s.rosters[side][i],team=side};slot=slot+1
        end
    end
    return {mode=C.modes.versus,difficulty=C.difficulties.normal,background=s.fields[s.field].row,
        backgrounds=s.maps,fighters=s.fighters,slots=slots,football={ball_id=s.objects[s.ball].id,
            goals=3,ticks=5400,names={team_name(s,1),team_name(s,2)}}}
end
function S.result(s,winner,score)
    s.result_winner=winner;s.score={score[1],score[2]};s.phase="result";reset_input(s)
end
function S.update(s,held,ctx)
    local k=navigation.sample(s.input,held)
    if s.phase=="setup" then
        local r=rows(s);s.cursor=math.min(s.cursor,#r)
        if k=="b" then ctx.action("campaigns")
        elseif k=="u" then s.cursor=wrap(s.cursor,-1,#r)
        elseif k=="d" then s.cursor=wrap(s.cursor,1,#r)
        elseif k=="l" or k=="r" then
            if r[s.cursor].change then r[s.cursor].change(k=="l" and -1 or 1);s.problem=nil end
        elseif k=="c" then
            if s.cursor==#r then
                s.round=1
                if s.mode==2 then preset(s,2,1);s.phase="intro";reset_input(s)
                else ctx.action("football_start") end
            elseif r[s.cursor].change then r[s.cursor].change(1) end
        end
    elseif s.phase=="intro" then
        if k=="b" then s.phase="setup";reset_input(s)
        elseif k=="c" then ctx.action("football_start") end
    elseif s.phase=="result" then
        if k=="b" then s.phase="setup";reset_input(s)
        elseif k=="c" then
            if s.mode==2 and s.result_winner==1 then
                if s.round==#presets then s.phase="complete"
                else s.round=s.round+1;preset(s,2,s.round);s.phase="intro" end
                reset_input(s)
            elseif s.mode==2 then s.phase="intro";reset_input(s)
            else s.phase="setup";reset_input(s) end
        end
    elseif s.phase=="complete" and (k=="c" or k=="b") then s.phase="setup";reset_input(s) end
end
local function text(ctx,s,x,y,color,align) font.gdi(ctx,safe(s),x,y,color or 0xe2eaf6,nil,align) end
function S.draw(s,ctx)
    ctx.viewport(794,550,8,20,43)
    ctx.fill(0,0,794,75,16,40,71)
    text(ctx,"LITTLE FIGHTER | FOOTBALL",397,22,0xffdc8c,"center")
    if s.phase=="setup" then
        local r=rows(s);local first=math.floor((s.cursor-1)/10)*10+1
        for i=first,math.min(first+9,#r) do
            local y=88+(i-first)*36
            local active=i==s.cursor
            ctx.fill(65,y,664,31,active and 37 or 18,active and 76 or 39,active and 122 or 65)
            text(ctx,r[i].name,80,y+8,0xffffff)
            text(ctx,r[i].value,710,y+8,0xffdf9a,"right")
        end
        text(ctx,"D-pad: move / change   A: select   B: back",397,478,nil,"center")
        text(ctx,"Page "..(math.floor((s.cursor-1)/10)+1).." / "..math.ceil(#r/10),397,500,nil,"center")
    elseif s.phase=="intro" then
        text(ctx,"WORLD CUP | ROUND "..s.round.." / "..#presets,397,130,0xffdc8c,"center")
        text(ctx,team_name(s,1).." vs "..team_name(s,2),397,190,nil,"center")
        text(ctx,jokes[s.round],397,245,nil,"center")
        text(ctx,"A: kick off   B: settings",397,420,nil,"center")
    elseif s.phase=="result" then
        text(ctx,"FULL TIME",397,130,0xffdc8c,"center")
        text(ctx,s.score[1].." : "..s.score[2],397,190,0xffffff,"center")
        text(ctx,s.result_winner==-1 and "DRAW" or team_name(s,s.result_winner).." WINS!",397,240,nil,"center")
        text(ctx,s.mode==2 and (s.result_winner==1 and "A: continue" or "A: retry round") or "A: settings",397,420,nil,"center")
    else
        text(ctx,"WORLD CUP CHAMPIONS!",397,180,0xffdc8c,"center")
        text(ctx,"The referee has finally returned.",397,240,nil,"center")
        text(ctx,"A: return",397,420,nil,"center")
    end
    if s.problem then text(ctx,s.problem,397,529,0xff9999,"center") end
end
function S.describe(s) return "football="..s.phase.." round="..s.round end
return S
