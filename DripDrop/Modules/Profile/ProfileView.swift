//
//  ProfileView.swift
//  ClientSide
//
//  Created by Michael Espineli on 11/30/23.
//

import SwiftUI
import PhotosUI
struct ProfileView: View {
    @Environment(\.colorScheme) private var colorScheme
    @EnvironmentObject var masterDataManager : MasterDataManager
    private let dataService: any ProductionDataServiceProtocol
    
    @StateObject private var profileVM = ProfileViewModel()
    @State private var selectedPhoto: PhotosPickerItem?

    init(dataService: any ProductionDataServiceProtocol) {
        self.dataService = dataService
    }

    var body: some View {
        ZStack {
            Color.listColor.ignoresSafeArea()
            ScrollView {
                VStack(spacing: 16) {
                    profile
                    if let company = masterDataManager.currentCompany,
                       let user = masterDataManager.user {
                        ProfilePayoutCard(companyId: company.id, technicianId: user.id)
                            .id(company.id + ":" + user.id)
                    }
                    if masterDataManager.isFeatureEnabled(.companyUserProfileHistory) {
                        companyUserHistoryLink
                    }
                    selectedCompany
                    personalVehicleLink
                }
                .frame(maxWidth: 900)
                .frame(maxWidth: .infinity)
                .padding(16)
            }
        }
        .navigationTitle("My Profile")
        .navigationBarTitleDisplayMode(.inline)
        .task {
            try? await profileVM.loadCurrentUser()
        }
        .onChange(of: selectedPhoto) { newValue in
            if let user = masterDataManager.user, let newValue {
                profileVM.saveProfileImage(user: user, item: newValue)
            }
        }
    }

}

struct TechnicianWorkHistory: Decodable {
    private enum ResponseError: LocalizedError {
        case unsupported

        var errorDescription: String? {
            "Work History needs a server update. Contact support if this message keeps appearing."
        }
    }

    struct Stop: Decodable, Identifiable {
        let id, name, type: String
    }

    struct Route: Decodable, Identifiable {
        let routeId: String?
        let name: String
        let status: String?
        let distanceMiles: Double?
        let stops: [Stop]
        var id: String { routeId.map { "route:" + $0 } ?? "outside-route" }
    }

    struct Day: Decodable, Identifiable {
        let id: String
        let routes: [Route]
        var stopCount: Int { routes.reduce(0) { $0 + $1.stops.count } }
        var routeCount: Int { routes.compactMap(\.routeId).count }
    }

    let companyName, technicianName, startDateKey, endDateKey: String
    let days: [Day]

    static func load(companyId: String, period: OwnPayPeriod? = nil, statementId: String? = nil) async throws -> Self {
        var payload = ["companyId": companyId, "mode": "workHistory", "timeZone": TimeZone.current.identifier]
        if let period {
            payload["startDateKey"] = period.start
            payload["endDateKey"] = period.end
        }
        if let statementId { payload["statementId"] = statementId }
        let response = try await FunctionsManager.shared.technicianWorkflow("getTechnicianPaysheet", payload: payload)
        guard response["mode"] as? String == "workHistory",
              statementId == nil || response["statementId"] as? String == statementId else { throw ResponseError.unsupported }
        return try JSONDecoder().decode(Self.self, from: JSONSerialization.data(withJSONObject: response))
    }

    var periodLabel: String { "\(OwnPaysheet.day(startDateKey)) – \(OwnPaysheet.day(endDateKey))" }
    var stopCount: Int { days.reduce(0) { $0 + $1.stopCount } }
    var routeCount: Int { Set(days.flatMap(\.routes).compactMap(\.routeId)).count }

    var excelSheets: [TechnicianExcelSheet] {
        let summary: [[Any]] = [
            ["My Work History"], ["Technician", technicianName], ["Company", companyName], ["From", startDateKey], ["Through", endDateKey],
            ["Completed service stops", stopCount], ["Routes worked", routeCount], ["Days worked", days.count],
        ]
        let daily: [[Any]] = days.map { [$0.id, $0.stopCount, $0.routeCount] }
        let routes: [[Any]] = days.flatMap { day in
            day.routes.map { route in
                let miles: Any = route.distanceMiles.map { $0 as Any } ?? ""
                return [day.id, route.name, route.stops.count, route.status ?? "", miles]
            }
        }
        let stops: [[Any]] = days.flatMap { day in
            day.routes.flatMap { route in
                route.stops.map { [day.id, route.name, $0.name, $0.type] }
            }
        }
        return [
            TechnicianExcelSheet(name: "Summary", rows: summary),
            TechnicianExcelSheet(name: "Work by day", rows: [["Date", "Completed service stops", "Routes worked"]] + daily),
            TechnicianExcelSheet(name: "Routes", rows: [["Date", "Route", "Completed service stops", "Status", "Route miles"]] + routes),
            TechnicianExcelSheet(name: "Service stops", rows: [["Date", "Route", "Service stop", "Type"]] + stops),
        ]
    }
}

