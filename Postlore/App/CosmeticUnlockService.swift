import Foundation

/// Tracks Fuel balances and unlocks purchases of cosmetic items.
struct CosmeticUnlockService: Codable {
    /// Fuel currently available to spend.
    var spendableFuel: Int
    /// Total Fuel earned over app lifetime (for gating/achievements).
    var lifetimeFuel: Int

    init(spendableFuel: Int, lifetimeFuel: Int) {
        self.spendableFuel = spendableFuel
        self.lifetimeFuel = lifetimeFuel
    }

    /// Returns true if the user has enough spendable Fuel to buy the item.
    func canAfford(_ item: CosmeticItem) -> Bool {
        return spendableFuel >= item.cost
    }

    /// Attempts to purchase an item, updating both this service and the provided inventory.
    /// - Returns: true if the purchase succeeded and inventory was updated.
    @discardableResult
    mutating func purchase(item: CosmeticItem, inventory: inout CosmeticInventory) -> Bool {
        // Already owned: nothing to do.
        if inventory.isOwned(item.id) { return true }
        // Check affordability.
        guard canAfford(item) else { return false }
        // Deduct and grant ownership.
        spendableFuel -= item.cost
        // Lifetime fuel represents total earned; don't decrease it on spend.
        inventory.own(item.id)
        return true
    }

    /// Adds newly earned Fuel to balances.
    mutating func award(fuel amount: Int) {
        guard amount > 0 else { return }
        spendableFuel += amount
        lifetimeFuel += amount
    }
}
