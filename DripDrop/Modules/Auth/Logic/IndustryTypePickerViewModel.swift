//
//  IndustryTypePickerViewModel.swift
//  DripDrop
//
//  Created by Michael Espineli on 7/10/24.
//

import Foundation
import CoreLocation
import MapKit
import Contacts
@MainActor
final class IndustryTypePickerViewModel:ObservableObject{
    let dataService:any ProductionDataServiceProtocol
    init(dataService:any ProductionDataServiceProtocol){
        self.dataService = dataService
    }
    @Published var industryTypes:[String] = ["Pool Cleaning","Green To Blue","Filter Cleaning","Salt Cell Cleaning","Leak Detection","Pool Building","Commercial","Residential"]
    @Published var selectedIndustryTypes:[String] = []
    @Published var selectedIndustry:String? = nil //Developer I dont think I used it
    @Published var selectedZipCodes:[String] = []
    @Published var commonZipCodes:[String] = []

    @Published var zipCode:String = ""
    @Published private(set) var coordinates: CLLocationCoordinate2D? = nil
    @Published private(set) var placemark: CLPlacemark? = nil

    private var enteredZipCode: String {
        zipCode.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var canAddZip: Bool {
        enteredZipCode.utf8.count == 5 &&
        enteredZipCode.utf8.allSatisfy { (48...57).contains($0) } &&
        !selectedZipCodes.contains(enteredZipCode)
    }

    func getCityFromZip() async throws {
        placemark = nil
        guard canAddZip else { return }
        let requestedZip = enteredZipCode
        let locations = try await CLGeocoder().geocodeAddressString(requestedZip)
        guard !Task.isCancelled, enteredZipCode == requestedZip else { return }
        placemark = locations.first
    }

    func addZipToList() async throws {
        guard canAddZip else { return }
        let zip = enteredZipCode
        selectedZipCodes.append(zip)
        if !commonZipCodes.contains(zip) {
            commonZipCodes.append(zip)
        }
        zipCode = ""
        placemark = nil
    }
}