private struct CompanyUserProfileHistoryView: View {
    let company: Company
    @State private var history: TechnicianWorkHistory?
    @State private var loading = true
    @State private var errorMessage: String?
    @State private var period: OwnPayPeriod?
    @State private var request = UUID()

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                WorkspaceListHeader(
                    title: "My Work History",
                    subtitle: history.map { company.name + " · " + $0.periodLabel } ?? company.name,
                    systemImage: "clock.arrow.circlepath",
                    metrics: [
                        .init(title: "Completed Stops", value: history.map { String($0.stopCount) } ?? "—", tint: .poolBlue),
                        .init(title: "Routes Worked", value: history.map { String($0.routeCount) } ?? "—", tint: .poolGreen),
                        .init(title: "Days Worked", value: history.map { String($0.days.count) } ?? "—", tint: .orange),
                    ]
                )
                OwnPayPeriodPicker(title: "Work period", period: $period, loading: loading)
                if loading {
                    ProgressView("Loading work history…").modifier(WorkspacePanelSurface())
                } else if let errorMessage {
                    WorkspacePanel(title: "Work History Unavailable", systemImage: "exclamationmark.circle") {
                        Text(errorMessage).foregroundStyle(.secondary)
                        Button("Try Again") { Task { await load() } }.buttonStyle(WorkspaceOutlinedButtonStyle())
                    }
                } else if let history {
                    TechnicianExcelDownload(filename: "Work History \(history.startDateKey) to \(history.endDateKey)") { history.excelSheets }
                    WorkspacePanel(title: "Work by day", systemImage: "calendar") {
                        TechnicianWorkHistoryDays(history: history)
                    }
                }
            }
            .frame(maxWidth: 900)
            .frame(maxWidth: .infinity)
            .padding(14)
        }
        .background(Color.listColor.ignoresSafeArea())
        .environment(\.workspaceUsesRaisedPanels, true)
        .navigationTitle("My Work History")
        .navigationBarTitleDisplayMode(.inline)
        .task(id: period) { await load() }
        .refreshable { await load() }
    }

    @MainActor private func load() async {
        let token = UUID()
        request = token
        history = nil
        errorMessage = nil
        loading = true
        do {
            let decoded = try await TechnicianWorkHistory.load(companyId: company.id, period: period)
            guard request == token, !Task.isCancelled else { return }
            history = decoded
            loading = false
        } catch {
            guard request == token, !Task.isCancelled else { return }
            errorMessage = error.userFacingMessage
            loading = false
        }
    }
}

struct TechnicianWorkHistoryDays: View {
    let history: TechnicianWorkHistory

