#!/usr/bin/env python3
"""Exercise the native planned-route model and editor selection against legacy data."""

from pathlib import Path
import subprocess
import tempfile


root = Path(__file__).resolve().parents[1] / "DripDrop"


def block(path, marker):
    source = (root / path).read_text()
    start = source.index(marker)
    opening = source.index("{", start)
    depth = 1
    end = opening + 1
    while depth:
        depth += (source[end] == "{") - (source[end] == "}")
        end += 1
    return source[start:end]


source = r'''
import Foundation
enum DaysOfWeek: String, Codable { case monday = "Monday" }
enum LaborContractFrequency: String, Codable { case weekly = "Weekly" }
enum PayrollSystemSourceIds { static let recurringServiceStop = "recurring" }
struct Address: Codable, Hashable {}
struct CompanyUser { var id: String; var userId: String }
extension String { var isBlank: Bool { trimmingCharacters(in: .whitespacesAndNewlines).isEmpty } }
'''
source += "\n" + block("Modules/Route/Logic/RecurringRouteManager.swift", "struct recurringRouteOrder:")
source += "\n" + block("Resources/DataService/Protocol/Routes/RecurringRoute+DS+Extension.swift", "struct RecurringRoute:")
source += "\n" + block("Resources/DataService/Protocol/ServiceStop/RecurringServiceStop+DS+Extension.swift", "struct RecurringServiceStop:")
source += r'''
final class Editor {
    var companyUsers: [CompanyUser] = []
    var recurringRoutes: [RecurringRoute] = []
    var recurringStops: [RecurringServiceStop] = []
    var newRouteId = ""
    var showCustomerPicker = false
    var showCustomerSheet = false
    var newRouteRecurringStops: [RecurringServiceStop] = []
    var newSelectedDay = DaysOfWeek.monday
    var editorTechnicianId = ""
    var startDate = Date()
    var endDate = Date()
    var noEndDate = true
    var standardFrequencyType = LaborContractFrequency.weekly
    var editorRouteConflict = false
    var currentSelectedRoute: RecurringRoute?
    var description = ""
    var editorOriginalStopIds = Set<String>()
    var unavailableEditorStopCount = 0
    var isSearching = false
    func visibleOrders(for route: RecurringRoute) -> [recurringRouteOrder] { route.membershipOrder }
    func technicianName(for route: RecurringRoute) -> String { route.tech }
'''
for marker in (
    "func visibleRoutes(", "func stop(for recurringServiceStopId:", "func orderedStops(",
    "func beginRouteEditor(", "func technicianId(", "func checkEditorAssignment(", "private func loadEditorRoute(",
):
    source += "\n" + block("Modules/Route/RouteBoardViewModel.swift", marker)
source += r'''
}

let decoder = JSONDecoder()
let route = try decoder.decode(RecurringRoute.self, from: Data("""
{"id":"selected","techId":"user","tech":"Tech","day":"Monday","description":"Selected route",
 "order":[],"recurringRouteOrder":[{"order":"2","recurringServiceStopId":"second"},
 {"order":1,"recurringServiceStopId":"first"}],"rssIds":["first","legacy"]}
""".utf8))
let sibling = RecurringRoute(id: "sibling", tech: "Tech", techId: "employee", day: .monday, order: [], description: "")
let user = CompanyUser(id: "employee", userId: "user")
func makeStop(_ id: String) throws -> RecurringServiceStop {
    try decoder.decode(RecurringServiceStop.self, from: Data("""
    {"id":"\(id)","customerId":"customer","customerName":"Customer","address":{},
     "techId":"different-assignment","day":"Monday","frequency":"Weekly","startDate":0,
     "serviceLocationId":"site","estimatedTime":null}
    """.utf8))
}
let editor = Editor()
editor.companyUsers = [user]
editor.recurringRoutes = [sibling, route]
editor.recurringStops = try ["unscheduled", "legacy", "first", "second"].map(makeStop)
precondition(editor.visibleRoutes(for: .monday).map(\.id) == ["selected", "sibling"])
precondition(route.membershipOrder.map(\.recurringServiceStopId) == ["first", "second", "legacy"])
editor.beginRouteEditor(day: .monday, technician: user, route: route)
editor.checkEditorAssignment()
precondition(editor.currentSelectedRoute?.id == "selected")
precondition(editor.description == "Selected route")
precondition(editor.newRouteRecurringStops.map(\.id) == ["first", "second", "legacy"])
precondition(editor.newRouteRecurringStops.allSatisfy { $0.estimatedTime == 15 })
precondition(editor.editorTechnicianId == "user")
editor.beginRouteEditor(day: .monday, technician: user, route: nil)
precondition(editor.currentSelectedRoute == nil && editor.editorRouteConflict && editor.newRouteRecurringStops.isEmpty)
print("Passed 8 native planned-route editor checks")
'''

with tempfile.TemporaryDirectory(prefix="dripdrop-planned-route-editor-") as directory:
    fixture = Path(directory) / "main.swift"
    binary = Path(directory) / "checks"
    fixture.write_text(source)
    subprocess.run(["swiftc", "-module-cache-path", str(Path(directory) / "modules"), str(fixture), "-o", str(binary)], check=True)
    subprocess.run([str(binary)], check=True)
