-- A concussive follow steps onto the enemy's square, so it uses the normal
-- movement prompt. The prompt is skipped when that step cannot happen.

local origin = dgn.point(20, 20)

local function reset_floor()
    you.change_species("Human")
    debug.clear_barbs()
    debug.clear_xom()
    dgn.reset_level()
    dgn.fill_grd_area(1, 1, dgn.GXM - 2, dgn.GYM - 2, "floor")
    you.moveto(origin.x, origin.y)
    debug.new_turn()
end

local function clear_pack()
    debug.clua("_allow_prompt = true")
    you.moveto(origin.x, origin.y + 1)
    debug.new_turn()
    local held = {}
    for i = 0, 51 do
        local item = items.inslot(i)
        if item then
            held[#held + 1] = item
        end
    end
    for _, item in ipairs(held) do
        if item.equipped then
            item.remove()
            debug.finish_delays()
            debug.new_turn()
        end
        item.drop()
        debug.new_turn()
    end
    you.moveto(origin.x, origin.y)
    debug.new_turn()
end

local function pickup_and_equip(spec)
    local placed = test.place_items_at(origin, spec)
    assert(#placed == 1, "could not create " .. spec)
    assert(items.pickup(placed[1]), "could not pick up " .. spec)
    debug.new_turn()
    wiz.identify_all_items()
end

local function wield(spec)
    clear_pack()
    pickup_and_equip(spec)
    local weapon
    for i = 0, 51 do
        local item = items.inslot(i)
        if item and item.name():find("flail") then
            weapon = item
        end
    end
    assert(weapon, "flail was not in the pack")
    local equipped = weapon.equip()
    debug.finish_delays()
    debug.new_turn()
    assert(equipped, "could not wield " .. weapon.name()
                     .. " " .. crawl.messages(6):gsub("\n", " | "))
    assert(debug.wield():find("flail"),
           "flail was not wielded: " .. debug.wield())
end

debug.clua([[
_prompt_text = nil
function c_answer_prompt(prompt)
    _prompt_text = tostring(prompt)
    return _allow_prompt
end
]])

local function answer_prompts(yes)
    debug.clua("_prompt_text = nil")
    debug.clua(yes and "_allow_prompt = true" or "_allow_prompt = false")
end

local function last_prompt()
    return debug.clua("return _prompt_text or ''") or ""
end

local function attack(x, y, answer)
    debug.new_turn()
    debug.update_cell(x, y)
    crawl.clear_messages(true)
    crawl.mpr("CASEMARK")
    answer_prompts(answer == true)
    local monster = dgn.mons_at(x, y)
    local before = monster.hp
    local px, py = you.pos()
    debug.melee_attack(x, y)
    local nx, ny = you.pos()
    local still_there = dgn.mons_at(x, y)
    return {
        before = before,
        after = still_there and still_there.hp or -1,
        moved = nx ~= px or ny ~= py,
        over = you.turn_is_over(),
        msgs = crawl.messages(20):match("CASEMARK(.*)") or crawl.messages(20),
        prompt = last_prompt(),
    }
end

local function did_attack(result)
    return result.over or result.after ~= result.before
end

local function prompted_to_follow(result)
    return result.prompt:find("follow")
        or result.prompt:find("cloud")
        or result.prompt:find("harm you")
        or result.prompt:find("barbs")
end

-- Cloud on the enemy and room to stumble. Refusing the prompt cancels.
reset_floor()
wield("flail ego:concussion")
dgn.create_monster(21, 20, "goblin")
dgn.place_cloud(21, 20, "flame", 10, "other", 0, 0)
local refused = attack(21, 20, false)
assert(prompted_to_follow(refused),
       "expected a follow prompt, got: '" .. refused.prompt .. "'")
assert(not refused.moved, "refusing the prompt moved the player")
assert(not refused.over, "refusing the prompt ended the turn")
assert(refused.after == refused.before,
       "refusing the prompt damaged the goblin")

-- Accepting the same prompt lets the attack happen.
reset_floor()
wield("flail ego:concussion")
dgn.create_monster(21, 20, "goblin")
dgn.place_cloud(21, 20, "flame", 10, "other", 0, 0)
local accepted = attack(21, 20, true)
assert(prompted_to_follow(accepted),
       "expected a follow prompt when accepting, got: '"
       .. accepted.prompt .. "'")
assert(did_attack(accepted),
       "accepting the prompt did not attack: "
       .. accepted.msgs:gsub("\n", " | "))

-- A plain flail in the same place attacks without a follow prompt.
reset_floor()
wield("flail")
dgn.create_monster(21, 20, "goblin")
dgn.place_cloud(21, 20, "flame", 10, "other", 0, 0)
local plain = attack(21, 20, false)
assert(plain.prompt == "", "plain flail prompted: " .. plain.prompt)
assert(did_attack(plain),
       "plain flail did not attack: " .. plain.msgs:gsub("\n", " | "))

-- Concussion, but the enemy has nowhere to stumble. No follow prompt.
reset_floor()
wield("flail ego:concussion")
dgn.create_monster(21, 20, "goblin")
dgn.create_monster(22, 20, "plant")
dgn.place_cloud(21, 20, "flame", 10, "other", 0, 0)
local blocked = attack(21, 20, false)
assert(blocked.prompt == "",
       "blocked knockback prompted: " .. blocked.prompt)
assert(did_attack(blocked),
       "blocked knockback did not attack: "
       .. blocked.msgs:gsub("\n", " | "))

-- Concussion onto a safe square. No prompt.
reset_floor()
wield("flail ego:concussion")
dgn.create_monster(21, 20, "goblin")
local safe = attack(21, 20, false)
assert(safe.prompt == "", "safe square prompted: " .. safe.prompt)
assert(did_attack(safe),
       "safe concussion did not attack: " .. safe.msgs:gsub("\n", " | "))

-- Barbs make the follow harmful, so the attack prompts first.
reset_floor()
wield("flail ego:concussion")
dgn.create_monster(21, 20, "goblin")
debug.barb()
local barbed = attack(21, 20, false)
assert(prompted_to_follow(barbed),
       "expected a barb follow prompt, got: '" .. barbed.prompt .. "'")
assert(not barbed.moved, "refusing the barb prompt moved the player")
assert(not did_attack(barbed),
       "refusing the barb prompt damaged the goblin")

-- Deep water is not a square the player can follow onto, so the attack
-- goes ahead without a movement prompt.
reset_floor()
wield("flail ego:concussion")
dgn.grid(21, 20, "deep_water")
dgn.grid(22, 20, "deep_water")
dgn.create_monster(21, 20, "electric eel")
local water = attack(21, 20, false)
assert(water.prompt == "",
       "deep water prompted: " .. water.prompt
       .. " " .. water.msgs:gsub("\n", " | "))
assert(did_attack(water),
       "deep water concussion did not attack: "
       .. water.msgs:gsub("\n", " | "))
assert(not water.moved, "the player followed onto deep water")

-- Dual wield randomizes swing order. An off-hand concussion weapon still
-- has to prompt before the follow.
reset_floor()
you.change_species("Coglin")
debug.new_turn()
clear_pack()
pickup_and_equip("flail")
pickup_and_equip("flail ego:concussion")
local plain_weapon, concussion_weapon
for i = 0, 51 do
    local item = items.inslot(i)
    if item and item.ego() == "concussion" then
        concussion_weapon = item
    elseif item and item.name():find("flail") then
        plain_weapon = item
    end
end
assert(plain_weapon and concussion_weapon, "coglin flails were not in the pack")
assert(plain_weapon.equip(), "could not wield plain flail "
                             .. crawl.messages(6):gsub("\n", " | "))
debug.finish_delays()
debug.new_turn()
assert(concussion_weapon.equip(), "could not wield concussion flail "
                                  .. crawl.messages(6):gsub("\n", " | "))
debug.finish_delays()
debug.new_turn()
local wielded = debug.wield()
assert(wielded:find("concussion") and wielded:find(" / "),
       "coglin did not dual wield: " .. wielded)
for i = 1, 12 do
    dgn.reset_level()
    dgn.fill_grd_area(1, 1, dgn.GXM - 2, dgn.GYM - 2, "floor")
    you.moveto(origin.x, origin.y)
    debug.new_turn()
    dgn.create_monster(21, 20, "goblin")
    dgn.place_cloud(21, 20, "flame", 10, "other", 0, 0)
    local dual = attack(21, 20, false)
    assert(prompted_to_follow(dual),
           "off-hand concussion did not prompt on swing " .. i
           .. ", wield=" .. debug.wield()
           .. ", got: '" .. dual.prompt .. "'")
end

-- Xom's cleaving blessing can add concussion to a plain weapon.
reset_floor()
wield("flail")
debug.xom_concussion()
dgn.create_monster(21, 20, "goblin")
dgn.place_cloud(21, 20, "flame", 10, "other", 0, 0)
local blessed = attack(21, 20, false)
assert(prompted_to_follow(blessed),
       "Xom concussion did not prompt, got: '" .. blessed.prompt .. "'")
assert(not did_attack(blessed),
       "refusing the Xom concussion prompt damaged the goblin")
