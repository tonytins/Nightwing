print("The relief fund is open.")

function on_disaster(name)
  if town.funds() < 1000 then
    town.set_funds(50000)
    print("A grant, for the " .. name .. ".")
  end
end
