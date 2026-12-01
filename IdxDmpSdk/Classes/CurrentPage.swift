import Foundation

enum PageValue {
    case text(String)
    case list([String])

    init(_ value: Any?) {
        switch value {
        case let list as [String]:
            self = .list(list)
        case let text as String:
            self = .text(text)
        default:
            self = .text("")
        }
    }

    var isList: Bool {
        if case .list = self { return true }
        return false
    }

    func equalsAny(_ values: [String]) -> Bool {
        guard case .text(let text) = self else { return false }
        return values.contains(text)
    }

    func listContainsAny(_ values: [String]) -> Bool {
        guard case .list(let items) = self else { return false }
        let lowercased = Set(items.map { $0.lowercased() })
        return values.contains { lowercased.contains($0.lowercased()) }
    }

    func containsAny(_ values: [String]) -> Bool {
        switch self {
        case .text(let text):
            return values.contains { text.contains($0) }
        case .list(let items):
            return values.contains { items.contains($0) }
        }
    }
}

public final class CurrentPage {
    let currentPageEventsConfig: CurrentPageEventConfigResponse
    let monitoring: Monitoring
    
    let CURRENT_PAGE_ALLOWED_FIELDS: [String: AnyKeyPath] = [
        "properties.url": \EventRequestStruct.properties.url,
        "properties.tags": \EventRequestStruct.properties.tags,
        "properties.title": \EventRequestStruct.properties.title,
        "properties.author": \EventRequestStruct.properties.author,
        "properties.domain": \EventRequestStruct.properties.domain,
        "properties.category": \EventRequestStruct.properties.category,
        "properties.description": \EventRequestStruct.properties.description,
        "geoGps": \EventRequestStruct.geoGps,
    ]

    init(currentPageEventsConfig: CurrentPageEventConfigResponse, monitoring: Monitoring) {
        self.currentPageEventsConfig = currentPageEventsConfig
        self.monitoring = monitoring
    }
    
    private func isPointInArea(_ userGeoData: GeoGpsData?, _ polygon: [[Double]]) -> Bool {
        guard let userGeoData = userGeoData,
              polygon.count >= 2,
              polygon[0].count == 2,
              polygon[1].count == 2,
              polygon[0][0] != 0,
              polygon[0][1] != 0,
              polygon[1][0] != 0,
              polygon[1][1] != 0 else {
            return false
        }

        let latitude = userGeoData.latitude
        let longitude = userGeoData.longitude
        var inside = false
        var j = polygon.count - 1

        for i in 0..<polygon.count {
            let lat1 = polygon[i][0]
            let lon1 = polygon[i][1]
            let lat2 = polygon[j][0]
            let lon2 = polygon[j][1]

            let intersect = (lon1 > longitude) != (lon2 > longitude) &&
                          latitude < ((lat2 - lat1) * (longitude - lon1)) / (lon2 - lon1) + lat1

            if intersect {
                inside = !inside
            }
            j = i
        }

        return inside
    }

    private func isPointInRadius(_ userGeoData: GeoGpsData?, _ geoRadius: GeoRadius) -> Bool {
        do {
            guard let userGeoData = userGeoData,
                  geoRadius.latitude != 0,
                  geoRadius.longitude  != 0,
                  geoRadius.radius != 0 else {
                return false
            }

            let metersPerDegLat = 111320.0
            let metersPerDegLon = metersPerDegLat * cos(userGeoData.latitude * .pi / 180)

            let dLatMeters = (geoRadius.latitude - userGeoData.latitude) * metersPerDegLat
            let dLonMeters = (geoRadius.longitude - userGeoData.longitude) * metersPerDegLon

            let distance = sqrt(dLatMeters * dLatMeters + dLonMeters * dLonMeters)

            return distance <= Double(geoRadius.radius)
        } catch {
            return false
        }
    }
    
    private func matchingCondition(
        _ pageData: EventRequestStruct,
        _ condition: CurrentPageEventBehaviourCondition
    ) -> Bool {
        guard let path = condition.field?.path, let keyPath = CURRENT_PAGE_ALLOWED_FIELDS[path] else {
            return false
        }

        let pageValue = PageValue(pageData[keyPath: keyPath])

        switch condition.operator {
        case .EQUALS:
            return pageValue.equalsAny(condition.values)
        case .NOT_EQUALS:
            return !pageValue.equalsAny(condition.values)
        case .LIST_CONTAINS:
            return pageValue.listContainsAny(condition.values)
        case .LIST_NOT_CONTAINS:
            return pageValue.isList && !pageValue.listContainsAny(condition.values)
        case .CONTAINS:
            return pageValue.containsAny(condition.values)
        case .NOT_CONTAINS:
            return !pageValue.containsAny(condition.values)
        case .IN_GEO_AREA:
            guard condition.values.count >= 4 else {
                return false
            }
            return self.isPointInArea(pageData.geoGps, [
                [Double(condition.values[0]) ?? 0, Double(condition.values[1]) ?? 0],
                [Double(condition.values[0]) ?? 0, Double(condition.values[3]) ?? 0],
                [Double(condition.values[2]) ?? 0, Double(condition.values[3]) ?? 0],
                [Double(condition.values[2]) ?? 0, Double(condition.values[1]) ?? 0],
              ])
        case .IN_GEO_RADIUS:
            guard condition.values.count >= 3 else {
                return false
            }
            return self.isPointInRadius(pageData.geoGps, GeoRadius(
                latitude: Double(condition.values[0]) ?? 0,
                longitude: Double(condition.values[1]) ?? 0,
                radius: Int(condition.values[2]) ?? 0)
            )
        case .IN_SEGMENT:
            return true
        default:
            return false
        }
    }

    func calculateCurrentPageDefinitionIds(_ pageData: EventRequestStruct) -> [String] {
        do {
            monitoring.log("Current page calculation is started")
            
            let result = currentPageEventsConfig.pageAudiences.filter { audience in
                let behaviourOperators = audience.behaviourOperators
                let behaviours = audience.behaviours
                var isMatched = true

                if (behaviourOperators.count < behaviours.count - 1) {
                    return false
                }
                
                for (index, behaviour) in behaviours.sorted(by: { $0.ordinalNum < $1.ordinalNum }).enumerated() {
                    let behaviourOperator = index > 0 ? behaviourOperators[index - 1] : EBehaviourOperator.AND

                    if isMatched && behaviourOperator == .OR {
                        continue
                    }

                    if !isMatched && behaviourOperator == .AND {
                        continue
                    }

                    isMatched = behaviour.conditionsOperator == .AND
                        ? behaviour.conditions.allSatisfy { matchingCondition(pageData, $0) }
                        : behaviour.conditions.contains{ matchingCondition(pageData, $0) }
                }

                return isMatched
            }.compactMap { $0.code }

            monitoring.log("Matched current page definitions: \(result)")
            
            return result
        } catch {
            monitoring.error(EDMPError.currentPageEventsDataExpressionError)
            return []
        }
    }
}

