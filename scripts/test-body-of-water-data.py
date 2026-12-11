#!/usr/bin/env python3
"""Exercise the production body-of-water model with legacy Firestore record shapes."""
from pathlib import Path
import subprocess
import tempfile

root = Path(__file__).resolve().parents[1] / 'DripDrop' / 'Modules'
source = (root / 'BodiesOfWater/New Group/BodyOfWaterManager.swift').read_text()
model = source[source.index('struct BodyOfWater:'):source.index('struct BodyOfWaterHistory:')]
images = (root / 'Photos/DripDropImage.swift').read_text()
image_model = images[images.index('struct DripDropStoredImage:'):]
survey = (root / 'Jobs/View/Estimates/FieldSurveyDetails.swift').read_text()
survey_models = survey[survey.index('enum FieldSurveyAnswer:'):survey.index('struct FieldSurveyEquipmentAudit:')]

checks = r'''
func storedPool(_ status: [String: Any]) -> [String: Any] {
    ["id": "pool", "name": "Main Pool", "gallons": "16000", "material": "Plaster",
     "customerId": "customer", "serviceLocationId": "location"].merging(status) { _, new in new }
}

let cases: [([String: Any], Bool)] = [
    ([:], true),
    (["isActive": NSNull()], true),
    (["active": false], false),
    (["isActive": false, "active": true], false),
    (["isActive": true, "active": false], true),
    (["isActive": " No "], false),
    (["isActive": 0], false),
    (["isActive": "", "active": "0"], false),
]

let snapshot = try JSONSerialization.data(withJSONObject: cases.map { storedPool($0.0) })
let bodies = try JSONDecoder().decode([BodyOfWater].self, from: snapshot)
precondition(bodies.map(\.isActive) == cases.map { $0.1 }, "The mixed location list must keep both current and legacy statuses.")
for body in bodies {
    precondition(body.id == "pool" && body.serviceLocationId == "location")
    let data = try JSONSerialization.jsonObject(with: JSONEncoder().encode(body)) as! [String: Any]
    precondition(data["isActive"] as? Bool == body.isActive && data["active"] == nil)
}

let detailData = try JSONSerialization.data(withJSONObject: storedPool([
    "isActive": false,
    "lastFilled": 0,
    "photoUrls": [["id": "image", "description": "Pool", "imageURL": "images/pool.jpg"]],
    "fieldSurveyProfile": ["kind": "Pool", "features": [:]],
]))
let detail = try JSONDecoder().decode(BodyOfWater.self, from: detailData)
precondition(detail.lastFilled == Date(timeIntervalSinceReferenceDate: 0))
precondition(detail.photoUrls?.first?.id == "image" && detail.fieldSurveyProfile?.kind == .pool)
print("\(cases.count) status cases passed for the iOS location list and single-record decoding.")
'''

with tempfile.TemporaryDirectory(prefix='dripdrop-body-of-water-') as directory:
    fixture = Path(directory) / 'main.swift'
    fixture.write_text('import Foundation\n' + model + image_model + survey_models + checks)
    subprocess.run(['swift', '-module-cache-path', '/private/tmp/dripdrop-body-of-water-modules', str(fixture)], check=True)
