pub const EAGATE: &str = "https://p.eagate.573.jp";

pub mod palette {
    pub const RED: u32 = 0xFF3B30;
    pub const ORANGE: u32 = 0xFF9500;
    pub const YELLOW: u32 = 0xFFCC00;
    pub const GREEN: u32 = 0x34C759;
    pub const MINT: u32 = 0x00C7BE;
    pub const TEAL: u32 = 0x30B0C7;
    pub const CYAN: u32 = 0x32ADE6;
    pub const BLUE: u32 = 0x007AFF;
    pub const INDIGO: u32 = 0x5856D6;
    pub const PURPLE: u32 = 0xAF52DE;
    pub const PINK: u32 = 0xFF2D55;
    pub const GRAY: u32 = 0x8E8E93;
    pub const WHITE: u32 = 0xFFFFFF;
    pub const BLACK: u32 = 0x000000;
}
use palette::*;

#[derive(Clone, Copy, PartialEq, Eq, Hash, Debug)]
pub enum Game {
    IidxArcade,
    IidxInfinitas,
    SoundVoltex,
    PolarisChord,
    Ddr,
    Popn,
}

impl Game {
    pub const ALL: [Game; 6] = [
        Game::IidxArcade,
        Game::IidxInfinitas,
        Game::SoundVoltex,
        Game::PolarisChord,
        Game::Ddr,
        Game::Popn,
    ];

    pub fn id(self) -> i64 {
        match self {
            Game::IidxArcade => 0,
            Game::SoundVoltex => 1,
            Game::IidxInfinitas => 2,
            Game::PolarisChord => 3,
            Game::Ddr => 4,
            Game::Popn => 5,
        }
    }

    pub fn from_id(id: i64) -> Game {
        Game::ALL.into_iter().find(|game| game.id() == id).unwrap_or(Game::IidxArcade)
    }

    pub fn display_name(self) -> &'static str {
        match self {
            Game::IidxArcade => "beatmania IIDX",
            Game::IidxInfinitas => "beatmania IIDX INFINITAS",
            Game::SoundVoltex => "SOUND VOLTEX",
            Game::PolarisChord => "ポラリスコード",
            Game::Ddr => "DanceDanceRevolution",
            Game::Popn => "pop'n music",
        }
    }

    pub fn short_name(self) -> &'static str {
        match self {
            Game::IidxArcade => "IIDX",
            Game::IidxInfinitas => "INFINITAS",
            Game::SoundVoltex => "SDVX",
            Game::PolarisChord => "ぽらりこ",
            Game::Ddr => "DDR",
            Game::Popn => "pop'n",
        }
    }

    pub fn icon(self) -> &'static str {
        match self {
            Game::IidxArcade | Game::IidxInfinitas => "iidx",
            Game::SoundVoltex => "sdvx",
            Game::PolarisChord => "polaris",
            Game::Ddr => "ddr",
            Game::Popn => "popn",
        }
    }

    pub fn is_iidx(self) -> bool {
        matches!(self, Game::IidxArcade | Game::IidxInfinitas)
    }

    pub fn supports_tower(self) -> bool {
        self == Game::IidxArcade
    }

    pub fn filter_prefix(self) -> &'static str {
        match self {
            Game::IidxArcade => "ScoresView",
            Game::IidxInfinitas => "ScoresView.Infinitas",
            Game::SoundVoltex => "SDVXScoresView",
            Game::PolarisChord => "PolarisChordScoresView",
            Game::Ddr => "DDRScoresView",
            Game::Popn => "PopnScoresView",
        }
    }
}

#[derive(Clone, Copy, PartialEq, Eq, Hash, Debug)]
pub enum PlayType {
    Single,
    Double,
}

impl PlayType {
    pub fn value(self) -> &'static str {
        match self {
            PlayType::Single => "single",
            PlayType::Double => "double",
        }
    }

    pub fn from_value(value: &str) -> PlayType {
        if value == "double" { PlayType::Double } else { PlayType::Single }
    }

    pub fn code(self) -> &'static str {
        match self {
            PlayType::Single => "SP",
            PlayType::Double => "DP",
        }
    }
}

#[derive(Clone, Copy, PartialEq, Eq, Hash, Debug, PartialOrd, Ord)]
pub enum IidxLevel {
    Beginner,
    Normal,
    Hyper,
    Another,
    Leggendaria,
}

impl IidxLevel {
    pub const ALL: [IidxLevel; 5] = [
        IidxLevel::Beginner,
        IidxLevel::Normal,
        IidxLevel::Hyper,
        IidxLevel::Another,
        IidxLevel::Leggendaria,
    ];

    pub fn index(self) -> usize {
        self as usize
    }

    pub fn name(self) -> &'static str {
        match self {
            IidxLevel::Beginner => "BEGINNER",
            IidxLevel::Normal => "NORMAL",
            IidxLevel::Hyper => "HYPER",
            IidxLevel::Another => "ANOTHER",
            IidxLevel::Leggendaria => "LEGGENDARIA",
        }
    }

    pub fn column(self) -> &'static str {
        match self {
            IidxLevel::Beginner => "beginner",
            IidxLevel::Normal => "normal",
            IidxLevel::Hyper => "hyper",
            IidxLevel::Another => "another",
            IidxLevel::Leggendaria => "leggendaria",
        }
    }

    pub fn code(self) -> &'static str {
        &self.name()[..1]
    }

    pub fn from_name(name: &str) -> Option<IidxLevel> {
        IidxLevel::ALL.into_iter().find(|level| level.name() == name)
    }

    pub fn color(self) -> u32 {
        match self {
            IidxLevel::Beginner => GREEN,
            IidxLevel::Normal => BLUE,
            IidxLevel::Hyper => ORANGE,
            IidxLevel::Another => RED,
            IidxLevel::Leggendaria => PURPLE,
        }
    }
}

