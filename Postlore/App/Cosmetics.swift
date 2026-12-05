import Foundation

public protocol CosmeticUnlockProviding: Sendable {
    var lifetimeFuel: Int { get }
}

public enum CosmeticCategory: String, Codable, CaseIterable, Sendable {
    case avatar, frame, badge, eyes, mouth, clothing, accessory
}

public struct CosmeticItem: Identifiable, Hashable, Codable, Sendable {
    public var id: String
    public var name: String
    public var category: CosmeticCategory
    public var cost: Int
    public var requiredFuel: Int?
    public init(id: String, name: String, category: CosmeticCategory, cost: Int, requiredFuel: Int? = nil) {
        self.id = id
        self.name = name
        self.category = category
        self.cost = cost
        self.requiredFuel = requiredFuel
    }
}

public struct EquippedLoadout: Codable, Hashable, Sendable {
    public var avatarID: String?
    public var frameID: String?
    public var badgeID: String?
    public var eyesID: String?
    public var mouthID: String?
    public var clothingID: String?
    public var accessoryID: String?

    public init(avatarID: String? = nil, frameID: String? = nil, badgeID: String? = nil, eyesID: String? = nil, mouthID: String? = nil, clothingID: String? = nil, accessoryID: String? = nil) {
        self.avatarID = avatarID
        self.frameID = frameID
        self.badgeID = badgeID
        self.eyesID = eyesID
        self.mouthID = mouthID
        self.clothingID = clothingID
        self.accessoryID = accessoryID
    }
}

public struct CosmeticInventory: Codable, Hashable, Sendable {
    public var ownedIds: Set<String>
    public var equipped: EquippedLoadout

    public init(ownedIds: [String] = [], equipped: EquippedLoadout = EquippedLoadout()) {
        self.ownedIds = Set(ownedIds)
        self.equipped = equipped
    }

    public func isOwned(_ id: String) -> Bool { ownedIds.contains(id) }
    public func isOwned(_ item: CosmeticItem) -> Bool { ownedIds.contains(item.id) }

    public mutating func own(_ id: String) { ownedIds.insert(id) }

    public mutating func equip(_ item: CosmeticItem) {
        switch item.category {
        case .avatar: equipped.avatarID = item.id
        case .frame: equipped.frameID = item.id
        case .badge: equipped.badgeID = item.id
        case .eyes: equipped.eyesID = item.id
        case .mouth: equipped.mouthID = item.id
        case .clothing: equipped.clothingID = item.id
        case .accessory: equipped.accessoryID = item.id
        }
    }

    public mutating func unequip(category: CosmeticCategory, id: String? = nil) {
        switch category {
        case .avatar:
            if id == nil || equipped.avatarID == id { equipped.avatarID = nil }
        case .frame:
            if id == nil || equipped.frameID == id { equipped.frameID = nil }
        case .badge:
            if id == nil || equipped.badgeID == id { equipped.badgeID = nil }
        case .eyes:
            if id == nil || equipped.eyesID == id { equipped.eyesID = nil }
        case .mouth:
            if id == nil || equipped.mouthID == id { equipped.mouthID = nil }
        case .clothing:
            if id == nil || equipped.clothingID == id { equipped.clothingID = nil }
        case .accessory:
            if id == nil || equipped.accessoryID == id { equipped.accessoryID = nil }
        }
    }

    public func isUnlocked(_ item: CosmeticItem, with service: any CosmeticUnlockProviding) -> Bool {
        if ownedIds.contains(item.id) { return true }
        let threshold = item.requiredFuel ?? 0
        return service.lifetimeFuel >= threshold
    }
}

