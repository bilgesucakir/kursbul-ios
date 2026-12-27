import KursbulKit
import MapKit
import SwiftUI

/// The exact place of a location: the pin stands in the middle and the map moves under it (web `MapPicker.vue`).
struct PinPicker: View {
    let provider: ProviderSummary
    let start: CLLocationCoordinate2D?
    /// The centre of the chosen district, when there is no pin yet.
    let district: CLLocationCoordinate2D?
    let address: GeocodeRequest?
    let onChoose: (CLLocationCoordinate2D) -> Void
    @Environment(AppModel.self) private var appModel
    @Environment(\.dismiss) private var dismiss
    @State private var position = MapCameraPosition.automatic
    @State private var middle: CLLocationCoordinate2D?
    @State private var candidates: [GeocodeCandidate] = []
    @State private var notFound = false
    @State private var runner = ActionRunner()

    private static let turkey = CLLocationCoordinate2D(latitude: 39.0, longitude: 35.0)

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                Map(position: $position)
                    .onMapCameraChange(frequency: .onEnd) { middle = $0.region.center }
                    .overlay {
                        Image(systemName: "mappin").font(.system(size: 40, weight: .bold)).foregroundStyle(KursbulColor.action)
                            .alignmentGuide(VerticalAlignment.center) { $0[.bottom] }
                            .allowsHitTesting(false).accessibilityHidden(true)
                    }
                VStack(spacing: KursbulSpacing.s2) {
                    TransitCredit(isShown: !candidates.isEmpty)
                    if notFound { Text("loc.notFound").font(KursbulFont.small).foregroundStyle(KursbulColor.muted) }
                    if candidates.count > 1 {
                        Menu("loc.candidates") {
                            ForEach(Array(candidates.enumerated()), id: \.offset) { _, c in Button(c.label ?? "") { move(to: c) } }
                        }
                        .frame(minHeight: KursbulSpacing.tapTarget)
                    } else if address != nil {
                        Button("loc.geocode") { Task { await find() } }.disabled(runner.isBusy).frame(minHeight: KursbulSpacing.tapTarget)
                    }
                    Button { if let middle { onChoose(middle); dismiss() } } label: {
                        Text("loc.usePin").font(KursbulFont.button).frame(maxWidth: .infinity, minHeight: KursbulSpacing.s6)
                    }
                    .filledStyle()
                    .disabled(middle == nil)
                }
                .padding()
                .background(KursbulColor.surface)
            }
            .navigationTitle("loc.pick")
            .navigationBarTitleDisplayMode(.inline)
            .navyBar()
            .toolbar { CloseToolbarItem() }
            .actionAlert(runner)
        }
        .task {
            if let start { position = camera(start, 0.004); return }
            position = camera(district ?? Self.turkey, district == nil ? 12 : 0.06)
            if address != nil { await find() }
        }
    }

    private func find() async {
        guard let address else { return }
        await runner.run {
            candidates = try await appModel.api.send(LocationEndpoints.geocode(providerId: provider.id, address)).candidates ?? []
            notFound = candidates.isEmpty
            if let first = candidates.first { move(to: first) }
        }
    }

    private func move(to place: GeocodeCandidate) {
        withAnimation { position = camera(CLLocationCoordinate2D(latitude: place.lat, longitude: place.lng), 0.004) }
    }

    private func camera(_ centre: CLLocationCoordinate2D, _ span: Double) -> MapCameraPosition {
        .region(MKCoordinateRegion(center: centre, span: MKCoordinateSpan(latitudeDelta: span, longitudeDelta: span)))
    }
}
