let town = Town()

for _ in 1...12 {
    let disaster = town.runMonth()
    print("Month \(town.month): $\(town.funds)")
    if let disaster {
        print("\(disaster)!")
    }
}
