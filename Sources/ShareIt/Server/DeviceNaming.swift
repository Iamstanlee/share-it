import Foundation

/// Gives each phone a friendly pseudonym ("Swift Otter") instead of its real name. The phone sends a random
/// device ID it keeps (web page: localStorage; Android app: preferences); the same ID always maps to the same
/// name, across Mac restarts. Phones that send no ID are named from their IP address.
enum DeviceNaming {
    static let adjectives = [
        "Swift", "Brave", "Calm", "Clever", "Cosmic", "Lucky", "Mellow", "Nimble",
        "Quiet", "Sunny", "Bold", "Breezy", "Cheery", "Daring", "Gentle", "Jolly",
        "Witty", "Zesty", "Frosty", "Golden", "Misty", "Rapid", "Snappy", "Plucky",
    ]
    static let animals = [
        "Otter", "Falcon", "Panda", "Fox", "Koala", "Lynx", "Heron", "Dolphin",
        "Badger", "Owl", "Tiger", "Penguin", "Gecko", "Bison", "Raven", "Hare",
        "Moose", "Puffin", "Seal", "Wolf", "Yak", "Llama", "Orca", "Robin",
    ]

    /// Accepts a short opaque ID (letters, digits, dashes); anything else is ignored.
    static func cleanID(_ raw: String?) -> String? {
        guard let raw, (8...64).contains(raw.count),
              raw.allSatisfy({ $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "-") }) else { return nil }
        return raw
    }

    /// Stable pseudonym for a key. Uses FNV-1a rather than `hashValue`, which changes on every launch.
    static func pseudonym(for key: String) -> String {
        var hash: UInt64 = 0xcbf2_9ce4_8422_2325
        for byte in key.utf8 { hash = (hash ^ UInt64(byte)) &* 0x0000_0100_0000_01b3 }
        let adjective = adjectives[Int(hash % UInt64(adjectives.count))]
        let animal = animals[Int((hash / UInt64(adjectives.count)) % UInt64(animals.count))]
        return "\(adjective) \(animal)"
    }
}
