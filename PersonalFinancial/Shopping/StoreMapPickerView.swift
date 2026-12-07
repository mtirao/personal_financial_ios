import CoreLocation
import MapKit
import SwiftUI

struct PickedStoreLocation: Equatable, Sendable {
    let name: String?
    let address: String
    let latitude: Double
    let longitude: Double
}

/// Native Apple MapKit store picker (iOS 17+ & macOS 14+):
/// search by store name or address via `MKLocalSearch`, or tap anywhere on the map
/// to drop a pin and reverse-geocode the street address.
struct StoreMapPickerView: View {
    @Environment(\.dismiss) private var dismiss

    let initialName: String
    let initialLatitude: Double?
    let initialLongitude: Double?
    let onSelect: (PickedStoreLocation) -> Void

    @State private var searchQuery = ""
    @State private var searchResults: [SearchResult] = []
    @State private var isSearching = false
    @State private var cameraPosition: MapCameraPosition
    @State private var pinCoordinate: CLLocationCoordinate2D?
    @State private var resolvedAddress: String = ""
    @State private var resolvedPlaceName: String?
    @State private var isGeocoding = false

    struct SearchResult: Identifiable, Sendable {
        let id = UUID()
        let title: String
        let address: String
        let latitude: Double
        let longitude: Double
    }