pub struct Metallic {
    pub highlight: u32,
    pub base: u32,
    pub shade: u32,
}

pub const IIDX_CLEAR_TYPES: [&str; 8] = [
    "FULLCOMBO CLEAR",
    "CLEAR",
    "EASY CLEAR",
    "ASSIST CLEAR",
    "HARD CLEAR",
    "EX HARD CLEAR",
    "FAILED",
    "NO PLAY",
];

pub const IIDX_CLEAR_ASCENDING: [&str; 8] = [
    "NO PLAY",
    "FAILED",
    "ASSIST CLEAR",
    "EASY CLEAR",
    "CLEAR",
    "HARD CLEAR",
    "EX HARD CLEAR",
    "FULLCOMBO CLEAR",
];

pub mod iidx {
    use super::*;

    pub fn clear_abbreviation(clear_type: &str) -> &'static str {
        match clear_type {
            "FULLCOMBO CLEAR" => "F-COMBO",
            "CLEAR" => "CLEAR",
            "EASY CLEAR" => "E-CLEAR",
            "ASSIST CLEAR" => "A-CLEAR",
            "HARD CLEAR" => "H-CLEAR",
            "EX HARD CLEAR" => "EXH-CLEAR",
            "FAILED" => "FAILED",
            _ => "NO PLAY",
        }
    }

    pub fn clear_sort_index(clear_type: &str) -> usize {
        IIDX_CLEAR_TYPES.iter().position(|value| *value == clear_type).unwrap_or(IIDX_CLEAR_TYPES.len())
    }

    pub fn clear_rank(clear_type: &str) -> usize {
        IIDX_CLEAR_ASCENDING.iter().position(|value| *value == clear_type).unwrap_or(0)
    }

    pub fn clear_color(clear_type: &str) -> u32 {
        match clear_type {
            "FULLCOMBO CLEAR" => 0x73D9FF,
            "CLEAR" => 0x4CD9FA,
            "EASY CLEAR" => 0xB2ED4C,
            "ASSIST CLEAR" => 0xB280FF,
            "HARD CLEAR" => 0xFF4752,
            "EX HARD CLEAR" => 0xFFD138,
            "FAILED" => 0xFA6645,
            _ => 0xA8ABB2,
        }
    }

    pub fn clear_metallic(clear_type: &str) -> Metallic {
        let (highlight, base, shade) = match clear_type {
            "FULLCOMBO CLEAR" => (0xFFFFFF, 0x73D9FF, 0x40B0F0),
            "FAILED" => (0xFFB899, 0xFA6645, 0xDB4024),
            "EASY CLEAR" => (0xEDFFBF, 0xB2ED4C, 0x80CC1F),
            "ASSIST CLEAR" => (0xE6D1FF, 0xB280FF, 0x854CEB),
            "CLEAR" => (0xD1FFFF, 0x4CD9FA, 0x1AA8E6),
            "HARD CLEAR" => (0xFFB8BD, 0xFF4752, 0xDB0F29),
            "EX HARD CLEAR" => (0xFFF7B8, 0xFFD138, 0xED8F0D),
            _ => (0xE6E8EB, 0xA8ABB2, 0x80828A),
        };
        Metallic { highlight, base, shade }
    }

    pub fn lamp_color(clear_type: &str, dark: bool) -> Option<u32> {
        match clear_type {
            "CLEAR" => Some(CYAN),
            "EASY CLEAR" => Some(GREEN),
            "ASSIST CLEAR" => Some(PURPLE),
            "HARD CLEAR" => Some(if dark { WHITE } else { GRAY }),
            "EX HARD CLEAR" => Some(ORANGE),
            "FAILED" => Some(RED),
            _ => None,
        }
    }

    pub const RAINBOW: [u32; 7] = [RED, ORANGE, YELLOW, GREEN, BLUE, INDIGO, PURPLE];

    pub const DJ_LEVELS_ASCENDING: [&str; 8] = ["F", "E", "D", "C", "B", "A", "AA", "AAA"];

    pub fn dj_level_rank(dj_level: &str) -> i32 {
        DJ_LEVELS_ASCENDING.iter().position(|value| *value == dj_level).map(|i| i as i32).unwrap_or(-1)
    }

    pub fn dj_level_color(dj_level: &str) -> u32 {
        match dj_level {
            "AAA" => 0xFFCC29,
            "AA" => 0x9EA6AD,
            "A" => 0x66E6CC,
            "B" => 0x52D6EB,
            "C" => 0x3DB2F5,
            "D" => 0x3D8FFA,
            "E" => 0x3370F5,
            "F" => 0x2957EB,
            _ => GRAY,
        }
    }

    pub fn dj_level_metallic(dj_level: &str) -> Metallic {
        let (highlight, base, shade) = match dj_level {
            "AAA" => (0xFFF59E, 0xFFCC29, 0xF58F00),
            "AA" => (0xFFFFFF, 0xD6DBE0, 0x9EA6AD),
            "A" => (0xCCFFF0, 0x66E6CC, 0x33C2AD),
            "B" => (0xC7FAFF, 0x52D6EB, 0x24ADD1),
            "C" => (0xBDEBFF, 0x3DB2F5, 0x1A85E0),
            "D" => (0xB2D6FF, 0x3D8FFA, 0x1A66E6),
            "E" => (0xA8C7FF, 0x3370F5, 0x144CDB),
            "F" => (0x9EB8FF, 0x2957EB, 0x0F33CC),
            _ => (GRAY, GRAY, GRAY),
        };
        Metallic { highlight, base, shade }
    }

    pub fn dj_level_for(score: i32, clear_type: &str, note_count: Option<i32>) -> &'static str {
        let Some(note_count) = note_count.filter(|count| *count > 0) else { return "---" };
        if clear_type == "NO PLAY" {
            return "---";
        }
        let ninths = score as f64 * 9.0 / (note_count as f64 * 2.0);
        match ninths {
            n if n >= 8.0 => "AAA",
            n if n >= 7.0 => "AA",
            n if n >= 6.0 => "A",
            n if n >= 5.0 => "B",
            n if n >= 4.0 => "C",
            n if n >= 3.0 => "D",
            n if n >= 2.0 => "E",
            _ => "F",
        }
    }

    pub const SCORE: u32 = 0x94EBF0;
    pub const SCORE_OUTLINE_DARK: u32 = 0x4799ED;
    pub const SCORE_OUTLINE_LIGHT: u32 = 0x216BD1;

    pub fn difficulty_hue_color(difficulty: i32) -> (f32, f32, f32) {
        let hue = (0.6 - 0.6 * (difficulty - 1) as f32 / 11.0).clamp(0.0, 1.0);
        (hue, 0.75, 0.9)
    }

    pub struct Version {
        pub number: i32,
        pub name: &'static str,
        pub light: u32,
        pub dark: u32,
    }

    pub const VERSIONS: [Version; 34] = [
        Version { number: 1, name: "1st&substream", light: 0x000000, dark: 0xC8C8C8 },
        Version { number: 2, name: "2nd style", light: 0xFED153, dark: 0xFED153 },
        Version { number: 3, name: "3rd style", light: 0xEB0389, dark: 0xF697D1 },
        Version { number: 4, name: "4th style", light: 0xE8161E, dark: 0xD53921 },
        Version { number: 5, name: "5th style", light: 0x133891, dark: 0xFE9114 },
        Version { number: 6, name: "6th style", light: 0xB4038F, dark: 0x978DBE },
        Version { number: 7, name: "7th style", light: 0x24292C, dark: 0x92A4AE },
        Version { number: 8, name: "8th style", light: 0xEE7F02, dark: 0xF3810F },
        Version { number: 9, name: "9th style", light: 0x231816, dark: 0x94C8F4 },
        Version { number: 10, name: "10th style", light: 0x082258, dark: 0xFF1B00 },
        Version { number: 11, name: "IIDX RED", light: 0xFF0000, dark: 0xFF0000 },
        Version { number: 12, name: "HAPPY SKY", light: 0x122274, dark: 0x5AE5FA },
        Version { number: 13, name: "DistorteD", light: 0x353B1B, dark: 0xEFF136 },
        Version { number: 14, name: "GOLD", light: 0xBF9127, dark: 0xCAA230 },
        Version { number: 15, name: "DJ TROOPERS", light: 0x874626, dark: 0xB97958 },
        Version { number: 16, name: "EMPRESS", light: 0xBB0736, dark: 0xFB218A },
        Version { number: 17, name: "SIRIUS", light: 0x0B1459, dark: 0x95E4F5 },
        Version { number: 18, name: "Resort Anthem", light: 0xD81905, dark: 0xFCF100 },
        Version { number: 19, name: "Lincle", light: 0x00B0EB, dark: 0x59C4F2 },
        Version { number: 20, name: "tricoro", light: 0x004495, dark: 0xFEF771 },
        Version { number: 21, name: "SPADA", light: 0xEA571D, dark: 0xFB7737 },
        Version { number: 22, name: "PENDUAL", light: 0x561026, dark: 0xF35FA4 },
        Version { number: 23, name: "copula", light: 0xFAA204, dark: 0xFEE844 },
        Version { number: 24, name: "SINOBUZ", light: 0x18252E, dark: 0x6D8698 },
        Version { number: 25, name: "CANNON BALLERS", light: 0x008643, dark: 0x00C364 },
        Version { number: 26, name: "Rootage", light: 0x5D1500, dark: 0xEAAC09 },
        Version { number: 27, name: "HEROIC VERSE", light: 0x5037C9, dark: 0xE080EC },
        Version { number: 28, name: "BISTROVER", light: 0x042192, dark: 0x70D6E9 },
        Version { number: 29, name: "CastHour", light: 0xEF4003, dark: 0xFEA559 },
        Version { number: 30, name: "RESIDENT", light: 0x002129, dark: 0x7F9EA6 },
        Version { number: 31, name: "EPOLIS", light: 0xB0A000, dark: 0xF0FE00 },
        Version { number: 32, name: "Pinky Crush", light: 0xF9578E, dark: 0xFF61B2 },
        Version { number: 33, name: "Sparkle Shower", light: 0x78BE14, dark: 0xBEF028 },
        Version { number: 34, name: "ZINRAI", light: 0x8A2BE2, dark: 0xC66DFF },
    ];

    pub const SUPPORTED: [i32; 4] = [34, 33, 32, 31];
    pub const CURRENT: i32 = 34;

    pub fn version(number: i32) -> &'static Version {
        VERSIONS.iter().find(|version| version.number == number).unwrap_or(&VERSIONS[33])
    }

    pub fn version_named(name: &str) -> Option<&'static Version> {
        VERSIONS.iter().find(|version| version.name == name || (version.number == 1 && name == "1st style"))
    }

    pub fn download_page_url(version: i32, style: &str) -> String {
        format!("{EAGATE}/game/2dx/{version}/djdata/score_download.html?style={style}")
    }

    pub fn login_redirect_url(version: i32, style: &str) -> String {
        format!(
            "{EAGATE}/gate/p/login.html?path=https%3A%2F%2Fp.eagate.573.jp%2Fgame%2F2dx%2F{version}%2Fdjdata%2Fscore_download.html%3Fstyle%3D{style}"
        )
    }

    pub fn error_page_url(version: i32) -> String {
        format!("{EAGATE}/game/2dx/{version}/error/error.html")
    }

    pub const INFINITAS_DOWNLOAD_PAGE: &str = "https://p.eagate.573.jp/game/infinitas/2/djdata/score_download.html";
    pub const INFINITAS_ERROR_PAGE: &str = "https://p.eagate.573.jp/game/infinitas/2/error/";

    pub fn infinitas_login_redirect_url(style: &str) -> String {
        format!(
            "{EAGATE}/gate/p/login.html?path=https%3A%2F%2Fp%2Eeagate%2E573%2Ejp%2Fgame%2Finfinitas%2F2%2Fdjdata%2Fscore%5Fdownload%2Ehtml%3Fplay%5Fstyle%3D{style}"
        )
    }
}