    var body: some View {
        if history.days.isEmpty {
            Text("No completed service stops or routes in this period.").font(.subheadline).foregroundStyle(.secondary)
        }
        ForEach(history.days) { day in
            DisclosureGroup {
                ForEach(day.routes) { route in
                    routeDetail(route)
                }
            } label: {
                VStack(alignment: .leading, spacing: 4) {
                    Text(OwnPaysheet.day(day.id)).font(.subheadline.bold()).foregroundStyle(.primary)
                    Text("\(day.stopCount) \(day.stopCount == 1 ? "stop" : "stops") · \(day.routeCount) \(day.routeCount == 1 ? "route" : "routes")")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
            .modifier(WorkspaceInputSurface())
        }
    }

    private func routeDetail(_ route: TechnicianWorkHistory.Route) -> some View {
        let mileage = route.distanceMiles.map {
            Measurement(value: $0, unit: UnitLength.miles).formatted(.measurement(width: .abbreviated, usage: .road))
        }
        let details = [route.status, mileage].compactMap { $0 }.joined(separator: " · ")
        return VStack(alignment: .leading, spacing: 7) {
            HStack(alignment: .firstTextBaseline) {
                Text(route.name).font(.subheadline.weight(.semibold))
                Spacer(minLength: 8)
                Text("\(route.stops.count) \(route.stops.count == 1 ? "stop" : "stops")")
                    .font(.caption).foregroundStyle(.secondary).fixedSize()
            }
            if !details.isEmpty { Text(details).font(.caption).foregroundStyle(.secondary) }
            ForEach(route.stops) { stop in
                VStack(alignment: .leading, spacing: 2) {
                    Text(stop.name).font(.subheadline)
                    if !stop.type.isEmpty && stop.type != stop.name {
                        Text(stop.type).font(.caption).foregroundStyle(.secondary)
                    }
                }
            }
        }
        .padding(.vertical, 6)
    }

}

struct PersonalVehicleDetailView: View {
    @Environment(\.locale) private var locale
    @EnvironmentObject private var masterDataManager: MasterDataManager
    @State private var editingVehicle = false

    let initialCompanyUser: CompanyUser
    let companyId: String
    let companyName: String?

    private var companyUser: CompanyUser {
        guard masterDataManager.currentCompany?.id == companyId else { return initialCompanyUser }
        return masterDataManager.companyUser ?? initialCompanyUser
    }

    var body: some View {
        ZStack {
            Color.listColor.ignoresSafeArea()

            ScrollView(showsIndicators: false) {
                VStack(spacing: 14) {
                    summaryCard
                    accessCard

                    if let personalVehicle {
                        detailsCard(personalVehicle)
                    }

                    Color.clear.frame(height: 18)
                }
                .padding(14)
            }
        }
        .environment(\.workspaceUsesRaisedPanels, true)
        .navigationTitle("Personal Vehicle")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button(personalVehicle == nil ? "Add Vehicle" : "Edit") { editingVehicle = true }
            }
        }
        .sheet(isPresented: $editingVehicle) {
            PersonalVehicleEditorSheet(initialVehicle: personalVehicle) { vehicle in
                let saved = try await vehicle.saveForRoutes(companyId: companyId)
                if masterDataManager.currentCompany?.id == companyId {
                    var updated = companyUser
                    updated.personalVehicle = saved
                    masterDataManager.companyUser = updated
                }
            }
        }
    }
}

private extension PersonalVehicleDetailView {
    var personalVehicle: PersonalVehicle? {
        companyUser.personalVehicle
    }