public enum CosmeticCatalog {
    public static func defaultCatalog() -> [CosmeticItem] {
        return [
            CosmeticItem(id: "starter-avatar", name: "Starter Avatar", category: .avatar, cost: 0),
            CosmeticItem(id: "starter-frame", name: "Starter Frame", category: .frame, cost: 0),
            CosmeticItem(id: "starter-badge", name: "Starter Badge", category: .badge, cost: 0),
            CosmeticItem(id: "eyes-happy", name: "Happy Eyes", category: .eyes, cost: 0),
            CosmeticItem(id: "eyes-heart", name: "Heart Eyes", category: .eyes, cost: 0, requiredFuel: 150),
            CosmeticItem(id: "eyes-star", name: "Star Eyes", category: .eyes, cost: 0, requiredFuel: 100),
            CosmeticItem(id: "mouth-smile", name: "Smile", category: .mouth, cost: 0),
            CosmeticItem(id: "mouth-smirk", name: "Smirk", category: .mouth, cost: 0),
            CosmeticItem(id: "mouth-laugh", name: "Laugh", category: .mouth, cost: 0, requiredFuel: 200),
            CosmeticItem(id: "clothing-tee", name: "Graphic Tee", category: .clothing, cost: 0, requiredFuel: 250),
            CosmeticItem(id: "clothing-hoodie", name: "Oversized Hoodie", category: .clothing, cost: 0, requiredFuel: 400),
            CosmeticItem(id: "clothing-varsity", name: "Varsity Jacket", category: .clothing, cost: 0, requiredFuel: 750),
            CosmeticItem(id: "clothing-spacesuit", name: "Cosmic Space Suit", category: .clothing, cost: 0, requiredFuel: 1000),
            CosmeticItem(id: "accessory-headphones-classic", name: "Classic Headphones", category: .accessory, cost: 0),
            CosmeticItem(id: "accessory-headphones-chrome", name: "Chrome Headphones", category: .accessory, cost: 0, requiredFuel: 650),
            CosmeticItem(id: "accessory-cap", name: "Crew Cap", category: .accessory, cost: 0, requiredFuel: 50),
            CosmeticItem(id: "accessory-sunglasses-y2k", name: "Y2K Sunglasses", category: .accessory, cost: 0, requiredFuel: 200),
            CosmeticItem(id: "accessory-starclip", name: "Star Clip", category: .accessory, cost: 0, requiredFuel: 100),
            CosmeticItem(id: "accessory-antenna", name: "Comet Antenna", category: .accessory, cost: 0, requiredFuel: 300),
            CosmeticItem(id: "accessory-helmet", name: "Space Helmet", category: .accessory, cost: 0, requiredFuel: 500),
            CosmeticItem(id: "skin-iridescent", name: "Iridescent Skin", category: .avatar, cost: 0, requiredFuel: 1500),

            // Additional Gear early/mid unlocks already present above; adding star clip at 25 if not present
            CosmeticItem(id: "accessory-starclip-early", name: "Star Clip", category: .accessory, cost: 0, requiredFuel: 25),

            // Clothes (include None as a clothing option with no required fuel)
            CosmeticItem(id: "clothing-none", name: "None", category: .clothing, cost: 0),
            CosmeticItem(id: "clothing-hoodie-alt", name: "Hoodie", category: .clothing, cost: 0, requiredFuel: 40),
            CosmeticItem(id: "clothing-tee-graphic", name: "Graphic Tee", category: .clothing, cost: 0, requiredFuel: 75),
            CosmeticItem(id: "clothing-varsity-alt", name: "Varsity Jacket", category: .clothing, cost: 0, requiredFuel: 175),
            CosmeticItem(id: "clothing-babytee", name: "Baby Tee", category: .clothing, cost: 0, requiredFuel: 325),
            CosmeticItem(id: "clothing-zipup", name: "Zip-up Jacket", category: .clothing, cost: 0, requiredFuel: 260),
            CosmeticItem(id: "clothing-spacesuit-alt", name: "Space Suit", category: .clothing, cost: 0, requiredFuel: 600),
            CosmeticItem(id: "clothing-puffer", name: "Puffer Vest", category: .clothing, cost: 0, requiredFuel: 400),
            CosmeticItem(id: "clothing-tennisdress", name: "Tennis Dress", category: .clothing, cost: 0, requiredFuel: 0),
            CosmeticItem(id: "clothing-oversized-sweater", name: "Oversized Sweater", category: .clothing, cost: 0, requiredFuel: 220),

            // Mouth
            CosmeticItem(id: "mouth-soft-smile", name: "Soft Smile", category: .mouth, cost: 0),
            CosmeticItem(id: "mouth-big-smile", name: "Big Smile", category: .mouth, cost: 0),
            CosmeticItem(id: "mouth-smirk-alt", name: "Smirk", category: .mouth, cost: 0, requiredFuel: 50),
            CosmeticItem(id: "mouth-open-happy", name: "Open Happy", category: .mouth, cost: 0, requiredFuel: 275),
            CosmeticItem(id: "mouth-surprised", name: "Surprised", category: .mouth, cost: 0, requiredFuel: 500),
            CosmeticItem(id: "mouth-pout", name: "Pout", category: .mouth, cost: 0, requiredFuel: 180),
            CosmeticItem(id: "mouth-wavy-worried", name: "Wavy Worried", category: .mouth, cost: 0),
            CosmeticItem(id: "mouth-laughing-alt", name: "Laughing", category: .mouth, cost: 0, requiredFuel: 200),

            // Eyes
            CosmeticItem(id: "eyes-sleepy", name: "Sleepy Eyes", category: .eyes, cost: 0),
            CosmeticItem(id: "eyes-happy-alt", name: "Happy Eyes", category: .eyes, cost: 0),
            CosmeticItem(id: "eyes-sparkly", name: "Sparkly Eyes", category: .eyes, cost: 0, requiredFuel: 90),
            CosmeticItem(id: "eyes-star-alt", name: "Star Eyes", category: .eyes, cost: 0, requiredFuel: 300),
            CosmeticItem(id: "eyes-heart-alt", name: "Heart Eyes", category: .eyes, cost: 0, requiredFuel: 200),
            CosmeticItem(id: "eyes-sideeye", name: "Side-eye", category: .eyes, cost: 0, requiredFuel: 60),
            CosmeticItem(id: "eyes-confident", name: "Confident Eyes", category: .eyes, cost: 0, requiredFuel: 350),
            CosmeticItem(id: "eyes-closed-smile", name: "Closed Smiling Eyes", category: .eyes, cost: 0),
            CosmeticItem(id: "eyes-sad", name: "Sad Eyes", category: .eyes, cost: 0),
            CosmeticItem(id: "eyes-angry", name: "Angry Eyes", category: .eyes, cost: 0, requiredFuel: 450)
        ]
    }

