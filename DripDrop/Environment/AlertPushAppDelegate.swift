import FirebaseAuth
import FirebaseFirestore
import FirebaseFunctions
import FirebaseMessaging
import SwiftUI
import UIKit
import UserNotifications

struct AlertPushRoute: Identifiable, Equatable {
    let scope: String
    let ownerId: String
    let alertId: String
    let recipientUserId: String

    var id: String { "\(recipientUserId):\(documentPath)" }
    var documentPath: String { "\(scope)/\(ownerId)/alerts/\(alertId)" }

    init?(_ userInfo: [AnyHashable: Any]) {
        guard userInfo["notificationIntent"] as? String == "dripDropAlert",
              let scope = userInfo["scope"] as? String, ["users", "companies"].contains(scope),
              let ownerId = Self.documentId(userInfo["ownerId"]),
              let alertId = Self.documentId(userInfo["alertId"]),
              let recipientUserId = Self.documentId(userInfo["recipientUserId"]),
              scope != "users" || ownerId == recipientUserId else { return nil }
        self.scope = scope
        self.ownerId = ownerId
        self.alertId = alertId
        self.recipientUserId = recipientUserId
    }

    private static func documentId(_ value: Any?) -> String? {
        guard let value = value as? String, !value.isEmpty, !value.contains("/"),
              value != ".", value != ".." else { return nil }
        return value
    }
}

@MainActor
final class AlertPushAppDelegate: AppDelegate, MessagingDelegate, ObservableObject {
    @Published var pendingAlert: AlertPushRoute?

    private let defaults = UserDefaults.standard
    private let installationKeyPreference = "iosAlertPush.installationKey"
    private let revisionPreference = "iosAlertPush.revision"
    private let registeredPreference = "iosAlertPush.registered"
    private var registrationTask: Task<Void, Never>?
    private var refreshRequested = false
    private var syncedUserId: String?
    private var syncedToken: String?

    override func application(_ application: UIApplication,
                              didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        let launched = super.application(application, didFinishLaunchingWithOptions: launchOptions)
        #if !targetEnvironment(macCatalyst)
        Messaging.messaging().delegate = self
        Auth.auth().addStateDidChangeListener { [weak self] _, _ in
            Task { @MainActor in self?.refreshAlertRegistration() }
        }
        #endif
        return launched
    }

    @objc func application(_ application: UIApplication, didRegisterForRemoteNotificationsWithDeviceToken deviceToken: Data) {
        Messaging.messaging().apnsToken = deviceToken
        refreshAlertRegistration()
    }

    @objc func application(_ application: UIApplication, didFailToRegisterForRemoteNotificationsWithError error: Error) {
        print("[AlertPush] APNs registration failed (\((error as NSError).code))")
    }

    nonisolated func messaging(_ messaging: Messaging, didReceiveRegistrationToken fcmToken: String?) {
        guard fcmToken != nil else { return }
        Task { @MainActor [weak self] in self?.refreshAlertRegistration() }
    }

    override func userNotificationCenter(_ center: UNUserNotificationCenter,
                                         willPresent notification: UNNotification) async -> UNNotificationPresentationOptions {
        if let route = AlertPushRoute(notification.request.content.userInfo),
           Auth.auth().currentUser?.uid != route.recipientUserId { return [] }
        return await super.userNotificationCenter(center, willPresent: notification)
    }

    override func userNotificationCenter(_ center: UNUserNotificationCenter,
                                         didReceive response: UNNotificationResponse) async {
        if let route = AlertPushRoute(response.notification.request.content.userInfo) {
            pendingAlert = route
        } else {
            await super.userNotificationCenter(center, didReceive: response)
        }
    }

    func refreshAlertRegistration() {
        #if !targetEnvironment(macCatalyst)
        refreshRequested = true
        guard registrationTask == nil else { return }
        registrationTask = Task {
            while refreshRequested {
                refreshRequested = false
                do {
                    try await syncRegistration()
                } catch {
                    print("[AlertPush] Device registration sync failed (\((error as NSError).code))")
                }
            }
            registrationTask = nil
        }
        #endif
    }