    var summaryCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            if let personalVehicle {
                HStack(alignment: .top, spacing: 14) {
                    Image(systemName: "car.fill")
                        .font(.title.weight(.semibold))
                        .foregroundStyle(Color.poolBlue)
                        .frame(width: 58, height: 58)
                        .background(Color.poolBlue.opacity(0.10), in: RoundedRectangle(cornerRadius: 18, style: .continuous))

                    VStack(alignment: .leading, spacing: 5) {
                        Text(personalVehicle.displayName)
                            .font(.title2.weight(.bold))
                            .foregroundStyle(.primary)

                        Text(personalVehicleDescription(personalVehicle))
                            .font(.subheadline)
                            .foregroundStyle(.secondary)

                        vehicleAccessBadge
                    }

                    Spacer(minLength: 0)
                }

                if !companyUser.canUsePersonalRouteVehicle {
                    warningRow("This personal vehicle is saved, but it is not currently enabled for route use.")
                }
            } else {
                emptyState(
                    title: "No personal vehicle saved.",
                    message: "Personal vehicle details will appear here once they are added.",
                    systemImage: "car"
                )
            }
        }
        .modifier(WorkspacePanelSurface())
    }

    var accessCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            sectionHeader("Route Access", systemImage: "car.2")

            VStack(spacing: 8) {
                detailRow(
                    title: "Allowed Vehicles",
                    value: routeVehicleAccessLabel(companyUser.normalizedRouteVehicleAccess),
                    systemImage: "car.2"
                )

                detailRow(
                    title: "User",
                    value: companyUser.userName,
                    systemImage: "person"
                )

                if let companyName, !companyName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    detailRow(
                        title: "Company",
                        value: companyName,
                        systemImage: "building.2"
                    )
                }
            }
        }
        .modifier(WorkspacePanelSurface())
    }

    func detailsCard(_ personalVehicle: PersonalVehicle) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            sectionHeader("Vehicle Info", systemImage: "info.circle")

            VStack(spacing: 8) {
                detailRow(title: "Nickname", value: optionalValue(personalVehicle.nickName), systemImage: "tag")
                detailRow(title: "Type", value: optionalValue(personalVehicle.vehicalType), systemImage: "car")
                detailRow(title: "Year", value: optionalValue(personalVehicle.year), systemImage: "calendar")
                detailRow(title: "Make", value: optionalValue(personalVehicle.make), systemImage: "wrench.and.screwdriver")
                detailRow(title: "Model", value: optionalValue(personalVehicle.model), systemImage: "car.side")
                detailRow(title: "Color", value: optionalValue(personalVehicle.color), systemImage: "paintpalette")
                detailRow(title: "Plate", value: optionalValue(personalVehicle.plate), systemImage: "number")
                detailRow(title: "Mileage", value: mileageLabel(personalVehicle.miles), systemImage: "gauge.with.dots.needle.bottom.50percent")
            }
        }
        .modifier(WorkspacePanelSurface())
    }

    var vehicleAccessBadge: some View {
        let color = companyUser.canUsePersonalRouteVehicle ? Color.poolGreen : Color.orange
        let title = companyUser.canUsePersonalRouteVehicle ? "Route Ready" : "Not Route Enabled"

        return Text(title)
            .font(.caption2.weight(.bold))
            .foregroundStyle(color)
            .padding(.horizontal, 9)
            .padding(.vertical, 5)
            .background(color.opacity(0.13), in: Capsule())
    }

    func sectionHeader(_ title: String, systemImage: String) -> some View {
        Label(title, systemImage: systemImage)
            .font(.headline.weight(.semibold))
            .foregroundStyle(.primary)
    }

    func detailRow(title: String, value: String, systemImage: String) -> some View {
        HStack(spacing: 12) {
            Image(systemName: systemImage)
                .font(.body)
                .foregroundStyle(.secondary)
                .frame(width: 30, height: 30)
                .background(.thinMaterial, in: Circle())

            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)

                Text(value.isEmpty ? "Not set" : value)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.primary)
                    .lineLimit(2)
            }

            Spacer(minLength: 0)
        }
        .padding(12)
        .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    func emptyState(title: String, message: String, systemImage: String) -> some View {
        VStack(spacing: 8) {
            Image(systemName: systemImage)
                .font(.title2)
                .foregroundStyle(.secondary)

            Text(title)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.primary)

            Text(message)
                .font(.footnote)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 24)
        .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
    }

    func warningRow(_ message: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.subheadline)
                .foregroundStyle(.orange)

            Text(message)
                .font(.caption)
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(12)
        .background(Color.orange.opacity(0.10), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    func routeVehicleAccessLabel(_ value: String) -> String {
        switch value {
        case "personal":
            return "Personal vehicle"
        case "both":
            return "Company or personal"
        default:
            return "Company vehicle"
        }
    }

    func personalVehicleDescription(_ vehicle: PersonalVehicle) -> String {
        let description = [
            vehicle.color,
            vehicle.year,
            vehicle.make,
            vehicle.model,
            vehicle.vehicalType
        ]
        .compactMap { $0?.trimmingCharacters(in: .whitespacesAndNewlines) }
        .filter { !$0.isEmpty }
        .joined(separator: " ")

        return description.isEmpty ? "Personal Vehicle" : description
    }

    func optionalValue(_ value: String?) -> String {
        value?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
    }

    func mileageLabel(_ miles: Double?) -> String {
        guard let miles else {
            return ""
        }

        return Measurement(value: miles, unit: UnitLength.miles)
            .formatted(.measurement(width: .abbreviated, usage: .road).locale(locale))
    }
}

#Preview {
    ProfileView(dataService: MockDataService())
        .environmentObject(NavigationStateManager())
        .environmentObject(MasterDataManager(dataService: ProductionDataService()))
        .environmentObject(ProductionDataService())
}

