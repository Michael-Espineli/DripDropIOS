//
//  RouteTechView2.swift
//  DripDrop
//
//  Created by Michael Espineli on 2/7/26.
//

import SwiftUI

struct RouteTechView2: View {

    @EnvironmentObject var VM: RouteBoardViewModel

    let route: RecurringRoute
    let tech: CompanyUser?

    var visibleOrders: [recurringRouteOrder] {
        VM.visibleOrders(for: route)
    }

    var body: some View {
        VStack {
            HStack{
                Button(action: {
                    VM.toggleExpandedRoute(route)
                }, label: {
                    Image(systemName: VM.isExpanded(route) ? "chevron.down.square" : "chevron.right.square")
                        .font(.subheadline)
                        .padding(8)
                        .background(Color.gray.opacity(0.12))
                        .clipShape(RoundedRectangle(cornerRadius: 8))
                })
                VStack{
                    Text(VM.technicianName(for: route))
                        .font(.headline)
                        .fontWeight(.semibold)

                    if !route.description.isEmpty {
                        Text(route.description)
                            .font(.caption)
                    }
                    Text(VM.isSearching
                         ? "Matching Stops: \(visibleOrders.count)"
                         : "Stops In Route: \(route.membershipOrder.count)")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
                Spacer()
                Button(action: {
                    VM.selectedDay = route.day
                    VM.selectedTech = tech
                    VM.selectedRoute = route
                    VM.editRoute = true
                }, label: {
                    Image(systemName: "line.3.horizontal")
                        .font(.subheadline)
                        .padding(8)
                        .background(Color.gray.opacity(0.12))
                        .clipShape(RoundedRectangle(cornerRadius: 8))
                })
            }
            .padding(.vertical, 8)
            .padding(.horizontal, 10)
            .background(
                RoundedRectangle(cornerRadius: 12)
                    .fill(WorkspaceCardBackground(light: Color(.systemBackground).opacity(0.75)))
            )
            if VM.isExpanded(route) {
                ForEach(visibleOrders, id: \.recurringServiceStopId) { order in
                    RecurringRouteStopView2(
                        order: order,
                        route: route,
                        tech: tech
                    )
                }
                .padding(.leading, 8)
            }
        }
    }
}

struct RecurringRouteStopView2: View {
    @EnvironmentObject var dataService : ProductionDataService
    @EnvironmentObject var masterDataManager : MasterDataManager
    @EnvironmentObject var VM : RouteBoardViewModel
    let order: recurringRouteOrder
    let route: RecurringRoute
    let tech: CompanyUser?

    var stop: RecurringServiceStop? {
        VM.stop(for: order.recurringServiceStopId)
    }

    var body: some View {
        HStack(alignment: .top, spacing: 12) {

            // Order Badge
            ZStack {
                RoundedRectangle(cornerRadius: 8)
                    .fill(Color.poolBlue.opacity(0.15))
                    .frame(width: 34, height: 34)

                Text("\(order.order)")
                    .font(.subheadline)
                    .fontWeight(.semibold)
                    .foregroundColor(.poolBlue)
            }

            VStack(alignment: .leading, spacing: 6) {

                // Customer + Frequency
                HStack(spacing: 8) {

                    Text(stop?.customerName ?? (order.customerName.isEmpty ? order.recurringServiceStopId : order.customerName))
                        .font(.headline)
                        .fontWeight(.semibold)

                    if let reucrringServiceStop = stop {
                        Group {
                            switch reucrringServiceStop.frequency {
                            case .daily:
                                Text("Daily")
                            case .weekDay:
                                Text("Week Day")
                            case .weekly:
                                Text("Weekly")
                            case .monthly:
                                Text("Monthly")
                            case .yearly:
                                Text("Annually")
                            default:
                                Text("Frequency")
                            }
                        }
                        .font(.caption)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(Color.poolBlue.opacity(0.12))
                        .foregroundColor(Color.poolBlue)
                        .clipShape(Capsule())
                    }
                }

                // Dates + Company
                HStack {
                    if let reucrringServiceStop = stop {
                        HStack(spacing: 4) {
                            Text("\(fullDate(date: reucrringServiceStop.startDate))")
                            Text("–")

                            if reucrringServiceStop.noEndDate {
                                Text("No End Date")
                            } else {
                                if let endDate = reucrringServiceStop.endDate {
                                    Text("\(fullDate(date: endDate))")
                                } else {
                                    Text("No End Date")
                                }
                            }
                        }
                        .font(.caption)
                        .foregroundColor(.secondary)

                        Spacer()

                        RecurringServiceStopCompanyNameCardView(
                            dataService: dataService,
                            recurringServiceStopId: reucrringServiceStop.id
                        )
                    }
                }
            }

            Spacer()

            Button(action: {
                VM.editRecurringServiceStop.toggle()
                VM.selectedDay = route.day
                VM.selectedTech = tech
                VM.selectedRoute = route
                VM.selectedRecurringServiceStop = stop
            }) {
                Image(systemName: "ellipsis")
                    .font(.subheadline)
                    .padding(8)
                    .background(Color.gray.opacity(0.12))
                    .clipShape(RoundedRectangle(cornerRadius: 8))
            }
            .disabled(stop == nil)
        }
        .padding(.vertical, 8)
        .padding(.horizontal, 10)
        .background(
            RoundedRectangle(cornerRadius: 12)
                .fill(WorkspaceCardBackground(light: Color(.systemBackground)))
        )
    }
}
/*
 HStack{
     Image(systemName: "\(String(order.order)).square.fill")
     Spacer()
     VStack{
         HStack{
             Text("\(order.customerName)")
                 .padding(5)
                 .background(Color.blue)
                 .foregroundColor(Color.white)
                 .cornerRadius(5)
             if let reucrringServiceStop = stop {
                 switch reucrringServiceStop.frequency {
                 case .daily:
                     Text("- Daily")
                 case .weekDay:
                     Text("- Week Day")
                 case .weekly:
                     Text("- Weekly")
                 case .monthly:
                     Text("- Monthly")
                 case .yearly:
                     Text("- Annually")
                 default:
                     Text("Frequency")
                 }
                 
             }
         }
         HStack{
             if let reucrringServiceStop = stop {
                 Text("\(fullDate(date:reucrringServiceStop.startDate))")
                     .font(.footnote)
                 
                 Text(" - ")
                     .font(.footnote)
                 
                 if reucrringServiceStop.noEndDate {
                     Text("No End Date")
                         .font(.footnote)
                     
                 } else {
                     if let endDate = reucrringServiceStop.endDate {
                         Text("\(fullDate(date:endDate))")
                             .font(.footnote)
                         
                     } else  {
                         Text("No End Date")
                             .font(.footnote)
                     }
                 }
                 Spacer()
                 RecurringServiceStopCompanyNameCardView(dataService: dataService, recurringServiceStopId: reucrringServiceStop.id)
             }
         }
     }
     Spacer()
     Button(action: {
         VM.editRecurringServiceStop.toggle()
         VM.selectedDay = day
         VM.selectedTech = tech
         VM.selectedRecurringServiceStop = stop
     }, label: {
         Image(systemName: "pencil")
     })
 }
 .padding(5)
 */
