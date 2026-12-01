import Foundation

struct OutsideAudience: Codable, Equatable {
    let audienceCode: String
    let revision: Int?
    let expireTs: Int
}

struct UserAudiencesResponse: Decodable {
    let audiences: [OutsideAudience]
}

struct UserAudiencesRequest: Encodable {
    let audiences: [OutsideAudience]
}

func activeOutsideAudiences(_ audiences: [OutsideAudience], nowMs: Int) -> [OutsideAudience] {
    return audiences.filter { $0.expireTs > nowMs }
}

func mergeOutsideAudiences(
    current: [OutsideAudience],
    persistentMatches: [PersistentMatch]
) -> (audiences: [OutsideAudience], hasChanges: Bool) {
    let currentCodes = Set(current.map { $0.audienceCode })
    var addedCodes = Set<String>()
    let added: [OutsideAudience] = persistentMatches.compactMap { match in
        guard !currentCodes.contains(match.code), addedCodes.insert(match.code).inserted else {
            return nil
        }
        return OutsideAudience(audienceCode: match.code, revision: match.revision, expireTs: match.expiredTimestamp)
    }

    return (current + added, !added.isEmpty)
}

final class OutsideAudienceStore {
    private static let key = "outsideAudiences"
    private let storage: UserDefaults

    init(storage: UserDefaults) {
        self.storage = storage
    }

    func load(nowMs: Int = currentTimeMs()) -> [OutsideAudience] {
        guard let data = storage.data(forKey: OutsideAudienceStore.key),
              let audiences = try? JSONDecoder().decode([OutsideAudience].self, from: data) else {
            return []
        }
        return activeOutsideAudiences(audiences, nowMs: nowMs)
    }

    func save(_ audiences: [OutsideAudience]) {
        guard let data = try? JSONEncoder().encode(audiences) else {
            return
        }
        storage.set(data, forKey: OutsideAudienceStore.key)
    }

    func clear() {
        storage.removeObject(forKey: OutsideAudienceStore.key)
    }
}
