//
//  SDVXNewEntries.swift
//  DJDX
//

import Foundation

struct SDVXNewClearEntry: Identifiable, Hashable {
    let id = UUID()
    let songTitle: String
    let level: String
    let difficulty: SDVXDifficulty
    let clearType: String
    let previousClearType: String
}

struct SDVXNewHighScoreEntry: Identifiable, Hashable {
    let id = UUID()
    let songTitle: String
    let level: String
    let difficulty: SDVXDifficulty
    let newScore: Int
    let previousScore: Int
    let newGrade: String
    let previousGrade: String
}

struct SDVXNewGradeEntry: Identifiable, Hashable {
    let id = UUID()
    let songTitle: String
    let level: String
    let difficulty: SDVXDifficulty
    let grade: String
    let previousGrade: String
}
