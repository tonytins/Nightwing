/// A town that runs by itself, a month at a time.
final class Town {
    private(set) var month = 0
    private(set) var funds = 2_000

    /// Runs a month, and returns the disaster that struck in it, if one did.
    func runMonth() -> String? {
        month += 1
        funds -= 100
        guard month.isMultiple(of: 5) else { return nil }
        funds -= 900
        return month == 10 ? "Flood" : "Fire"
    }

    func setFunds(_ amount: Int) throws {
        guard (0...10_000).contains(amount) else { throw FundsOutOfRange() }
        funds = amount
    }
}

struct FundsOutOfRange: Error, CustomStringConvertible {
    let description = "funds go from 0 to 10000"
}