private extension ProfileView {
    @MainActor var profile: some View {
        let savedPhotoURL = profileVM.imageUrlString
        let currentUserPhotoURL = masterDataManager.user?.photoUrl
        let photoURL = URL(string: savedPhotoURL ?? currentUserPhotoURL ?? "")
        let titleColor: Color = colorScheme == .dark ? .primary : .white
        let detailColor: Color = colorScheme == .dark ? .secondary : .white.opacity(0.85)
        let photoBackground: Color = colorScheme == .dark ? WorkspaceTone.blue.background(in: colorScheme) : .white
        let photoTint: Color = colorScheme == .dark ? WorkspaceTone.blue.foreground(in: colorScheme) : .poolBlue
        let lightHeader = Color(red: 14/255, green: 36/255, blue: 92/255)

        return VStack(alignment: .leading, spacing: 8) {
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .top, spacing: 10) {
                    profileIdentity(photoURL: photoURL, titleColor: titleColor, detailColor: detailColor,
                                    photoBackground: photoBackground, photoTint: photoTint)
                    editProfileButton(color: titleColor)
                }
                VStack(alignment: .trailing, spacing: 8) {
                    editProfileButton(color: titleColor)
                    profileIdentity(photoURL: photoURL, titleColor: titleColor, detailColor: detailColor,
                                    photoBackground: photoBackground, photoTint: photoTint)
                }
            }
            if let user = masterDataManager.user {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 14) { accountDetails(user) }
                    VStack(alignment: .leading, spacing: 4) { accountDetails(user) }
                }
                .font(.caption)
                .foregroundStyle(detailColor)
                if let bio = user.bio, !bio.isEmpty {
                    Text(bio).font(.caption).foregroundStyle(detailColor).textSelection(.enabled)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background(WorkspaceCardBackground(light: lightHeader), in: RoundedRectangle(cornerRadius: 8))
    }

    func profileIdentity(photoURL: URL?, titleColor: Color, detailColor: Color,
                         photoBackground: Color, photoTint: Color) -> some View {
        HStack(spacing: 10) {
            PhotosPicker(selection: $selectedPhoto, matching: .images) {
                ZStack(alignment: .bottomTrailing) {
                    AsyncImage(url: photoURL) { phase in
                        if case .success(let image) = phase {
                            image.resizable().scaledToFill()
                        } else {
                            Text(initials).font(.headline).foregroundStyle(photoTint)
                                .frame(maxWidth: .infinity, maxHeight: .infinity).background(photoBackground)
                        }
                    }
                    .frame(width: 48, height: 48).clipShape(Circle())
                    .overlay(Circle().strokeBorder(titleColor.opacity(colorScheme == .dark ? 0.14 : 0.7), lineWidth: 2))
                    Image(systemName: "camera.fill").font(.caption2).padding(4)
                        .background(photoBackground, in: Circle()).foregroundStyle(photoTint)
                }
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Change profile photo")
            VStack(alignment: .leading, spacing: 3) {
                Text("\(masterDataManager.user?.firstName ?? "") \(masterDataManager.user?.lastName ?? "")")
                    .font(.headline).foregroundStyle(titleColor)
                Text(masterDataManager.user?.email ?? "").font(.caption).foregroundStyle(detailColor)
                    .textSelection(.enabled)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    var initials: String {
        [masterDataManager.user?.firstName, masterDataManager.user?.lastName]
            .compactMap { $0?.first.map(String.init) }.joined().uppercased()
    }

    @ViewBuilder func editProfileButton(color: Color) -> some View {
        if let user = masterDataManager.user {
            NavigationLink(value: Route.editUser(user: user, dataService: dataService)) {
                Label("Edit", systemImage: "pencil").font(.caption.weight(.semibold)).fixedSize()
                    .padding(.horizontal, 9).frame(minHeight: 36)
                    .foregroundStyle(color).background(color.opacity(0.12), in: RoundedRectangle(cornerRadius: 8))
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Edit Profile")
        }
    }

    @ViewBuilder func accountDetails(_ user: DBUser) -> some View {
        if let phone = user.phoneNumber, !phone.isEmpty {
            Label(phone, systemImage: "phone").textSelection(.enabled)
        }
        if let dateCreated = user.dateCreated {
            Label("Member since \(dateCreated.formatted(date: .abbreviated, time: .omitted))", systemImage: "calendar")
        }
        Label("Level \(calculateLevel(exp: user.exp).level)", systemImage: "sparkles")
    }

    var selectedCompany: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                profileHeading("Selected Company", systemImage: "building.2")
                Spacer(minLength: 8)
                NavigationLink(value: Route.userSettings(dataService: dataService)) {
                    Text("Change").font(.caption.weight(.semibold))
                }
                .buttonStyle(WorkspaceOutlinedButtonStyle())
            }
            if let company = masterDataManager.currentCompany {
                VStack(spacing: 12) {
                    profileDetail("Company", value: company.name)
                    if let companyUser = masterDataManager.companyUser {
                        Divider()
                        profileDetail("Role", value: companyUser.roleName)
                        Divider()
                        profileDetail("Worker Type", value: companyUser.workerType.rawValue)
                        Divider()
                        profileDetail("Status", value: companyUser.status.rawValue)
                    }
                    Divider()
                    profileDetail("Company Email", value: company.email)
                    Divider()
                    profileDetail("Company Phone", value: company.phoneNumber)
                }
            } else {
                Text("Select a company to see your work history and paysheet.")
                    .font(.subheadline).foregroundStyle(.secondary)
            }
        }
        .profileCard()
    }

    @ViewBuilder var companyUserHistoryLink: some View {
        if let company = masterDataManager.currentCompany, masterDataManager.companyUser != nil {
            NavigationLink {
                CompanyUserProfileHistoryView(company: company).id(company.id)
            } label: {
                profileNavigationRow("My Work History", subtitle: "Completed service stops and routes by day", systemImage: "clock.arrow.circlepath")
            }
            .buttonStyle(.plain)
        }
    }

    @ViewBuilder var personalVehicleLink: some View {
        if let company = masterDataManager.currentCompany, let companyUser = masterDataManager.companyUser {
            NavigationLink {
                PersonalVehicleDetailView(initialCompanyUser: companyUser, companyId: company.id, companyName: company.name)
            } label: {
                profileNavigationRow("Personal Vehicle", subtitle: companyUser.personalVehicle?.displayName ?? "No personal vehicle saved", systemImage: "car")
            }
            .buttonStyle(.plain)
        }
    }

    func profileNavigationRow(_ title: String, subtitle: String, systemImage: String) -> some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 6) {
                profileHeading(title, systemImage: systemImage)
                Text(subtitle).font(.caption).foregroundStyle(.secondary)
            }
            Spacer(minLength: 8)
            Image(systemName: "chevron.right").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
        }
        .profileCard()
    }

    func profileDetail(_ title: String, value: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 16) {
            Text(title).font(.caption).foregroundStyle(.secondary).frame(width: 94, alignment: .leading)
            Text(value.isEmpty ? "Not set" : value).font(.subheadline)
                .frame(maxWidth: .infinity, alignment: .leading).textSelection(.enabled)
        }
    }
}

