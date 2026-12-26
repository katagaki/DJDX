//
//  PolarisChordNewEntries.swift
//  DJDX
//

import Foundation

struct PolarisChordNewClearEntry: Identifiable, Hashable {
    let id = UUID()
    let songTitle: String
    let level: String
    let difficulty: PolarisChordDifficulty
    let clearType: String
    let previousClearType: String
}

struct PolarisChordNewHighScoreEntry: Identifiable, Hashable {
    let id = UUID()
    let songTitle: String
    let level: String
    let difficulty: PolarisChordDifficulty
    let newScore: Int
    let previousScore: Int
    let newGrade: String
    let previousGrade: String
}

struct PolarisChordNewGradeEntry: Identifiable, Hashable {
    let id = UUID()
    let songTitle: String
    let level: String
    let difficulty: PolarisChordDifficulty
    let grade: String
    let previousGrade: String
}
