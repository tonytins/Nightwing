memory = memory or { grants = 0 }

print("The relief fund is open. Grants so far: " .. memory.grants)

local function ask_for(amount)
  local given, reason = pcall(town.set_funds, amount)
  if not given then
    print("No grant of $" .. amount .. ": " .. reason)
  end
  return given
end

function on_disaster(name)
  if town.funds() < 1000 and (ask_for(50000) or ask_for(5000)) then
    memory.grants = memory.grants + 1
    print("A grant, for the " .. name .. ".")
  end
end
