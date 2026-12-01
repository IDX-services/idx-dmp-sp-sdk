import Foundation

func currentTimeMs() -> Int {
    return Int((Date().timeIntervalSince1970 * 1000).rounded())
}

func toMs(_ date: Date) -> Int {
    let ms = (date.timeIntervalSince1970 * 1000).rounded()
    if (ms.isNaN) {
        return 0
    }
    if (ms >= Double(Int.max)) {
        return Int.max
    }
    if (ms <= Double(Int.min)) {
        return Int.min
    }
    return Int(ms)
}

func shiftDate(unit: EDateTimeUnit, timestampMs: Int, value: Int) -> Int {
    let component: Calendar.Component
    var amount = value

    switch unit {
    case .HOURS:
        component = .hour
    case .DAYS:
        component = .day
    case .WEEKS:
        component = .day
        let (days, overflow) = value.multipliedReportingOverflow(by: 7)
        guard !overflow else {
            return timestampMs
        }
        amount = days
    case .MONTHS:
        component = .month
    }

    let date = Date(timeIntervalSince1970: Double(timestampMs) / 1000)
    guard let shifted = Calendar.current.date(byAdding: component, value: amount, to: date) else {
        return timestampMs
    }
    return toMs(shifted)
}

func matchDuration(behaviour: Behaviour, eventTimestamps: [Int], nowMs: Int) -> [Int] {
    switch behaviour.durationOperator {
    case .ALL:
        return eventTimestamps
    case .LAST:
        guard let unit = behaviour.durationUnit, let value = behaviour.durationValue else {
            return []
        }
        let windowStart = shiftDate(unit: unit, timestampMs: nowMs, value: -Int(clamping: value.magnitude))
        return eventTimestamps.filter { $0 > windowStart }
    case .AFTER:
        guard let minDate = behaviour.durationMinDate else {
            return []
        }
        let min = toMs(minDate as Date)
        return eventTimestamps.filter { $0 > min }
    case .BEFORE:
        guard let maxDate = behaviour.durationMaxDate else {
            return []
        }
        let max = toMs(maxDate as Date)
        return eventTimestamps.filter { $0 < max }
    case .BETWEEN:
        guard let minDate = behaviour.durationMinDate, let maxDate = behaviour.durationMaxDate else {
            return []
        }
        let min = toMs(minDate as Date)
        let max = toMs(maxDate as Date)
        return eventTimestamps.filter { $0 >= min && $0 <= max }
    default:
        return []
    }
}

func matchFrequency(behaviour: Behaviour, eventTimestamps: [Int]) -> Bool {
    if (behaviour.frequencyOperator == nil) {
        return false
    }

    switch behaviour.frequencyOperator {
    case .EXACTLY:
        return eventTimestamps.count == behaviour.frequencyValue
    case .BETWEEN:
        return behaviour.frequencyMin != nil
            && behaviour.frequencyMax != nil
            && eventTimestamps.count >= behaviour.frequencyMin!
            && eventTimestamps.count <= behaviour.frequencyMax!
    case .AT_MOST:
        return behaviour.frequencyMax != nil && eventTimestamps.count <= behaviour.frequencyMax!
    case .AT_LEAST:
        return behaviour.frequencyMin != nil && eventTimestamps.count >= behaviour.frequencyMin!
    case .NOT_DEFINED:
        return true
    default:
        return false
    }
}

func lastNeededTimestamp(_ timestamps: [Int], frequencyMin: Int?) -> Int {
    let newestFirst = timestamps.sorted(by: >)
    guard !newestFirst.isEmpty else {
        return 0
    }
    let needed = min(max(frequencyMin ?? 0, 1), newestFirst.count)
    return newestFirst[needed - 1]
}

func getExpiredTimestamp(
    current: Int,
    behaviour: Behaviour,
    behaviourOperator: EBehaviourOperator,
    matchedTimestamps: [Int],
    nowMs: Int
) -> Int {
    guard behaviour.durationOperator == .LAST else {
        return shiftDate(unit: .MONTHS, timestampMs: nowMs, value: 3)
    }

    let anchorTimestamp = lastNeededTimestamp(matchedTimestamps, frequencyMin: behaviour.frequencyMin)
    let newExpiredTimestamp = behaviour.durationUnit.map {
        shiftDate(unit: $0, timestampMs: anchorTimestamp, value: Int(clamping: (behaviour.durationValue ?? 0).magnitude))
    } ?? anchorTimestamp

    return current > 0 && behaviourOperator == .AND
        ? min(current, newExpiredTimestamp)
        : max(current, newExpiredTimestamp)
}