private func profileHeading(_ title: String, systemImage: String) -> some View {
    Label {
        Text(title).font(.headline)
    } icon: {
        Image(systemName: systemImage).font(.subheadline.weight(.semibold))
            .foregroundStyle(Color.poolBlue).frame(width: 32, height: 32)
            .background(Color.poolBlue.opacity(0.10), in: RoundedRectangle(cornerRadius: 8))
    }
    .foregroundStyle(.primary)
}

private extension View {
    func profileCard() -> some View {
        self.frame(maxWidth: .infinity, alignment: .leading).padding(16)
            .background(WorkspaceCardBackground(light: BackgroundStyle()), in: RoundedRectangle(cornerRadius: 8))
            .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color.primary.opacity(0.08), lineWidth: 1))
    }
}

private struct ProfilePayoutCard: View {
    let companyId: String
    let technicianId: String
    @StateObject private var model = OwnPaysheetModel()
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            profileHeading("Payout Snapshot", systemImage: "wallet.pass")
            Text(model.sheet.map { "Last 30 days · " + $0.periodLabel } ?? "Last 30 days").font(.caption).foregroundStyle(.secondary)
            if model.loading {
                ProgressView("Loading payout snapshot…").font(.subheadline)
            } else if let error = model.error {
                Text("Pay is unavailable. " + error).font(.caption).foregroundStyle(.red)
                Button("Try Again") { Task { await load() } }.buttonStyle(WorkspaceOutlinedButtonStyle())
            } else {
                OwnPayTotalsView(summary: model.sheet?.summary)
                if let sheet = model.sheet {
                    OwnOlderPayNotice(sheet: sheet)
                    if sheet.summary.reviewCount > 0 { Text("\(sheet.summary.reviewCount) \(sheet.summary.reviewCount == 1 ? "pay item needs" : "pay items need") review.").font(.caption).foregroundStyle(.orange) }
                }
            }
            NavigationLink {
                TechnicianPaysheetView(companyId: companyId).id(companyId + technicianId)
            } label: {
                Text("Open Paysheet").font(.subheadline.weight(.semibold)).frame(maxWidth: .infinity, minHeight: 32)
            }.buttonStyle(WorkspaceOutlinedButtonStyle())
        }.profileCard().task(id: companyId + technicianId) { await load() }
    }
    @MainActor private func load() async { await model.load(companyId: companyId, summary: true) }
}

