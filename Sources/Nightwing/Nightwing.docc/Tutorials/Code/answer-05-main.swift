import Foundation

let town = Town()

var mods: [Mod] = []
do {
    mods.append(try Mod(contentsOf: URL(filePath: "Mods/relief-fund.lua"), town: town))
} catch {
    print("The relief fund didn't start: \(error)")
}

for _ in 1...12 {
    let disaster = town.runMonth()
    print("Month \(town.month): $\(town.funds)")
    if let disaster {
        print("\(disaster)!")
        for mod in mods {
            do {
                try mod.disasterStruck(disaster)
            } catch {
                print("\(mod.name) went wrong: \(error)")
            }
        }
    }
}
