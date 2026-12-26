use crate::db::ClipItem;
use nucleo_matcher::pattern::{CaseMatching, Normalization, Pattern};
use nucleo_matcher::{Config, Matcher, Utf32Str};

pub fn fuzzy_filter(items: Vec<ClipItem>, query: &str) -> Vec<ClipItem> {
    let q = query.trim();
    if q.is_empty() {
        return items;
    }
    let mut matcher = Matcher::new(Config::DEFAULT);
    let pattern = Pattern::parse(q, CaseMatching::Ignore, Normalization::Smart);
    let mut buf = Vec::new();
    let mut scored: Vec<(bool, u32, i64, ClipItem)> = items
        .into_iter()
        .filter_map(|item| {
            let haystack = Utf32Str::new(&item.preview, &mut buf);
            let score = pattern.score(haystack, &mut matcher)?;
            let pinned = item.pinned;
            let updated = item.updated_at;
            Some((pinned, score, updated, item))
        })
        .collect();

    scored.sort_by(|a, b| {
        b.0.cmp(&a.0)
            .then_with(|| b.1.cmp(&a.1))
            .then_with(|| b.2.cmp(&a.2))
    });
    scored.into_iter().map(|t| t.3).collect()
}
