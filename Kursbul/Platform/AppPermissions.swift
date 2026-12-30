import CoreLocation
import Foundation
import SwiftUI
import UserNotifications

/// The phone's approximate place, read only when the person asks for courses nearby. Never stored, never logged.
@MainActor
final class DeviceLocation: NSObject {
    static let shared = DeviceLocation()

    enum Answer: Equatable {
        case found(latitude: Double, longitude: Double)
        case denied
        /// Location is switched off for the whole phone.
        case off
        case failed
    }

    private let manager = CLLocationManager()
    private var permissionWaiters: [CheckedContinuation<Void, Never>] = []
    private var placeWaiters: [CheckedContinuation<Answer, Never>] = []

    override private init() {
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyReduced
    }

    var isUndecided: Bool { manager.authorizationStatus == .notDetermined }

    func askPermission() async {
        guard isUndecided else { return }
        await withCheckedContinuation { waiter in
            permissionWaiters.append(waiter)
            manager.requestWhenInUseAuthorization()
        }
    }

    func current() async -> Answer {
        // Reads a setting of the system, which can take a moment: not on the main thread.
        guard await Task.detached(operation: { CLLocationManager.locationServicesEnabled() }).value else { return .off }
        await askPermission()
        guard [.authorizedWhenInUse, .authorizedAlways].contains(manager.authorizationStatus) else { return .denied }
        // The system can stay silent for long; the person gets an answer in any case.
        let patience = Task {
            try await Task.sleep(for: .seconds(15))
            answer(.failed)
        }
        defer { patience.cancel() }
        return await withCheckedContinuation { waiter in
            placeWaiters.append(waiter)
            if placeWaiters.count == 1 { manager.requestLocation() }
        }
    }

    private func answer(_ place: Answer) {
        let waiting = placeWaiters
        placeWaiters = []
        waiting.forEach { $0.resume(returning: place) }
    }
}

// The manager is made on the main thread, so it answers there.
extension DeviceLocation: CLLocationManagerDelegate {
    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        guard manager.authorizationStatus != .notDetermined else { return }
        MainActor.assumeIsolated {
            let waiting = permissionWaiters
            permissionWaiters = []
            waiting.forEach { $0.resume() }
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let place = locations.last?.coordinate else { return }
        MainActor.assumeIsolated { answer(.found(latitude: place.latitude, longitude: place.longitude)) }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: any Error) {
        MainActor.assumeIsolated { answer(.failed) }
    }
}

extension DeviceLocation.Answer {
    /// What to tell the person when there is no place.
    var note: LocalizedStringKey? {
        switch self {
        case .found: nil
        case .denied: "place.denied"
        case .off: "place.off"
        case .failed: "place.failed"
        }
    }
}

/// The two questions a user gets once on this phone, right after sign-in (owner, 2026-12-27): the place, then notifications.
/// Only "was asked" is kept.
@MainActor
enum AppPermissions {
    static func askOnce(_ store: UserDefaults = .standard) async {
        if !store.bool(forKey: "permission.location.asked"), DeviceLocation.shared.isUndecided {
            store.set(true, forKey: "permission.location.asked")
            await DeviceLocation.shared.askPermission()
        }
        await askNotifications(store)
    }

    /// The only question on the Kurum side.
    static func askNotifications(_ store: UserDefaults = .standard) async {
        guard !store.bool(forKey: "permission.notifications.asked") else { return }
        store.set(true, forKey: "permission.notifications.asked")
        // iOS shows the question only when it was never answered.
        _ = try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .badge, .sound])
    }
}
