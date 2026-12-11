-- Verify narrator coverage in the actual compiled campaign bundle.
local definitions=require("base/game/campaign_data")
local chapters=0
for _,d in ipairs(definitions) do
    for _,c in ipairs(d.chapters) do
        assert(c.intro[1].speaker.role=="narrator",d.id..":"..c.id)
        assert(#c.intro[1].text>0 and #c.intro[1].text<=240)
        chapters=chapters+1
    end
end
assert(#definitions==14 and chapters==83)
print("Narrator coverage: "..chapters.." chapters")
