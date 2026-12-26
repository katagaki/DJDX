import Foundation
import SwiftUI
import UIKit

enum DDRVersion: Int, Codable, CaseIterable {
    case world = 1

    var slug: String {
        switch self {
        case .world: "ddrworld"
        }
    }

    var marketingName: String {
        switch self {
        case .world: "DDR WORLD"
        }
    }

    static var supportedVersions: [DDRVersion] {
        [.world]
    }

    var color: Color {
        switch self {
        case .world: Color(red: 60 / 255, green: 200 / 255, blue: 90 / 255)
        }
    }

    func loginPageRedirectURL() -> URL {
        URL(string: "https://p.eagate.573.jp/gate/p/login.html?path=" +
            "https%3A%2F%2Fp.eagate.573.jp%2Fgame%2Fddr%2F\(slug)%2Fplaydata%2F" +
            "music_data_single.html%3Foffset%3D0%26filter%3D0%26display%3Dscore")!
    }

    func profilePageURL() -> URL {
        URL(string: "https://p.eagate.573.jp/game/ddr/\(slug)/playdata/index.html")!
    }

    func errorPageURL() -> URL {
        URL(string: "https://p.eagate.573.jp/game/ddr/\(slug)/error/")!
    }

    func bemaniWikiNewSongsPageURL() -> URL {
        URL(string: """
https://bemaniwiki.com/?DanceDanceRevolution+WORLD/%E6%96%B0%E6%9B%B2%E3%83%AA%E3%82%B9%E3%83%88
""")!
    }

    func bemaniWikiOldSongsPageURL() -> URL {
        URL(string: """
https://bemaniwiki.com/?DanceDanceRevolution+WORLD/%E6%97%A7%E6%9B%B2%E3%83%AA%E3%82%B9%E3%83%88
""")!
    }

    static let worldVersionNumber = 20
}