private struct ProfilePayoutDetails: View {
    let snapshot: ProfilePayoutSnapshot
    let isLoading: Bool
    @Environment(\.colorScheme) private var colorScheme
    @State private var showPaid = false
    @State private var expanded = false
    private var items: [ProfilePayoutWork] { showPaid ? snapshot.paidItems : snapshot.unpaidItems }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            metric("Still to be paid", value: isLoading ? "—" : profilePayoutMoney(snapshot.owedCents), helper: "Calculated pay awaiting payment", tone: .emerald, prominent: true)
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .top, spacing: 8) { secondaryMetrics }
                VStack(spacing: 8) { secondaryMetrics }
            }
            if !isLoading {
                if snapshot.reviewCount > 0 {
                    VStack(alignment: .leading, spacing: 4) {
                        Label("\(snapshot.reviewCount) \(snapshot.reviewCount == 1 ? "pay item needs" : "pay items need") review", systemImage: "exclamationmark.triangle")
                            .font(.subheadline.weight(.semibold))
                        Text("These amounts are pending and are excluded from the unpaid total.").font(.caption)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading).padding(12)
                    .foregroundStyle(WorkspaceTone.amber.foreground(in: colorScheme))
                    .background(WorkspaceTone.amber.background(in: colorScheme), in: RoundedRectangle(cornerRadius: 8))
                }
                Text("Work & pay").font(.headline)
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 8) { filters }
                    VStack(spacing: 8) { filters }
                }
                if items.isEmpty {
                    Text(showPaid ? "No work marked paid in this period." : "No unpaid pay recorded in this period.")
                        .font(.subheadline).foregroundStyle(.secondary)
                } else {
                    ForEach(expanded ? items : Array(items.prefix(5))) { item in
                        Divider()
                        workRow(item)
                    }
                    if items.count > 5 {
                        Button(expanded ? "Show fewer" : "Show all \(items.count) \(showPaid ? "paid" : "unpaid") items") { expanded.toggle() }
                            .buttonStyle(WorkspaceOutlinedButtonStyle(tone: .slate))
                    }
                }
                Text("$0 pay items are hidden. Missing work or pay? Use Pay Requests to ask for a correction.")
                    .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    @ViewBuilder private var filters: some View {
        Button { showPaid = false; expanded = false } label: {
            Text("Unpaid (\(snapshot.unpaidItems.count))").fixedSize().frame(maxWidth: .infinity)
        }
        .buttonStyle(WorkspaceOutlinedButtonStyle(tone: showPaid ? .slate : .blue))
        .accessibilityAddTraits(showPaid ? [] : .isSelected)
        Button { showPaid = true; expanded = false } label: {
            Text("Paid (\(snapshot.paidItems.count))").fixedSize().frame(maxWidth: .infinity)
        }
        .buttonStyle(WorkspaceOutlinedButtonStyle(tone: showPaid ? .emerald : .slate))
        .accessibilityAddTraits(showPaid ? .isSelected : [])
    }

    @ViewBuilder private var secondaryMetrics: some View {
        metric("Marked paid", value: isLoading ? "—" : profilePayoutMoney(snapshot.paidCents), helper: "For work in this period", tone: .blue)
        metric("Last payout", value: isLoading ? "—" : snapshot.lastPayoutDate?.formatted(date: .abbreviated, time: .omitted) ?? "None recorded", helper: nil, tone: .slate)
    }

    private func metric(_ title: String, value: String, helper: String?, tone: WorkspaceTone, prominent: Bool = false) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.subheadline.weight(.medium)).foregroundStyle(.secondary)
            Text(value).font(prominent ? .title.weight(.bold) : .headline.weight(.bold))
                .foregroundStyle(tone.foreground(in: colorScheme)).fixedSize(horizontal: false, vertical: true)
            if let helper { Text(helper).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true) }
        }
        .frame(maxWidth: .infinity, alignment: .leading).padding(12)
        .background(tone.background(in: colorScheme), in: RoundedRectangle(cornerRadius: 8))
        .overlay(RoundedRectangle(cornerRadius: 8).stroke(tone.border(in: colorScheme), lineWidth: 1))
        .accessibilityElement(children: .combine)
    }

    private func workRow(_ item: ProfilePayoutWork) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(item.title).font(.subheadline.weight(.semibold)).fixedSize(horizontal: false, vertical: true)
            Text(item.completedDate.formatted(date: .abbreviated, time: .omitted) + (item.customer.isEmpty ? "" : " · " + item.customer))
                .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            if !item.needsReview && !item.rateDescription.isEmpty {
                Text(item.rateDescription).font(.caption).foregroundStyle(.secondary)
            }
            if item.isPaid, let paidDate = item.paidDate {
                Text("Paid \(paidDate.formatted(date: .abbreviated, time: .omitted))").font(.caption).foregroundStyle(.secondary)
            }
            ViewThatFits(in: .horizontal) {
                HStack { workAmount(item); Spacer(); workStatus(item) }
                VStack(alignment: .leading, spacing: 6) { workAmount(item); workStatus(item) }
            }
        }
        .accessibilityElement(children: .combine)
    }

    private func workAmount(_ item: ProfilePayoutWork) -> some View {
        Text(item.needsReview ? "Pending" : profilePayoutMoney(item.amountCents))
            .font(.headline).monospacedDigit()
    }

    private func workStatus(_ item: ProfilePayoutWork) -> some View {
        let tone: WorkspaceTone = item.isPaid ? .emerald : item.needsReview ? .amber : .slate
        return Text(item.statusLabel).font(.caption.weight(.semibold))
            .foregroundStyle(tone.foreground(in: colorScheme)).padding(.horizontal, 8).padding(.vertical, 4)
            .background(tone.background(in: colorScheme), in: RoundedRectangle(cornerRadius: 6))
    }
}