    private func syncRegistration() async throws {
        guard let user = Auth.auth().currentUser, !user.isAnonymous else {
            try await clearRegistration()
            return
        }
        let flag = try await Firestore.firestore().collection("featureFlags")
            .document(FeatureFlagKey.alertsAndNotifications.rawValue).getDocument()
        guard Auth.auth().currentUser?.uid == user.uid else { return }
        guard flag.data()?["enabled"] as? Bool == true else {
            try await clearRegistration()
            return
        }
        let canPrompt = UIApplication.shared.applicationState == .active
        let settings = await UNUserNotificationCenter.current().notificationSettings()
        let allowed: Bool
        if settings.authorizationStatus == .notDetermined {
            guard canPrompt else { return }
            allowed = await NotificationViewModel.shared.requestAuthorizationIfNeeded()
        } else {
            allowed = settings.authorizationStatus == .authorized || settings.authorizationStatus == .provisional ||
                settings.authorizationStatus == .ephemeral
        }

        guard Auth.auth().currentUser?.uid == user.uid else { return }
        guard allowed else {
            try await clearRegistration()
            return
        }
        let messaging = Messaging.messaging()
        if messaging.apnsToken == nil {
            UIApplication.shared.registerForRemoteNotifications()
            return
        }
        messaging.isAutoInitEnabled = true
        let token = try await messaging.token()
        guard Auth.auth().currentUser?.uid == user.uid else { return }
        guard user.uid != syncedUserId || token != syncedToken else { return }

        // Record the attempt before the network call, so sign-out can clear it even if the response is lost.
        defaults.set(true, forKey: registeredPreference)
        try await updateRegistration(token: token)
        syncedUserId = user.uid
        syncedToken = token
    }

    private func clearRegistration() async throws {
        Messaging.messaging().isAutoInitEnabled = false
        syncedUserId = nil
        syncedToken = nil
        guard defaults.bool(forKey: registeredPreference) else { return }
        try await updateRegistration(token: nil)
        defaults.removeObject(forKey: registeredPreference)
    }

    private func updateRegistration(token: String?) async throws {
        let installationKey: String
        if let savedKey = defaults.string(forKey: installationKeyPreference) {
            installationKey = savedKey
        } else {
            installationKey = (UUID().uuidString + UUID().uuidString).replacingOccurrences(of: "-", with: "").lowercased()
            defaults.set(installationKey, forKey: installationKeyPreference)
        }
        let revision = defaults.integer(forKey: revisionPreference) + 1
        defaults.set(revision, forKey: revisionPreference)
        let callable = Functions.functions().httpsCallable("syncIosAlertDevice")
        callable.timeoutInterval = 15
        let payload: [String: Any] = ["installationKey": installationKey, "revision": revision, "token": token as Any? ?? NSNull()]
        _ = try await callable.call(payload)
    }
}

struct PushedAlertView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var alert: DripDropAlert?
    @State private var finishedLoading = false
    let route: AlertPushRoute

    var body: some View {
        NavigationStack {
            Group {
                if let alert {
                    ScrollView {
                        VStack(alignment: .leading, spacing: 12) {
                            Text(alert.name).font(.headline)
                            if !alert.description.isEmpty { Text(alert.description) }
                            Text(alert.date, style: .relative).font(.caption).foregroundStyle(.secondary)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding()
                    }
                } else if finishedLoading {
                    ContentUnavailableView("Alert Unavailable", systemImage: "bell.slash")
                } else {
                    ProgressView()
                }
            }
            .navigationTitle("Notification")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
        }
        .task(id: route) {
            guard Auth.auth().currentUser?.uid == route.recipientUserId else {
                finishedLoading = true
                return
            }
            let isCompany = route.scope == "companies"
            let result = try? await FunctionsManager.shared.technicianWorkflow("manageAlertInbox", payload: [
                "action": "get", "scope": isCompany ? "company" : "personal",
                "companyId": isCompany ? route.ownerId : "", "alertId": route.alertId, "channel": "ios"
            ])
            guard !Task.isCancelled, Auth.auth().currentUser?.uid == route.recipientUserId else { return }
            if let payload = result?["alert"] as? [String: Any] {
                alert = try? DripDropAlert.decodeInboxRecord(payload)
            }
            finishedLoading = true
        }
    }
}