pub mod sdvx {
    use super::*;

    pub struct Version {
        pub number: i32,
        pub slug: &'static str,
        pub name: &'static str,
        pub light: u32,
        pub dark: u32,
    }

    pub const VERSIONS: [Version; 2] = [
        Version { number: 6, slug: "vi", name: "EXCEED GEAR", light: 0xDE317C, dark: 0xFF69B4 },
        Version { number: 7, slug: "vii", name: "NABLA", light: 0x7CA018, dark: 0xB2DE27 },
    ];

    pub fn version(number: i32) -> &'static Version {
        VERSIONS.iter().find(|version| version.number == number).unwrap_or(&VERSIONS[1])
    }

    pub fn download_page_url(slug: &str) -> String {
        format!("{EAGATE}/game/sdvx/{slug}/playdata/download/index.html?method=display")
    }

    pub fn login_redirect_url(slug: &str) -> String {
        format!(
            "{EAGATE}/gate/p/login.html?path=https%3A%2F%2Fp.eagate.573.jp%2Fgame%2Fsdvx%2F{slug}%2Fplaydata%2Fdownload%2Findex.html%3Fmethod%3Ddisplay"
        )
    }

    pub fn error_page_url(slug: &str) -> String {
        format!("{EAGATE}/game/sdvx/{slug}/error/index.html")
    }

    pub const DIFFICULTIES: [&str; 11] = [
        "NOVICE", "ADVANCED", "EXHAUST", "MAXIMUM", "INFINITE", "GRAVITY", "HEAVENLY", "VIVID", "EXCEED", "NABLA",
        "ULTIMATE",
    ];

    pub fn difficulty_abbreviation(difficulty: &str) -> &'static str {
        match difficulty {
            "NOVICE" => "NOV",
            "ADVANCED" => "ADV",
            "EXHAUST" => "EXH",
            "INFINITE" => "INF",
            "MAXIMUM" => "MXM",
            "GRAVITY" => "GRV",
            "HEAVENLY" => "HVN",
            "VIVID" => "VVD",
            "EXCEED" => "XCD",
            "NABLA" => "NBL",
            "ULTIMATE" => "ULT",
            _ => "---",
        }
    }

    pub fn difficulty_color(difficulty: &str) -> u32 {
        match difficulty {
            "NOVICE" => PURPLE,
            "ADVANCED" => 0xD9A800,
            "EXHAUST" => RED,
            "INFINITE" => PINK,
            "MAXIMUM" => GRAY,
            "GRAVITY" => ORANGE,
            "HEAVENLY" => CYAN,
            "VIVID" => 0xFF66B3,
            "EXCEED" => BLUE,
            "NABLA" => GREEN,
            "ULTIMATE" => 0x4D4D4D,
            _ => GRAY,
        }
    }

    pub const CLEAR_TYPES: [&str; 6] =
        ["PERFECT ULTIMATE CHAIN", "ULTIMATE CHAIN", "EXCESSIVE COMPLETE", "COMPLETE", "PLAYED", "NO PLAY"];

    pub fn clear_abbreviation(clear_type: &str) -> &'static str {
        match clear_type {
            "PERFECT ULTIMATE CHAIN" => "PUC",
            "ULTIMATE CHAIN" => "UC",
            "EXCESSIVE COMPLETE" => "EXC",
            "COMPLETE" => "COMP",
            "PLAYED" => "PLAY",
            _ => "NP",
        }
    }

    pub fn clear_sort_index(clear_type: &str) -> usize {
        CLEAR_TYPES.iter().position(|value| *value == clear_type).unwrap_or(CLEAR_TYPES.len())
    }

    pub fn clear_color(clear_type: &str) -> u32 {
        match clear_type {
            "PERFECT ULTIMATE CHAIN" | "ULTIMATE CHAIN" => PINK,
            "EXCESSIVE COMPLETE" => RED,
            "COMPLETE" => GREEN,
            _ => GRAY,
        }
    }

    pub const GRADES: [&str; 11] = ["S", "AAA+", "AAA", "AA+", "AA", "A+", "A", "B", "C", "D", "---"];

    pub fn grade_sort_index(grade: &str) -> usize {
        GRADES.iter().position(|value| *value == grade).unwrap_or(GRADES.len())
    }

    pub fn grade_color(grade: &str, dark: bool) -> u32 {
        match grade {
            "S" => if dark { WHITE } else { BLACK },
            "AAA+" => PINK,
            "AAA" => ORANGE,
            "AA+" => YELLOW,
            "AA" => GREEN,
            "A+" => MINT,
            "A" => TEAL,
            "B" => BLUE,
            "C" => INDIGO,
            "D" => RED,
            _ => GRAY,
        }
    }

    pub fn grade_for_score(score: i32) -> &'static str {
        match score {
            s if s >= 9_900_000 => "S",
            s if s >= 9_800_000 => "AAA+",
            s if s >= 9_700_000 => "AAA",
            s if s >= 9_500_000 => "AA+",
            s if s >= 9_300_000 => "AA",
            s if s >= 9_000_000 => "A+",
            s if s >= 8_700_000 => "A",
            s if s >= 7_500_000 => "B",
            s if s >= 6_500_000 => "C",
            s if s >= 1 => "D",
            _ => "---",
        }
    }

    pub const VOLFORCE_CHART_LIMIT: usize = 50;

    pub fn force(level: f64, score: i32, clear_type: &str) -> i32 {
        if level <= 0.0 || score <= 0 {
            return 0;
        }
        let capped = score.min(10_000_000);
        let grade = match grade_for_score(capped) {
            "S" => 105.0,
            "AAA+" => 102.0,
            "AAA" => 100.0,
            "AA+" => 97.0,
            "AA" => 94.0,
            "A+" => 91.0,
            "A" => 88.0,
            "B" => 85.0,
            "C" => 82.0,
            "D" => 80.0,
            _ => 0.0,
        };
        let lamp = match clear_type {
            "PERFECT ULTIMATE CHAIN" => 110.0,
            "ULTIMATE CHAIN" => 105.0,
            "EXCESSIVE COMPLETE" => 102.0,
            "COMPLETE" => 100.0,
            "PLAYED" => 50.0,
            _ => 0.0,
        };
        let value = level * capped as f64 * grade * lamp * 20.0 / 10_000_000.0 / 10_000.0;
        (value + 1e-9).floor() as i32
    }

    pub fn volforce_total(forces: impl Iterator<Item = i32>) -> f64 {
        super::top_sum(forces, VOLFORCE_CHART_LIMIT) as f64 / 1000.0
    }

    pub const SCORE_TOP: u32 = 0xB5C9E0;
    pub const SCORE_BOTTOM: u32 = 0xDBE8F5;
    pub const SCORE_OUTLINE: u32 = 0x1C3352;
    pub const GRADE_TOP: u32 = 0xEBD6A3;
    pub const GRADE_BOTTOM: u32 = 0xF0B81F;
    pub const GRADE_OUTLINE: u32 = 0x42290F;
}

