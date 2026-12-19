//
//  ShoppingPrepModels.swift
//  DripDrop
//
//  Created by Michael Espineli on 5/25/26.
//
import Foundation

struct ShoppingPrepVisit {
    let id: String
    let date: Date
    let internalId: String
    let serviceLocationId: String
    let customerId: String
    let jobId: String
}

struct ShoppingPrepSnapshot {
    let visits: [ShoppingPrepVisit]
    let candidates: [ShoppingListItem]
    let userId: String
    let assignedJobIds: Set<String>

    func items(for scope: ShoppingCenterTimeScope, referenceDate: Date) -> [ShoppingListItem] {
        let dates = scope.routeDates(referenceDate: referenceDate)
        let context = ShoppingRoutePrepContext(visits: visits.filter { visit in
            visit.date >= dates.start && visit.date < dates.end
        })
        return candidates.filter {
            $0.isOutstandingShoppingAction && context.includes(
                $0, userId: userId, assignedJobIds: assignedJobIds, scope: scope, referenceDate: referenceDate
            )
        }.sortedForShoppingPrep()
    }
}

struct ShoppingRoutePrepContext: Hashable {
    var serviceStopIds: Set<String>
    var serviceStopInternalIds: Set<String>
    var serviceLocationIds: Set<String>
    var customerIds: Set<String>
    var jobIds: Set<String>

    init(visits: [ShoppingPrepVisit]) {
        self.serviceStopIds = Set(visits.map(\.id))
        self.serviceStopInternalIds = Set(visits.map(\.internalId).filter { !$0.isEmpty })
        self.serviceLocationIds = Set(visits.map(\.serviceLocationId).filter { !$0.isEmpty })
        self.customerIds = Set(visits.map(\.customerId).filter { !$0.isEmpty })
        self.jobIds = Set(visits.map(\.jobId).filter { !$0.isEmpty })
    }

    var prepKeys: [String] {
        serviceStopIds.map(ShoppingPrepKeyBuilder.serviceStop) +
        serviceStopInternalIds.map { "serviceStopInternal:\($0)" } +
        serviceLocationIds.map(ShoppingPrepKeyBuilder.serviceLocation) +
        customerIds.map(ShoppingPrepKeyBuilder.customer) +
        jobIds.map(ShoppingPrepKeyBuilder.job)
    }

    func includes(
        _ item: ShoppingListItem,
        userId: String,
        assignedJobIds: Set<String>,
        scope: ShoppingCenterTimeScope,
        referenceDate: Date
    ) -> Bool {
        if let stopId = [item.scheduledServiceStopId, item.serviceStopId].compactMap({ $0 }).first(where: { !$0.isEmpty }) {
            return serviceStopIds.contains(stopId)
        }
        if let internalId = item.serviceStopInternalId, !internalId.isEmpty {
            return serviceStopInternalIds.contains(internalId)
        }
        let stopKeys = referenceIds(for: "serviceStop", in: item)
        if !stopKeys.isEmpty {
            return !stopKeys.isDisjoint(with: serviceStopIds)
        }
        let internalStopKeys = referenceIds(for: "serviceStopInternal", in: item)
        if !internalStopKeys.isEmpty {
            return !internalStopKeys.isDisjoint(with: serviceStopInternalIds)
        }

        let jobs = referenceIds(for: "job", in: item, explicitId: item.jobId)
        let isJobMaterial = item.category == .job || !jobs.isEmpty
        let locations = referenceIds(for: "serviceLocation", in: item, explicitId: item.serviceLocationId)
        let customers = referenceIds(for: "customer", in: item, explicitId: item.customerId)
        let matchesRoute: Bool
        if isJobMaterial {
            matchesRoute = !jobs.isDisjoint(with: jobIds)
        } else if !locations.isEmpty {
            matchesRoute = !locations.isDisjoint(with: serviceLocationIds)
        } else {
            matchesRoute = !customers.isDisjoint(with: customerIds)
        }
        if matchesRoute {
            return scope == .all || (item.scheduledDate.map { $0 < scope.routeDates(referenceDate: referenceDate).end } ?? true)
        }

        let assigned = !jobs.isDisjoint(with: assignedJobIds) ||
            item.isAssociatedWithShoppingUser(userId, includePurchaser: !isJobMaterial)
        return assigned && item.isNeeded(in: scope, referenceDate: referenceDate)
    }

    private func referenceIds(for type: String, in item: ShoppingListItem, explicitId: String? = nil) -> Set<String> {
        if let explicitId, !explicitId.isEmpty { return [explicitId] }
        let prefix = "\(type):"
        return Set(item.prepKeys.compactMap { key in
            guard key.hasPrefix(prefix), key.count > prefix.count else { return nil }
            return String(key.dropFirst(prefix.count))
        })
    }
}

struct ShoppingPrepSection: Identifiable {
    var id: String
    var title: String
    var subtitle: String
    var systemImage: String
    var items: [ShoppingListItem]
}
