#!/usr/bin/env python3
"""Check the native vendor item model against the shared catalog format."""

from pathlib import Path
import subprocess
import tempfile


root = Path(__file__).resolve().parents[1] / "DripDrop"


def declaration(source, prefix):
    start = source.index(prefix)
    end = source.index("\n}", start) + 2
    return source[start:end]


enums = (root / "Resources/ListOfEnum.swift").read_text()
model = (root / "Resources/Models.swift").read_text()
declarations = [
    declaration(enums, "enum UnitOfMeasurment:"),
    declaration(enums, "enum DataBaseItemCategory:"),
    declaration(model, "struct DataBaseItem:"),
]

checks = """
let fixture: [String: Any] = [
    "id": "vendor", "name": "Vendor part", "rate": 7419,
    "storeName": "Supplier", "venderId": "supplier", "category": "Parts",
    "description": "", "dateUpdated": 0, "sku": "PART", "billable": true,
    "color": "", "size": "", "UOM": "Unit"
]
let labels = ["Bushing", "Vacuum", "Écumoire / 2½ in.", "  Custom Label  ", ""]
let records = labels.map { label in
    fixture.merging(["subCategory": label]) { _, replacement in replacement }
} + [fixture, fixture.merging(["subCategory": NSNull()]) { _, replacement in replacement }]
let decoder = JSONDecoder()
let encoder = JSONEncoder()
let catalog = try decoder.decode([DataBaseItem].self, from: JSONSerialization.data(withJSONObject: records))
precondition(catalog.map(\\.subCategory) == labels.map(Optional.some) + [nil, nil])
for (index, item) in catalog.enumerated() {
    let data = try encoder.encode(item)
    let saved = try JSONSerialization.jsonObject(with: data) as! [String: Any]
    precondition(saved["subCategory"] as? String == item.subCategory)
    let decoded = try decoder.decode(DataBaseItem.self, from: data)
    precondition(decoded == catalog[index])
}
print("Seven vendor subcategory decoding and round-trip checks passed.")
"""

with tempfile.TemporaryDirectory(prefix="dripdrop-vendor-subcategories-") as directory:
    swift = Path(directory) / "main.swift"
    swift.write_text("\n\n".join(["import Foundation", *declarations, checks]))
    subprocess.run(
        ["swift", "-module-cache-path", str(swift.parent / "modules"), str(swift)],
        check=True,
    )
