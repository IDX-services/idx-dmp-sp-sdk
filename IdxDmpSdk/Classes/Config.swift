struct Config {
    struct Api {
        private static let baseUrl = Backend.eventsUrl
        private static let backofficeUrl = Backend.backofficeUrl

        static let stateUrl = "\(Config.Api.baseUrl)/state"
        static let eventUrl = "\(Config.Api.baseUrl)/events"
        static let userAudiencesUrl = "\(Config.Api.baseUrl)/user-audiences/:dmpId"
        static let monitoringUrl = "\(Config.Api.baseUrl)/report-error"
        static let configUrl = "\(Config.Api.backofficeUrl)/tags/:providerId/config"
        static let currentPageEventsUrl = "\(Config.Api.backofficeUrl)/tags/page-audiences-config"

        static let cookieIsEnabled = false
        static let requestTimeoutSec: Double = 15
        static let resourceTimeoutSec: Double = 25
    }
    struct Date {
        static let format = "yyyy-MM-dd'T'HH:mm:ss.SSS"
    }
    struct Constant {
        static let maxEventCount = 50
    }
}