    public static var `default`: CosmeticCatalog.Type { Self.self }

    public static func starterItems() -> [CosmeticItem] {
        defaultCatalog().filter { $0.cost == 0 && ($0.requiredFuel ?? 0) == 0 }
    }
}

public struct CosmeticPurchaseService: Codable, Sendable {
    public var spendableFuel: Int
    public var lifetimeFuel: Int

    public init(spendableFuel: Int, lifetimeFuel: Int) {
        self.spendableFuel = spendableFuel
        self.lifetimeFuel = lifetimeFuel
    }

    public func canAfford(_ item: CosmeticItem) -> Bool { spendableFuel >= item.cost }

    public mutating func purchase(item: CosmeticItem, inventory: inout CosmeticInventory) -> Bool {
        guard !inventory.isOwned(item.id), canAfford(item) else { return false }
        spendableFuel -= item.cost
        lifetimeFuel += item.cost
        inventory.own(item.id)
        return true
    }
}


// The current journey's earned Fuel is the sole wardrobe threshold.
// Do not use the legacy globally seeded wallet or inventory as entitlement.
enum AvatarWardrobe {
    // MARK: Clothing IDs

    static func clothingIDFor(_ clothing: AvatarClothing) -> String {
        switch clothing {
        case .none:
            return "clothing-none"

        case .hoodie:
            return "clothing-hoodie-alt"

        case .graphicTee:
            return "clothing-tee-graphic"

        case .varsityJacket:
            return "clothing-varsity-alt"

        case .babyTee:
            return "clothing-babytee"

        case .zipUp:
            return "clothing-zipup"

        case .spaceSuit:
            return "clothing-spacesuit-alt"

        case .pufferVest:
            return "clothing-puffer"

        case .tennisDress:
            return "clothing-tennisdress"

        case .oversizedSweater:
            return "clothing-oversized-sweater"
        }
    }