    init(
        initialName: String = "",
        initialLatitude: Double? = nil,
        initialLongitude: Double? = nil,
        onSelect: @escaping (PickedStoreLocation) -> Void
    ) {
        self.initialName = initialName
        self.initialLatitude = initialLatitude
        self.initialLongitude = initialLongitude
        self.onSelect = onSelect
        if let lat = initialLatitude, let lon = initialLongitude {
            let coord = CLLocationCoordinate2D(latitude: lat, longitude: lon)
            _pinCoordinate = State(initialValue: coord)
            _cameraPosition = State(
                initialValue: .region(
                    MKCoordinateRegion(
                        center: coord,
                        span: MKCoordinateSpan(latitudeDelta: 0.015, longitudeDelta: 0.015)
                    )
                )
            )
        } else {
            _cameraPosition = State(initialValue: .automatic)
        }
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                HStack(spacing: 8) {
                    Image(systemName: "magnifyingglass")
                        .foregroundStyle(.secondary)
                    TextField("Search store or address (e.g. Walmart)", text: $searchQuery)
                        .textFieldStyle(.plain)
                        .onSubmit { Task { await runSearch() } }
                    if isSearching {
                        ProgressView().controlSize(.small)
                    } else if !searchQuery.isEmpty {
                        Button("Search") { Task { await runSearch() } }
                            .font(.subheadline.weight(.semibold))
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 10)
                .background(Color.secondarySystemBackground, in: RoundedRectangle(cornerRadius: 10))
                .padding(.horizontal)
                .padding(.vertical, 8)

                if !searchResults.isEmpty {
                    List(searchResults) { result in
                        Button {
                            selectSearchResult(result)
                        } label: {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(result.title).font(.body.weight(.medium))
                                if !result.address.isEmpty {
                                    Text(result.address)
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                            }
                        }
                        .buttonStyle(.plain)
                    }
                    .listStyle(.plain)
                    .frame(maxHeight: 200)
                }

                MapReader { proxy in
                    Map(position: $cameraPosition) {
                        if let pinCoordinate {
                            Marker(resolvedPlaceName ?? (initialName.isEmpty ? "Store" : initialName), coordinate: pinCoordinate)
                                .tint(Color.brand)
                        }
                    }
                    .mapControls {
                        MapCompass()
                        MapScaleView()
                    }
                    .onTapGesture { screenPoint in
                        if let coord = proxy.convert(screenPoint, from: .local) {
                            pinCoordinate = coord
                            resolvedPlaceName = nil
                            Task { await reverseGeocode(coord) }
                        }
                    }
                }
                .frame(minHeight: 300, maxHeight: .infinity)

                VStack(alignment: .leading, spacing: 8) {
                    if let pinCoordinate {
                        HStack(alignment: .top, spacing: 8) {
                            Image(systemName: "mappin.circle.fill")
                                .foregroundStyle(Color.brand)
                            VStack(alignment: .leading, spacing: 2) {
                                if isGeocoding {
                                    Text("Looking up address…").font(.subheadline).foregroundStyle(.secondary)
                                } else {
                                    Text(resolvedAddress.isEmpty ? "Pinned location" : resolvedAddress)
                                        .font(.subheadline.weight(.medium))
                                }
                                Text(String(format: "%.5f, %.5f", pinCoordinate.latitude, pinCoordinate.longitude))
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                    .monospacedDigit()
                            }
                        }
                    } else {
                        Text("Search for a store above or tap anywhere on the map to place a pin.")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }

                    Button {
                        guard let pinCoordinate else { return }
                        onSelect(
                            PickedStoreLocation(
                                name: resolvedPlaceName,
                                address: resolvedAddress,
                                latitude: pinCoordinate.latitude,
                                longitude: pinCoordinate.longitude
                            )
                        )
                        dismiss()
                    } label: {
                        Text("Use This Location")
                    }
                    .buttonStyle(BrandButtonStyle())
                    .disabled(pinCoordinate == nil || isGeocoding)
                }
                .padding()
                .background(.bar)
            }
            .navigationTitle("Pick Store on Map")
            .inlineNavigationTitle()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
            .onAppear {
                if searchQuery.isEmpty && !initialName.isEmpty {
                    searchQuery = initialName
                }
                if let pinCoordinate, resolvedAddress.isEmpty {
                    Task { await reverseGeocode(pinCoordinate) }
                }
            }
        }
        #if os(macOS)
        .frame(minWidth: 540, minHeight: 540)
        #endif
    }

    private func runSearch() async {
        let trimmed = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        isSearching = true
        defer { isSearching = false }

        let request = MKLocalSearch.Request()
        request.naturalLanguageQuery = trimmed
        do {
            let response = try await MKLocalSearch(request: request).start()
            searchResults = response.mapItems.prefix(8).map { item in
                SearchResult(
                    title: item.name ?? trimmed,
                    address: Self.formatPlacemark(item.placemark),
                    latitude: item.placemark.coordinate.latitude,
                    longitude: item.placemark.coordinate.longitude
                )
            }
        } catch {
            searchResults = []
        }
    }

    private func selectSearchResult(_ result: SearchResult) {
        let coord = CLLocationCoordinate2D(latitude: result.latitude, longitude: result.longitude)
        pinCoordinate = coord
        resolvedPlaceName = result.title
        resolvedAddress = result.address
        searchResults = []
        withAnimation {
            cameraPosition = .region(
                MKCoordinateRegion(
                    center: coord,
                    span: MKCoordinateSpan(latitudeDelta: 0.01, longitudeDelta: 0.01)
                )
            )
        }
    }

    private func reverseGeocode(_ coordinate: CLLocationCoordinate2D) async {
        isGeocoding = true
        defer { isGeocoding = false }
        let geocoder = CLGeocoder()
        let location = CLLocation(latitude: coordinate.latitude, longitude: coordinate.longitude)
        if let placemark = try? await geocoder.reverseGeocodeLocation(location).first {
            resolvedAddress = Self.formatPlacemark(placemark)
        }
    }

    private static func formatPlacemark(_ p: CLPlacemark) -> String {
        let street = [p.subThoroughfare, p.thoroughfare].compactMap { $0 }.joined(separator: " ")
        let cityLine = [p.locality, p.administrativeArea, p.postalCode].compactMap { $0 }.joined(separator: " ")
        return [street, cityLine, p.country]
            .map { $0?.trimmingCharacters(in: .whitespacesAndNewlines) ?? "" }
            .filter { !$0.isEmpty }
            .joined(separator: ", ")
    }
}
