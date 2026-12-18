//
//  ContactInfo.swift
//  DripDrop
//
//  Created by Michael Espineli on 6/30/24.
//

import SwiftUI

struct ContactInfo: View {
    let contact: Contact

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(contact.name.isEmpty ? "Unnamed Contact" : contact.name)
                .font(.subheadline.weight(.semibold))

            if !contact.phoneNumber.isEmpty {
                Label(contact.phoneNumber, systemImage: "phone")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }

            if !contact.email.isEmpty {
                Label(contact.email, systemImage: "envelope")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }

            if let notes = contact.notes, !notes.isEmpty {
                Label(notes, systemImage: "note.text")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