    // MARK: Mouth IDs

    static func mouthIDFor(_ mouth: AvatarMouthStyle) -> String {
        switch mouth {
        case .softSmile:
            return "mouth-soft-smile"

        case .bigSmile:
            return "mouth-big-smile"

        case .smirk:
            return "mouth-smirk-alt"

        case .openHappy:
            return "mouth-open-happy"

        case .surprised:
            return "mouth-surprised"

        case .pout:
            return "mouth-pout"

        case .wavyWorried:
            return "mouth-wavy-worried"

        case .laughing:
            return "mouth-laughing-alt"
        }
    }

    // MARK: Eye IDs

    static func eyesIDFor(_ eyes: AvatarEyeStyle) -> String {
        switch eyes {
        case .sleepy:
            return "eyes-sleepy"

        case .happy:
            return "eyes-happy-alt"

        case .sparkly:
            return "eyes-sparkly"

        case .star:
            return "eyes-star-alt"

        case .heart:
            return "eyes-heart-alt"

        case .sideEye:
            return "eyes-sideeye"

        case .confident:
            return "eyes-confident"

        case .closedSmiling:
            return "eyes-closed-smile"

        case .sad:
            return "eyes-sad"

        case .angry:
            return "eyes-angry"
        }
    }

    static func item(_ id: String) -> CosmeticItem? {
        CosmeticCatalog.defaultCatalog().first { $0.id == id }
    }

    static func canUse(_ id: String, fuel: Int) -> Bool {
        guard let item = item(id) else { return false }
        return fuel >= (item.requiredFuel ?? 0)
    }

    static func validated(_ avatar: AvatarConfiguration, fuel: Int) -> AvatarConfiguration {
        var result = avatar
        if result.accessory.unlockFuel > fuel { result.accessory = .headphones }
        if !canUse(clothingIDFor(result.clothing), fuel: fuel) { result.clothing = .none }
        if let mouth = result.mouthStyle, !canUse(mouthIDFor(mouth), fuel: fuel) { result.mouthStyle = nil }
        if let eyes = result.eyeStyle, !canUse(eyesIDFor(eyes), fuel: fuel) { result.eyeStyle = nil }
        return result
    }
}

// MARK: - Unlock list (same gates the avatar editor and `validated` use)

struct WardrobeUnlock: Identifiable, Equatable {
    let id: String
    let name: String
    let kind: String
    let fuel: Int
}

extension AvatarWardrobe {
    /// Every item that needs Fuel, read from the gates the editor enforces.
    static func unlockables() -> [WardrobeUnlock] {
        var out: [WardrobeUnlock] = []
        for a in AvatarAccessory.allCases where a.unlockFuel > 0 {
            out.append(WardrobeUnlock(id: "acc-\(a.rawValue)", name: a.title, kind: "Gear", fuel: a.unlockFuel))
        }
        for c in AvatarClothing.allCases {
            if let need = item(clothingIDFor(c))?.requiredFuel, need > 0 {
                out.append(WardrobeUnlock(id: "cl-\(c.rawValue)", name: c.title, kind: "Outfit", fuel: need))
            }
        }
        for m in AvatarMouthStyle.allCases {
            if let need = item(mouthIDFor(m))?.requiredFuel, need > 0 {
                out.append(WardrobeUnlock(id: "mo-\(m.rawValue)", name: m.title, kind: "Mouth", fuel: need))
            }
        }
        for e in AvatarEyeStyle.allCases {
            if let need = item(eyesIDFor(e))?.requiredFuel, need > 0 {
                out.append(WardrobeUnlock(id: "ey-\(e.rawValue)", name: e.title, kind: "Eyes", fuel: need))
            }
        }
        return out.sorted { $0.fuel < $1.fuel }
    }
}