pub mod popn {
    use super::*;

    pub const SLUG: &str = "popn29";
    pub const VERSION: i32 = 29;
    pub const MARKETING_NAME: &str = "High Cheers!!";
    pub const ACCENT_LIGHT: u32 = 0xF59614;
    pub const ACCENT_DARK: u32 = 0xFFBE3C;

    pub fn profile_page_url() -> String {
        format!("{EAGATE}/game/popn/{SLUG}/playdata/index.html")
    }

    pub fn login_redirect_url() -> String {
        format!(
            "{EAGATE}/gate/p/login.html?path=https%3A%2F%2Fp.eagate.573.jp%2Fgame%2Fpopn%2F{SLUG}%2Fplaydata%2Findex.html"
        )
    }

    pub fn error_page_prefix() -> String {
        format!("{EAGATE}/game/popn/{SLUG}/error/")
    }

    pub const DIFFICULTIES: [&str; 5] = ["でっかポップ君", "EASY", "NORMAL", "HYPER", "EX"];

    pub fn difficulty_from_label(label: &str) -> &'static str {
        match label.trim().to_uppercase().as_str() {
            "でっかポップ君" => "でっかポップ君",
            "EASY" | "LIGHT" => "EASY",
            "NORMAL" => "NORMAL",
            "HYPER" => "HYPER",
            "EX" => "EX",
            _ => "",
        }
    }

    pub fn difficulty_color(difficulty: &str) -> u32 {
        match difficulty {
            "EASY" => BLUE,
            "NORMAL" => GREEN,
            "HYPER" => ORANGE,
            "EX" => RED,
            _ => GRAY,
        }
    }

    pub const CLEAR_TYPES: [&str; 7] =
        ["PERFECT", "FULL COMBO", "CLEAR", "EASY CLEAR", "ASSIST CLEAR", "FAILED", "NO PLAY"];

    pub fn clear_abbreviation(clear_type: &str) -> &'static str {
        match clear_type {
            "PERFECT" => "PFT",
            "FULL COMBO" => "FC",
            "CLEAR" => "CLR",
            "EASY CLEAR" => "EC",
            "ASSIST CLEAR" => "AC",
            "FAILED" => "FAIL",
            _ => "NP",
        }
    }

    pub fn clear_sort_index(clear_type: &str) -> usize {
        CLEAR_TYPES.iter().position(|value| *value == clear_type).unwrap_or(CLEAR_TYPES.len())
    }

    pub fn clear_color(clear_type: &str) -> u32 {
        match clear_type {
            "PERFECT" => YELLOW,
            "FULL COMBO" => CYAN,
            "CLEAR" => ORANGE,
            "EASY CLEAR" => GREEN,
            "ASSIST CLEAR" => PURPLE,
            "FAILED" => RED,
            _ => GRAY,
        }
    }

    const MEDALS: [(&str, &str, &str); 12] = [
        ("a", "PERFECT", ""),
        ("b", "FULL COMBO", "★"),
        ("c", "FULL COMBO", "◆"),
        ("d", "FULL COMBO", "●"),
        ("e", "CLEAR", "★"),
        ("f", "CLEAR", "◆"),
        ("g", "CLEAR", "●"),
        ("k", "EASY CLEAR", ""),
        ("l", "ASSIST CLEAR", ""),
        ("h", "FAILED", "★"),
        ("i", "FAILED", "◆"),
        ("j", "FAILED", "●"),
    ];

    pub fn medal_code(code: &str) -> &'static str {
        let code = code.to_lowercase();
        MEDALS.iter().find(|medal| medal.0 == code).map(|medal| medal.0).unwrap_or("none")
    }

    pub fn medal_clear_type(code: &str) -> &'static str {
        MEDALS.iter().find(|medal| medal.0 == code).map(|medal| medal.1).unwrap_or("NO PLAY")
    }

    pub fn medal_abbreviation(code: &str) -> String {
        let shape = MEDALS.iter().find(|medal| medal.0 == code).map(|medal| medal.2).unwrap_or("");
        format!("{}{shape}", clear_abbreviation(medal_clear_type(code)))
    }

    pub fn medal_sort_index(code: &str) -> usize {
        MEDALS.iter().position(|medal| medal.0 == code).unwrap_or(MEDALS.len())
    }

    pub const RANKS: [&str; 12] = ["S", "AAA", "AA+", "AA", "A+", "A", "B+", "B", "C", "D", "E", "---"];

    pub fn rank_from_code(code: &str) -> &'static str {
        match code.to_lowercase().as_str() {
            "s" => "S",
            "a3" => "AAA",
            "a2_plus" => "AA+",
            "a2" => "AA",
            "a1_plus" => "A+",
            "a1" => "A",
            "b_plus" => "B+",
            "b" => "B",
            "c" => "C",
            "d" => "D",
            "e" => "E",
            _ => "---",
        }
    }

    pub fn rank_sort_index(rank: &str) -> usize {
        RANKS.iter().position(|value| *value == rank).unwrap_or(RANKS.len())
    }

    pub fn rank_color(rank: &str) -> u32 {
        match rank {
            "S" => ORANGE,
            "AAA" => YELLOW,
            "AA+" | "AA" => 0xD99921,
            "A+" | "A" => CYAN,
            "B+" | "B" => BLUE,
            "C" => INDIGO,
            "D" => PURPLE,
            _ => GRAY,
        }
    }

    pub fn rank_gradient(rank: &str, dark: bool) -> Vec<u32> {
        match rank {
            "S" => {
                if dark { vec![YELLOW, ORANGE] } else { vec![ORANGE, RED] }
            }
            "AAA" | "AA+" | "AA" => vec![0xFFD666, 0xD99921],
            _ => {
                if dark { vec![WHITE, CYAN] } else { vec![CYAN, BLUE] }
            }
        }
    }

    const CLASS_CHART_LIMIT: usize = 50;

    pub fn class_point(level: i32, score: i32, medal: &str) -> f64 {
        if level <= 0 || score < 50000 {
            return 0.0;
        }
        let bonus = match medal_clear_type(medal) {
            "PERFECT" | "FULL COMBO" => 5000.0,
            "CLEAR" | "EASY CLEAR" => 3000.0,
            _ => 0.0,
        };
        let raw = (10000.0 * level as f64 + score as f64 - 50000.0 + bonus) / 5440.0;
        ((raw * 100.0).floor() / 100.0).min(100.0)
    }

    pub fn class_value(points: impl Iterator<Item = f64>) -> f64 {
        let mut top: Vec<f64> = points.filter(|point| *point > 0.0).collect();
        top.sort_by(|a, b| b.total_cmp(a));
        top.truncate(CLASS_CHART_LIMIT);
        if top.is_empty() {
            return 0.0;
        }
        ((top.iter().sum::<f64>() / top.len() as f64) * 100.0).floor() / 100.0
    }

    const CLASS_TIERS: [(f64, &str, u32); 8] = [
        (91.0, "神", 0xD0203A),
        (79.0, "仙人", 0xC03050),
        (68.0, "将軍", 0xC08020),
        (59.0, "アイドル", 0xB0A010),
        (46.0, "刑事", 0x209040),
        (34.0, "番長", 0x1A9080),
        (21.0, "小学生", 0x2E70C0),
        (0.0, "にゃんこ", 0x907860),
    ];

    pub fn class_tier(value: f64) -> (&'static str, u32) {
        let tier = CLASS_TIERS.iter().find(|tier| value >= tier.0).unwrap_or(&CLASS_TIERS[CLASS_TIERS.len() - 1]);
        (tier.1, tier.2)
    }
}

