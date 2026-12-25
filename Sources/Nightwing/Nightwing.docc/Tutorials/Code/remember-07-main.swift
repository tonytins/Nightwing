import Foundation

let town = Town()

// Going on without them would save over them.
guard var memories = try? Memories() else {
    print("memories.json can't be read. Fix it, or delete it to start again.")
    exit(1)
}

var mods: [Mod] = []
for name in ["gossip", "relief-fund"] {
    do {
        let file = URL(filePath: "Mods/\(name).lua")
        mods.append(try Mod(contentsOf: file, town: town, memory: memories.byMod[name] ?? .nil))
    } catch {
        print("\(name) didn't start: \(error)")
    }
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
                print("\(mod.name) went wrong, and was put away: \(error)")
                mods.removeAll { $0 === mod }
            }
        }
    }
}

do {
    for mod in mods {
        memories.byMod[mod.name] = try mod.memory()
    }
    try memories.save()
} catch {
    print("The mods' memories weren't saved: \(error)")
}
