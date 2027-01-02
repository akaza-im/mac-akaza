//! `:eyes` のようなショートコードで入力する絵文字。探し方は libakaza の `emoji` が決める。

use libakaza::emoji::EmojiQuery;
use libakaza::graph::candidate::Candidate;
use serde::Serialize;

/// 返す絵文字の数
const MAX_EMOJIS: usize = 30;

/// 変換結果の最後の文節が絵文字であること
#[derive(Debug, Clone, PartialEq, Serialize)]
pub struct Emoji {
    pub shortcode: &'static str,
    /// `:eyes:` のように、ショートコードを `:` で閉じているか
    pub closed: bool,
}

/// 入力の末尾の `:eyes` に当てはまる絵文字
#[derive(Debug, PartialEq)]
pub struct EmojiSuggestions {
    /// ショートコードを最後まで打ったか。打っていれば、読みの変換結果より先に出す
    pub is_exact: bool,
    /// 絵文字ごとの、変換結果の文節
    pub paths: Vec<(Emoji, Vec<Vec<Candidate>>)>,
}

/// `romaji` は打ったローマ字、`yomi` はその読み。絵文字を探す入力でなければ `None` を返す。
///
/// `convert` は、`:` より前の読みを変換して文節を返す。
pub fn suggest(
    romaji: &str,
    yomi: &str,
    convert: impl FnOnce(&str) -> Option<Vec<Vec<Candidate>>>,
) -> Option<EmojiSuggestions> {
    let query = EmojiQuery::parse(romaji)?;
    // かな入力や AZIK では、`:` のキーにかなが割り当てられているので、読みに `:` がない
    let colons = if query.closed { 2 } else { 1 };
    let (start, _) = yomi.rmatch_indices(':').nth(colons - 1)?;
    let head = &yomi[..start];

    let emojis = query.search(MAX_EMOJIS);
    if emojis.is_empty() {
        return None;
    }
    let head = if head.is_empty() {
        vec![]
    } else {
        convert(head)?
    };
    let candidates: Vec<_> = emojis
        .iter()
        .map(|it| Candidate::new(query.typed, it.emoji, 0.0))
        .collect();
    let paths = emojis.iter().enumerate().map(|(i, it)| {
        // 変換を始めたあとも、ほかの絵文字を選べるようにする
        let mut clause = candidates.clone();
        clause.rotate_left(i);
        let mut segments = head.clone();
        segments.push(clause);
        let emoji = Emoji {
            shortcode: it.shortcode,
            closed: query.closed,
        };
        (emoji, segments)
    });
    Some(EmojiSuggestions {
        is_exact: query.is_exact(),
        paths: paths.collect(),
    })
}

#[cfg(test)]
mod tests {
    use super::*;

    fn surfaces(romaji: &str, yomi: &str) -> Option<(bool, Vec<String>)> {
        let convert = |yomi: &str| Some(vec![vec![Candidate::new(yomi, "了解", 0.0)]]);
        let result = suggest(romaji, yomi, convert)?;
        let surface = |segments: &[Vec<Candidate>]| -> String {
            segments.iter().map(|it| it[0].surface.as_str()).collect()
        };
        let paths = result.paths.iter().map(|(_, it)| surface(it));
        Some((result.is_exact, paths.collect()))
    }

    #[test]
    fn suggests_emojis() {
        // 読みには、まだかなになっていないローマ字が含まれないことがある
        let (is_exact, paths) = surfaces(":eyes", ":えいぇ").unwrap();
        assert!(is_exact);
        assert_eq!(paths[0], "👀");

        let (is_exact, paths) = surfaces(":ey", ":え").unwrap();
        assert!(!is_exact);
        assert!(paths.contains(&"👀".to_string()));

        let (is_exact, paths) = surfaces(":", ":").unwrap();
        assert!(!is_exact);
        assert!(paths.len() > 9);
    }

    #[test]
    fn converts_text_before_emoji() {
        for (romaji, yomi) in [
            ("ryoukai:eyes", "りょうかい:えいぇ"),
            ("ryoukai:eyes:", "りょうかい:えいぇs:"),
        ] {
            assert_eq!(surfaces(romaji, yomi).unwrap().1[0], "了解👀");
        }
    }

    #[test]
    fn knows_closed_shortcode() {
        let closed = |romaji, yomi| suggest(romaji, yomi, |_| None).unwrap().paths[0].0.closed;
        assert!(closed(":eyes:", ":えいぇs:"));
        assert!(!closed(":eyes", ":えいぇ"));
    }

    #[test]
    fn ignores_other_input() {
        // 絵文字が見つからない
        assert_eq!(surfaces(":zzzz", ":"), None);
        assert_eq!(surfaces("eyes", "えいぇs"), None);
        // かな入力
        assert_eq!(surfaces(":", "ね"), None);
    }
}