pub mod polaris {
    use super::*;

    pub const SLUG: &str = "pc";
    pub const ACCENT_LIGHT: u32 = 0xF05AA0;
    pub const ACCENT_DARK: u32 = 0xFF82BE;

    pub fn music_data_page_url() -> String {
        format!("{EAGATE}/game/polarischord/{SLUG}/playdata/music_data.html")
    }

    pub fn login_redirect_url() -> String {
        format!(
            "{EAGATE}/gate/p/login.html?path=https%3A%2F%2Fp.eagate.573.jp%2Fgame%2Fpolarischord%2F{SLUG}%2Fplaydata%2Fmusic_data.html"
        )
    }

    pub const DIFFICULTIES: [&str; 5] = ["EASY", "NORMAL", "HARD", "INFLUENCE", "POLAR"];

    pub fn difficulty_from_code(code: i64) -> &'static str {
        DIFFICULTIES.get(code as usize).copied().unwrap_or("")
    }

    pub fn difficulty_color(difficulty: &str) -> u32 {
        match difficulty {
            "EASY" => BLUE,
            "NORMAL" => GREEN,
            "HARD" => 0xD9A800,
            "INFLUENCE" => 0xFF59B3,
            "POLAR" => 0x00CCCC,
            _ => GRAY,
        }
    }

    pub const CLEAR_TYPES: [&str; 5] = ["ALL PERFECT", "FULL COMBO", "SUCCESS", "FAILED", "NO PLAY"];

    pub fn clear_from_status(code: i64) -> &'static str {
        match code {
            4 => "ALL PERFECT",
            3 => "FULL COMBO",
            2 => "SUCCESS",
            1 => "FAILED",
            _ => "NO PLAY",
        }
    }

    pub fn clear_abbreviation(clear_type: &str) -> &'static str {
        match clear_type {
            "ALL PERFECT" => "AP",
            "FULL COMBO" => "FC",
            "SUCCESS" => "CLEAR",
            "FAILED" => "FAIL",
            _ => "NP",
        }
    }

    pub fn clear_sort_index(clear_type: &str) -> usize {
        CLEAR_TYPES.iter().position(|value| *value == clear_type).unwrap_or(CLEAR_TYPES.len())
    }

    pub fn clear_color(clear_type: &str) -> u32 {
        match clear_type {
            "ALL PERFECT" => YELLOW,
            "FULL COMBO" => CYAN,
            "SUCCESS" => GREEN,
            "FAILED" => RED,
            _ => GRAY,
        }
    }

    pub const GRADES: [&str; 12] = ["SSS++", "SSS+", "SSS", "SS", "S", "AAA", "AA", "A", "B", "C", "D", "---"];

    pub fn grade_sort_index(grade: &str) -> usize {
        GRADES.iter().position(|value| *value == grade).unwrap_or(GRADES.len())
    }

    pub fn grade_for_rate(hundredths: i64) -> &'static str {
        match hundredths {
            r if r >= 10000 => "SSS++",
            r if r >= 9951 => "SSS+",
            r if r >= 9901 => "SSS",
            r if r >= 9851 => "SS",
            r if r >= 9801 => "S",
            r if r >= 9501 => "AAA",
            r if r >= 9001 => "AA",
            r if r >= 8501 => "A",
            r if r >= 8001 => "B",
            r if r >= 7001 => "C",
            r if r >= 1 => "D",
            _ => "---",
        }
    }

    pub fn grade_color(grade: &str) -> u32 {
        match grade {
            "SSS++" | "SSS+" | "SSS" => PINK,
            "SS" => ORANGE,
            "S" => YELLOW,
            "AAA" => GREEN,
            "AA" => MINT,
            "A" => TEAL,
            "B" => BLUE,
            "C" => INDIGO,
            "D" => PURPLE,
            _ => GRAY,
        }
    }

    pub fn grade_gradient(grade: &str, dark: bool) -> Vec<u32> {
        match grade {
            "SSS++" | "SSS+" | "SSS" => {
                if dark { vec![CYAN, 0xFFF2A8, PINK] } else { vec![BLUE, YELLOW, PINK] }
            }
            "SS" | "S" => vec![YELLOW, ORANGE],
            _ => vec![CYAN, BLUE],
        }
    }
}