struct PersistentMatch: Equatable {
    let code: String
    let revision: Int?
    let expiredTimestamp: Int
}

struct MatchResult {
    let persistent: [PersistentMatch]
    let oneTime: [String]

    var persistentCodes: [String] { persistent.map { $0.code } }
    var allCodes: [String] { uniqueIds(persistentCodes + oneTime) }
}

func matchDefinitions(events: [Event], definitions: [Definition], nowMs: Int = currentTimeMs()) -> MatchResult {
    var persistent: [String: PersistentMatch] = [:]
    var persistentOrder: [String] = []
    var oneTime: [String] = []

    definitions.forEach { definition in
        let eventsByDefinition = events.filter { event in
            return event.defId == definition.defId
        }

        if (eventsByDefinition.count < 1) {
            return
        }

        if (definition.type == EDefinitionType.CURRENT_PAGE) {
            oneTime.append(definition.code)
            return
        }

        if (definition.behaviourOperators.count < definition.behaviours.count - 1) {
            // TODO send fail message to BE
            return
        }

        var isMatch = true
        var expiredTimestamp = 0

        definition.behaviours.sorted(by: { $0.ordinalNum < $1.ordinalNum }).enumerated().forEach({ (index, behaviour) in
            let behaviourOperator = index > 0 && definition.behaviourOperators.count > 0
                ? definition.behaviourOperators[index - 1]
                : EBehaviourOperator.AND

            if (isMatch && behaviourOperator == EBehaviourOperator.OR) {
                return
            }

            if (!isMatch && behaviourOperator == EBehaviourOperator.AND) {
                return
            }

            var eventBehaviourTimestamps: [Int] = []
            eventsByDefinition.forEach({ event in
                if (event.behaviourCode == behaviour.code) {
                    eventBehaviourTimestamps.append(contentsOf: timestampValues(event.timestamps))
                }
            })

            let matchedTimestamps: [Int] =
                matchDuration(behaviour: behaviour, eventTimestamps: eventBehaviourTimestamps, nowMs: nowMs)

            let frequencyIsMatched = matchFrequency(behaviour: behaviour, eventTimestamps: matchedTimestamps)

            isMatch = frequencyIsMatched && matchedTimestamps.count > 0

            if (isMatch) {
                expiredTimestamp = getExpiredTimestamp(
                    current: expiredTimestamp,
                    behaviour: behaviour,
                    behaviourOperator: behaviourOperator,
                    matchedTimestamps: matchedTimestamps,
                    nowMs: nowMs
                )
            }
        })

        if (!isMatch) {
            return
        }

        if let previous = persistent[definition.code], previous.expiredTimestamp >= expiredTimestamp {
            return
        }
        if (persistent[definition.code] == nil) {
            persistentOrder.append(definition.code)
        }
        persistent[definition.code] = PersistentMatch(
            code: definition.code,
            revision: knownRevision(storedRevision: definition.revision),
            expiredTimestamp: expiredTimestamp
        )
    }

    return MatchResult(
        persistent: persistentOrder.compactMap { persistent[$0] },
        oneTime: uniqueIds(oneTime)
    )
}

func knownRevision(storedRevision: Int16) -> Int? {
    let isMissing = storedRevision <= 0
    let isClampedByStorage = storedRevision == Int16.max
    return isMissing || isClampedByStorage ? nil : Int(storedRevision)
}

func uniqueIds(_ ids: [String]) -> [String] {
    var seen = Set<String>()
    return ids.filter { seen.insert($0).inserted }
}

private func isDefinitionDebugEnabled(id: String, definitions: [Definition]) -> Bool {
    return definitions
        .filter { $0.code == id }
        .sorted(by: { $0.revision > $1.revision })
        .first?.debugEnabled ?? false
}

func getEnterAndExitDefinitionIds(
    oldDefinitionIds: [String],
    newDefinitionIds: [String],
    serverDefinitionIds: [String] = [],
    definitions: [Definition]) -> EnterAndExitDefinitionIds
{
    let enterIds = newDefinitionIds.filter { id in
        return !oldDefinitionIds.contains(id) && isDefinitionDebugEnabled(id: id, definitions: definitions)
    }

    let exitIds = oldDefinitionIds.filter { id in
        return !newDefinitionIds.contains(id)
            && !serverDefinitionIds.contains(id)
            && isDefinitionDebugEnabled(id: id, definitions: definitions)
    }

    return EnterAndExitDefinitionIds(enterIds: uniqueIds(enterIds), exitIds: uniqueIds(exitIds))
}
