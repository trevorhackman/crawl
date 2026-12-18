-- A concussive follow steps onto the enemy's square, so it uses the normal
-- movement prompt. The prompt is skipped when that step cannot happen.

local origin = dgn.point(20, 20)

local function reset_floor()
    you.change_species("Human")
    dgn.reset_level()
    dgn.fill_grd_area(1, 1, dgn.GXM - 2, dgn.GYM - 2, "floor")
    you.moveto(origin.x, origin.y)
    debug.new_turn()
end

local function wield(spec)
    local placed = test.place_items_at(origin, spec)
    assert(#placed == 1, "could not create " .. spec)
    assert(items.pickup(placed[1]), "could not pick up " .. spec)
    debug.new_turn()
    local weapon
    for i = 0, 51 do
        local item = items.inslot(i)
        if item and item.name():find("flail") then
            weapon = item
        end
    end
    assert(weapon, "flail was not in the pack")
    local equipped = weapon.equip()
    assert(equipped, "could not wield " .. weapon.name()
                     .. " " .. crawl.messages(6):gsub("\n", " | "))
    debug.new_turn()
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