pub mod ddr {
    use super::*;

    pub const SLUG: &str = "ddrworld";
    pub const ACCENT: u32 = 0x3CC85A;
    pub const WORLD_VERSION_NUMBER: i32 = 20;

    pub fn login_redirect_url() -> String {
        format!(
            "{EAGATE}/gate/p/login.html?path=https%3A%2F%2Fp.eagate.573.jp%2Fgame%2Fddr%2F{SLUG}%2Fplaydata%2Fmusic_data_single.html%3Foffset%3D0%26filter%3D0%26display%3Dscore"
        )
    }

    pub const NEW_SONGS_URL: &str =
        "https://bemaniwiki.com/?DanceDanceRevolution+WORLD/%E6%96%B0%E6%9B%B2%E3%83%AA%E3%82%B9%E3%83%88";
    pub const OLD_SONGS_URL: &str =
        "https://bemaniwiki.com/?DanceDanceRevolution+WORLD/%E6%97%A7%E6%9B%B2%E3%83%AA%E3%82%B9%E3%83%88";

    pub const DIFFICULTIES: [&str; 5] = ["BEGINNER", "BASIC", "DIFFICULT", "EXPERT", "CHALLENGE"];

    pub fn difficulty_index(difficulty: &str) -> usize {
        DIFFICULTIES.iter().position(|value| *value == difficulty).unwrap_or(DIFFICULTIES.len())
    }

