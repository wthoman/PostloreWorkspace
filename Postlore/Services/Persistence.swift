import Foundation

/// On-device JSON storage. Demo and personal data live in separate files so switching
/// modes can never overwrite the creator's own entries. Nothing leaves the device.
struct JSONStore {
    enum StoreError: LocalizedError {
        case unreadable(String, Error)
        case unwritable(String, Error)

        var errorDescription: String? {
            switch self {
            case .unreadable(let name, let err): "Couldn't read \(name): \(err.localizedDescription)"
            case .unwritable(let name, let err): "Couldn't save \(name): \(err.localizedDescription)"
            }
        }
    }

    let directory: URL

    static func appSupport() throws -> JSONStore {
        let base = try FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
        let dir = base.appendingPathComponent("Postlore", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return JSONStore(directory: dir)
    }

    private var encoder: JSONEncoder {
        let e = JSONEncoder()
        e.dateEncodingStrategy = .iso8601
        e.outputFormatting = [.sortedKeys]
        return e
    }

    private var decoder: JSONDecoder {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .iso8601
        return d
    }

    func load<T: Decodable>(_ type: T.Type, name: String) throws -> T? {
        let url = directory.appendingPathComponent(name)
        guard FileManager.default.fileExists(atPath: url.path) else { return nil }
        do {
            let data = try Data(contentsOf: url)
            return try decoder.decode(T.self, from: data)
        } catch {
            throw StoreError.unreadable(name, error)
        }
    }

    func save<T: Encodable>(_ value: T, name: String) throws {
        let url = directory.appendingPathComponent(name)
        do {
            let data = try encoder.encode(value)
            try data.write(to: url, options: [.atomic, .completeFileProtection])
        } catch {
            throw StoreError.unwritable(name, error)
        }
    }

    func delete(name: String) throws {
        let url = directory.appendingPathComponent(name)
        guard FileManager.default.fileExists(atPath: url.path) else { return }
        do { try FileManager.default.removeItem(at: url) } catch { throw StoreError.unwritable(name, error) }
    }
}
