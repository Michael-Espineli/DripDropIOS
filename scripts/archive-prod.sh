#!/bin/bash
set -euo pipefail

project_dir=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)
archive_timestamp=$(date '+%Y-%m-%d %H-%M-%S')
archive_path="$HOME/Library/Developer/Xcode/Archives/${archive_timestamp%% *}/DripDrop Prod $archive_timestamp.xcarchive"
if [[ $# -gt 0 ]]; then
    archive_path=$1
    shift
fi

# Build Firestore from source so its symbols are included in the app's dSYM.
# Firebase 10.29.0 omits the Firestore privacy bundle in source builds.
# The pinned gRPC source needs this compatibility flag with current Clang.
export FIREBASE_SOURCE_FIRESTORE=1
exec xcodebuild archive \
    -workspace "$project_dir/DripDropRelease.xcworkspace" \
    -scheme 'DripDrop Prod' \
    -destination 'generic/platform=iOS' \
    -archivePath "$archive_path" \
    -disableAutomaticPackageResolution \
    'INCLUDED_SOURCE_FILE_NAMES=$(inherited) FirestoreSourcePrivacy.bundle' \
    'OTHER_CPLUSPLUSFLAGS=$(inherited) -Wno-missing-template-arg-list-after-template-kw' \
    "$@"
