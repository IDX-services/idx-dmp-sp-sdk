import CoreData

func getEventComputedId(eventStruct: EventStruct) -> String {
    return "\(eventStruct.defId)_\(eventStruct.behaviourCode)"
}

func timestampValues(_ timestamps: NSArray) -> [Int] {
    return timestamps.compactMap { ($0 as? NSNumber)?.intValue }
}

final class Storage {
    static func mergedTimestamps(stored: [Int], received: [Int]) -> [Int] {
        return Array(Set(stored + received).sorted(by: >).prefix(Config.Constant.maxEventCount))
    }

    private let dbConnector: DBConnector
    private let monitoring: Monitoring

    public init(monitoring: Monitoring) throws {
        do {
            self.monitoring = monitoring
            
            self.dbConnector = try DBConnector.instance.get()
        } catch {
            throw EDMPError.databaseConnectFailed
        }
    }
    
    public func setDefinitions(definitions: [DefinitionStruct]) {
        dbConnector.runTransaction { context in
            do {
                definitions.forEach { definitionStruct in
                    guard let uuid = UUID(uuidString: definitionStruct.uuid) else {
                        self.monitoring.warning("Definition \(definitionStruct.defId) skipped: uuid is not a UUID")
                        return
                    }
                    let definition = Definition(context: context)
                    definition.setData(definitionStruct: definitionStruct, uuid: uuid)
                }

                try context.save()
            } catch {
                self.monitoring.error(EDMPError.setDefinitionsFailed)
            }
        }
    }
    
    public func getDefinitions(_ callback: @escaping ([Definition]) -> Void) -> Void {
        dbConnector.runTransaction { context in
            do {
                callback(try context.fetch(Definition.fetchRequest()))
            } catch {
                callback([])
            }
        }
    }
    
    public func removeDefinitions(_ definitionIds: [String]) {
        dbConnector.runTransaction { context in
            do {
                if (definitionIds.isEmpty) {
                    return
                }
                
                let request = NSFetchRequest<NSFetchRequestResult>(entityName: "Definition")
                request.predicate = NSPredicate(
                    format: "defId IN %@", definitionIds
                )
                
                try context.execute(NSBatchDeleteRequest(fetchRequest: request))
                try context.save()
            } catch {
                self.monitoring.error(EDMPError.removePartialEvents)
            }
        }
    }
    
    public func removeAllDefinitions() {
        dbConnector.runTransaction { context in
            do {
                try context.execute(NSBatchDeleteRequest(fetchRequest: NSFetchRequest(entityName: "Definition")))
                try context.save()
            } catch {
                self.monitoring.error(EDMPError.removeAllDefinitions)
            }
        }
    }
    
    public func setEvents(events: [EventStruct]) {
        dbConnector.runTransaction { context in
            do {
                events.forEach { eventStruct in
                    let event = Event(context: context)
                    event.setData(eventStruct: eventStruct)
                }
                
                try context.save()
            } catch {
                self.monitoring.error(EDMPError.setEventsFailed)
            }
        }
    }
    
    public func getEvents(_ callback: @escaping ([Event]) -> Void) -> Void {
        dbConnector.runTransaction { context in
            do {
                callback(try context.fetch(Event.fetchRequest()))
            } catch {
                callback([])
            }
        }
    }
    
    public func removeEventsByDefinitions(_ definitionIds: [String]) {
        dbConnector.runTransaction { context in
            do {
                if (definitionIds.isEmpty) {
                    return
                }
                
                let request = NSFetchRequest<NSFetchRequestResult>(entityName: "Event")
                request.predicate = NSPredicate(
                    format: "defId IN %@", definitionIds
                )
                
                try context.execute(NSBatchDeleteRequest(fetchRequest: request))
                try context.save()
            } catch {
                self.monitoring.error(EDMPError.removePartialEvents)
            }
        }
    }
    
    public func removeOneTimeEvents() throws {
        self.getDefinitions({ definitions in
            let oneTimeDefinitionIds = definitions
                .filter({ $0.type == EDefinitionType.CURRENT_PAGE })
                .map({ return $0.defId })

            self.removeEventsByDefinitions(oneTimeDefinitionIds)
        })
    }
    
    public func removeAllEvents() {
        dbConnector.runTransaction { context in
            do {
                try context.execute(NSBatchDeleteRequest(fetchRequest: NSFetchRequest(entityName: "Event")))
                try context.save()
            } catch {
                self.monitoring.error(EDMPError.removeAllEvents)
            }
        }
    }
    
    public func mergeEvents(newEvents: [EventStruct]) {
        dbConnector.runTransaction { context in
            do {
                var storedById = Dictionary(
                    try context.fetch(Event.fetchRequest()).map { ($0.computedId, $0) },
                    uniquingKeysWith: { first, _ in first }
                )
                newEvents.forEach { eventStruct in
                    let computedId = getEventComputedId(eventStruct: eventStruct)
                    let oldEvent = storedById[computedId]
                    let event = oldEvent ?? Event(context: context)
                    if oldEvent == nil {
                        event.setData(eventStruct: eventStruct)
                    }
                    event.timestamps = Storage.mergedTimestamps(
                        stored: oldEvent.map { timestampValues($0.timestamps) } ?? [],
                        received: eventStruct.timestamps
                    ) as NSArray
                    storedById[computedId] = event
                }

                try context.save()
            } catch {
                self.monitoring.error(EDMPError.mergeEventsFailed)
            }
        }
    }
    
    public func removeStorageData() throws {
        self.removeAllEvents()
        self.removeAllDefinitions()
    }
}