private func profilePayoutMoney(_ cents: Int) -> String {
    (Double(cents) / 100).formatted(.currency(code: "USD"))
}

private struct ProfilePayoutWork: Identifiable {
    let lineItem: TechnicianPayLineItem
    let isPaid: Bool
    var id: String { lineItem.id }
    var amountCents: Int { lineItem.totalAmountCents }
    var completedDate: Date { lineItem.completedDate }
    var paidDate: Date? { lineItem.paidAt }
    var needsReview: Bool { !isPaid && [.pending, .needsReview].contains(lineItem.calculationStatus) }
    var title: String {
        firstText([lineItem.taskName, lineItem.workTypeName, lineItem.serviceStopTypeName, lineItem.displayTitle], fallback: "Completed work")
    }
    var customer: String {
        firstText([lineItem.customerName, lineItem.serviceLocationAddress, lineItem.displaySubtitle])
    }
    var statusLabel: String {
        isPaid ? "Marked paid" : needsReview ? "Pay needs review" : lineItem.calculationStatus == .approved ? "Approved · unpaid" : "Unpaid"
    }
    var rateDescription: String {
        if lineItem.source == .manualAdjustment { return "Pay adjustment" }
        if lineItem.rateType == .manual { return "Custom pay" }
        if lineItem.rateType == .percentage { return "\((Double(lineItem.rateAmountCents) / 100).formatted())% rate" }
        guard lineItem.quantity != 0, lineItem.rateAmountCents != 0 else { return "" }
        let hourly = lineItem.rateType == .hourly
        let quantity = hourly && lineItem.quantityUnit == .minutes ? lineItem.quantity / 60 : lineItem.quantity
        let unit: String
        switch lineItem.quantityUnit {
        case .each, .percent: unit = ""
        case .hours: unit = " hr"
        case .minutes: unit = hourly ? " hr" : " min"
        case .bodyOfWater: unit = " pool/spa"
        case .serviceLocation: unit = " location"
        }
        return "\(quantity.formatted(.number.precision(.fractionLength(0...2))))\(unit) × \(profilePayoutMoney(lineItem.rateAmountCents))\(hourly ? "/hr" : "")"
    }

    private func firstText(_ values: [String?], fallback: String = "") -> String {
        values.compactMap { $0?.trimmingCharacters(in: .whitespacesAndNewlines) }.first { !$0.isEmpty } ?? fallback
    }
}

private struct ProfilePayoutSnapshot {
    let unpaidItems: [ProfilePayoutWork]
    let paidItems: [ProfilePayoutWork]
    let lastPayoutDate: Date?
    var owedCents: Int { unpaidItems.filter { !$0.needsReview }.reduce(0) { $0 + $1.amountCents } }
    var paidCents: Int { paidItems.reduce(0) { $0 + $1.amountCents } }
    var reviewCount: Int { unpaidItems.filter(\.needsReview).count }
    static let empty = ProfilePayoutSnapshot(lineItems: [], statements: [])

    init(lineItems: [TechnicianPayLineItem], statements: [TechnicianPayStatement]) {
        let paidStatements = statements.filter { $0.status != .voided && ($0.status == .paid || $0.paidAt != nil) }
        let paidStatementIds = Set(paidStatements.map(\.id))
        let paidLineIds = Set(paidStatements.flatMap(\.lineItemIds))
        let activeItems = lineItems.filter { $0.voidedAt == nil && $0.calculationStatus != .voided }
        let items = activeItems.map { item in
            ProfilePayoutWork(lineItem: item, isPaid: item.paidAt != nil || item.calculationStatus == .paid || paidStatementIds.contains(item.payStatementId ?? "") || paidLineIds.contains(item.id))
        }.filter { $0.amountCents != 0 || $0.needsReview }.sorted {
            if $0.needsReview != $1.needsReview { return $0.needsReview }
            if $0.completedDate != $1.completedDate { return $0.completedDate > $1.completedDate }
            return $0.id < $1.id
        }
        unpaidItems = items.filter { !$0.isPaid }
        paidItems = items.filter(\.isPaid)
        lastPayoutDate = (activeItems.compactMap(\.paidAt) + paidStatements.map { $0.paidAt ?? $0.endDate }).max()
    }
}
