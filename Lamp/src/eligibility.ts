export const MIN_SAMPLE = 5;
export const MIN_CONTRIBUTOR_AGE_SECONDS = 3 * 86400;

export const ELIGIBLE_SCORES = `FROM scores s
    JOIN contributors c ON c.id = s.contributor_id
    LEFT JOIN chart_rules r ON r.game = s.game AND r.song_key = s.song_key AND r.play_type = s.play_type AND r.difficulty = s.difficulty
    WHERE c.excluded = 0 AND c.created_at <= ? AND COALESCE(r.hidden, 0) = 0`;
