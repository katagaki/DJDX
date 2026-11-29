//
//  NewDJLevelsCard.swift
//  DJDX
//
//  Created on 2026/03/12.
//

import SwiftUI

struct NewDJLevelsCard: View {
    @Binding var newDJLevels: [NewDJLevelEntry]

    var body: some View {
        VStack(alignment: .leading, spacing: 4.0) {
            if newDJLevels.isEmpty {
                Text(verbatim: "0")
                    .fontWidth(.standard)
                    .foregroundStyle(.secondary)
                    .scaledFont(size: 20.0, relativeTo: .title3) { .scoreline(size: $0) }
                    .dynamicTypeSize(...DynamicTypeSize.accessibility1)
            } else {
                Text("\(newDJLevels.count)")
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

struct NewDJLevelEntry: Identifiable, Hashable, IIDXNewEntry {
    let id = UUID()
    let songRecord: IIDXSongRecord
    let level: IIDXLevel
    let score: IIDXLevelScore
}