    pub fn difficulty_color(difficulty: &str) -> u32 {
        match difficulty {
            "BEGINNER" => 0x00B3FF,
            "BASIC" => 0xF2B300,
            "DIFFICULT" => RED,
            "EXPERT" => GREEN,
            "CHALLENGE" => 0xA633E6,
            _ => GRAY,
        }
    }

    pub const CLEAR_ORDER: [&str; 8] = ["marv", "perf", "great", "good", "li4clear", "clear", "assist", "fail"];

    pub fn clear_sort_index(stem: &str) -> usize {
        CLEAR_ORDER.iter().position(|value| *value == stem).unwrap_or(CLEAR_ORDER.len())
    }

    pub fn clear_display(stem: &str) -> String {
        match stem {
            "marv" => "MFC".into(),
            "perf" => "PFC".into(),
            "great" => "GFC".into(),
            "good" => "FC".into(),
            "li4clear" => "LIFE4".into(),
            "clear" => "CLEAR".into(),
            "assist" => "ASSIST".into(),
            "fail" => "FAILED".into(),
            "noclear" => "NO CLEAR".into(),
            other => other.to_uppercase(),
        }
    }

    pub fn clear_color(stem: &str, dark: bool) -> u32 {
        match stem {
            "marv" => if dark { WHITE } else { BLACK },
            "perf" => YELLOW,
            "great" => GREEN,
            "good" => BLUE,
            "li4clear" => RED,
            "clear" => CYAN,
            "assist" => PURPLE,
            _ => GRAY,
        }
    }

