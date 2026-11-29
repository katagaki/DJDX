//
//  NewClearsCard.swift
//  DJDX
//
//  Created on 2026/02/17.
//

import SwiftUI

struct NewClearsCard: View {
    @Binding var newClears: [NewClearEntry]

    var body: some View {
        VStack(alignment: .leading, spacing: 4.0) {
            if newClears.isEmpty {
                Text(verbatim: "0")
                    .fontWidth(.standard)
                    .foregroundStyle(.secondary)
                    .scaledFont(size: 20.0, relativeTo: .title3) { .scoreline(size: $0) }
                    .dynamicTypeSize(...DynamicTypeSize.accessibility1)
            } else {
                Text("\(newClears.count)")
                    .fontWidth(.standard)
                    .foregroundStyle(.primary)
                    .scaledFont(size: 20.0, relativeTo: .title3) { .scoreline(size: $0) }
                    .dynamicTypeSize(...DynamicTypeSize.accessibility1)
            }
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct NewClearEntry: Identifiable, Hashable, IIDXNewEntry {
    let id = UUID()
    let songRecord: IIDXSongRecord
    let level: IIDXLevel
    let score: IIDXLevelScore
    let previousClearType: String
}
