// A script that answers what happens, for Getting Started.

// snippet.whole
import Nightwing

var funds = 600

let lua = try Lua()
lua.onPrint = { print($0) }
try lua.register("town.funds") { funds }
try lua.register("town.set_funds") { (amount: Int) in funds = amount }

try lua.run("""
    function on_disaster(name)
      if town.funds() < 1000 then
        town.set_funds(5000)
        print("A grant, for the " .. name .. ".")
      end
    end
    """, name: "relief-fund")

try lua.call("on_disaster", "Fire")
print(funds)
// snippet.end