    pub const RANK_ORDER: [&str; 16] = [
        "aaa", "aa_p", "aa", "aa_m", "a_p", "a", "a_m", "b_p", "b", "b_m", "c_p", "c", "c_m", "d_p", "d", "e",
    ];

    pub fn rank_sort_index(stem: &str) -> usize {
        RANK_ORDER.iter().position(|value| *value == stem).unwrap_or(RANK_ORDER.len())
    }

    pub fn rank_display(stem: &str) -> String {
        stem.replace("_p", "+").replace("_m", "-").to_uppercase()
    }

    pub fn rank_color(stem: &str, dark: bool) -> u32 {
        if stem.starts_with("aaa") {
            YELLOW
        } else if stem.starts_with("aa") {
            GRAY
        } else if stem.starts_with('a') || stem.starts_with('b') {
            RED
        } else if stem.starts_with('c') {
            YELLOW
        } else if stem.starts_with('d') {
            BLUE
        } else if stem.starts_with('e') {
            if dark { WHITE } else { BLACK }
        } else {
            GRAY
        }
    }

    pub const FLARE_CHART_LIMIT: usize = 30;
    const BASE_VALUES: [i32; 20] =
        [0, 145, 155, 170, 185, 205, 230, 255, 290, 335, 400, 465, 510, 545, 575, 600, 620, 635, 650, 665];
    const RANK_MULTIPLIERS: [i32; 11] = [100, 106, 112, 118, 124, 130, 136, 142, 148, 154, 160];
    const RANK_LABELS: [&str; 11] = ["0", "I", "II", "III", "IV", "V", "VI", "VII", "VIII", "IX", "EX"];

    pub fn flare_category(version: i32) -> i32 {
        match version {
            1..=11 => 1,
            12..=19 => 2,
            _ => 3,
        }
    }

    pub fn flare_total(skills: impl Iterator<Item = (i32, i32)>) -> i32 {
        let mut groups: [Vec<i32>; 3] = Default::default();
        for (skill, version) in skills {
            groups[(flare_category(version) - 1) as usize].push(skill);
        }
        groups.into_iter().map(|group| super::top_sum(group.into_iter(), FLARE_CHART_LIMIT)).sum()
    }

    pub fn flare_skill(level: i32, rank: usize) -> i32 {
        if level < 0 || level as usize >= BASE_VALUES.len() || rank >= RANK_MULTIPLIERS.len() {
            return 0;
        }
        BASE_VALUES[level as usize] * RANK_MULTIPLIERS[rank] / 100
    }

    pub fn flare_rank(level: i32, skill: i32) -> Option<usize> {
        if skill <= 0 || level <= 0 || level as usize >= BASE_VALUES.len() {
            return None;
        }
        (0..RANK_MULTIPLIERS.len()).min_by_key(|rank| (flare_skill(level, *rank) - skill).abs())
    }

    pub fn flare_rank_label(rank: usize) -> String {
        format!("FLARE {}", RANK_LABELS.get(rank).copied().unwrap_or(""))
    }
}

pub fn top_sum(values: impl Iterator<Item = i32>, limit: usize) -> i32 {
    let mut values: Vec<i32> = values.collect();
    values.sort_unstable_by(|a, b| b.cmp(a));
    values.into_iter().take(limit).sum()
}
