//! ローマ字の打ち間違いの補正。直し方は libakaza の `typo` が決める。

use std::collections::HashMap;
use std::fs;
use std::path::Path;
use std::sync::atomic::{AtomicUsize, Ordering};

use anyhow::{Context, Result};
use libakaza::engine::base::HenkanEngine;
use libakaza::left_context::LeftContext;
use libakaza::romkan::RomKanConverter;
use libakaza::typo::{correct_unconverted, correct_unnatural};
use log::error;
use serde::{Deserialize, Serialize};

use crate::jsonrpc::TypedRomaji;

/// 打ち間違いを直した入力
#[derive(Debug, Clone, PartialEq, Serialize)]
pub struct Correction {
    pub romaji: String,
    pub yomi: String,
}

/// 打ち間違いを直す。読み込んだローマ字テーブルは、別のテーブルが指定されるまで使い回す。
#[derive(Default)]
pub struct TypoCorrector {
    /// 読み込めなかったテーブルは `None` にして、何度も読み直さない
    romkan: Option<(String, bool, Option<RomKanConverter>)>,
}

impl TypoCorrector {
    /// `cost` は、打ったとおりの `yomi` を変換したときの `rerank_cost`。直すところがなければ `None` を返す。
    pub fn correct(
        &mut self,
        engine: &dyn HenkanEngine,
        typed: &TypedRomaji,
        yomi: &str,
        cost: f32,
        context: &LeftContext,
    ) -> Option<Correction> {
        let romkan = self.romkan(&typed.table, typed.comma_period)?;
        // 途中を消したときなど、ローマ字と読みが対応していなければ、何を打ったのか分からない
        if romkan.to_hiragana(&typed.romaji) != yomi {
            return None;
        }
        let romaji = correct_unconverted(engine, romkan, &typed.romaji, cost, context)
            .or_else(|| correct_unnatural(engine, romkan, &typed.romaji, cost, context))?;
        Some(Correction {
            yomi: romkan.to_hiragana(&romaji),
            romaji,
        })
    }

    fn romkan(&mut self, table: &str, comma_period: bool) -> Option<&RomKanConverter> {
        let is_loaded = matches!(&self.romkan, Some((t, c, _)) if t == table && *c == comma_period);
        if !is_loaded {
            let converter = load_romkan(Path::new(table), comma_period)
                .inspect_err(|e| error!("Failed to load romkan table {}: {:#}", table, e))
                .ok();
            self.romkan = Some((table.to_string(), comma_period, converter));
        }
        self.romkan.as_ref()?.2.as_ref()
    }
}

#[derive(Deserialize)]
struct Table {
    #[serde(default)]
    mapping: HashMap<String, Option<String>>,
    extends: Option<String>,
}

/// Swift 側の RomajiConverter と同じ読みになるように、ローマ字テーブルを読み込む。
///
/// `RomKanConverter` は継承元のテーブルを XDG のディレクトリから探すので、.app の中にあるテーブルは
/// 見つけられない。継承を解決したテーブルを一時ファイルに書いて、それを読ませる。
fn load_romkan(path: &Path, comma_period: bool) -> Result<RomKanConverter> {
    let mut mapping = resolve_mapping(path)?;
    if comma_period {
        for kana in mapping.values_mut() {
            *kana = kana.replace('。', "．").replace('、', "，");
        }
    }
    static COUNT: AtomicUsize = AtomicUsize::new(0);
    let resolved = std::env::temp_dir().join(format!(
        "akaza-romkan-{}-{}.json",
        std::process::id(),
        COUNT.fetch_add(1, Ordering::Relaxed)
    ));
    fs::write(
        &resolved,
        serde_json::json!({ "mapping": mapping }).to_string(),
    )?;
    let converter = RomKanConverter::new(&resolved.to_string_lossy());
    fs::remove_file(&resolved)?;
    converter
}

fn resolve_mapping(path: &Path) -> Result<HashMap<String, String>> {
    let json = fs::read_to_string(path).with_context(|| path.display().to_string())?;
    let table: Table = serde_json::from_str(&json)?;
    let mut mapping = match table.extends {
        Some(parent) => resolve_mapping(&path.with_file_name(format!("{parent}.json")))?,
        None => HashMap::new(),
    };
    for (romaji, kana) in table.mapping {
        match kana {
            Some(kana) => mapping.insert(romaji, kana),
            None => mapping.remove(&romaji),
        };
    }
    Ok(mapping)
}

#[cfg(test)]
mod tests {
    use std::ops::Range;

    use libakaza::graph::candidate::Candidate;
    use libakaza::graph::graph_resolver::KBestPath;

    use super::*;

    /// 決めた読みだけを自然とみなす
    struct FakeEngine(&'static str);

    impl HenkanEngine for FakeEngine {
        fn learn(&mut self, _: &[Candidate]) {}
        fn learn_with_context(&mut self, _: &[Candidate], _: &LeftContext) {}
        fn forget(&mut self, _: &Candidate) -> bool {
            false
        }
        fn learn_phrase(&mut self, _: &[Candidate]) {}
        fn predict(&self, _: &[String], _: usize) -> Vec<Vec<Candidate>> {
            vec![]
        }
        fn forget_phrase(&mut self, _: &[Candidate]) -> bool {
            false
        }
        fn convert(&self, _: &str, _: Option<&[Range<usize>]>) -> Result<Vec<Vec<Candidate>>> {
            unimplemented!()
        }
        fn convert_k_best(
            &self,
            yomi: &str,
            force_ranges: Option<&[Range<usize>]>,
            k: usize,
        ) -> Result<Vec<KBestPath>> {
            self.convert_k_best_with_context(yomi, force_ranges, k, &LeftContext::default())
        }
        fn convert_k_best_with_context(
            &self,
            yomi: &str,
            _: Option<&[Range<usize>]>,
            _: usize,
            _: &LeftContext,
        ) -> Result<Vec<KBestPath>> {
            Ok(vec![KBestPath {
                rerank_cost: if yomi == self.0 { 10.0 } else { UNNATURAL },
                ..Default::default()
            }])
        }
    }

    const UNNATURAL: f32 = 100.0;

    fn typed(romaji: &str, table: &str) -> TypedRomaji {
        TypedRomaji {
            romaji: romaji.to_string(),
            table: format!(
                "{}/../resources/romkan/{table}.json",
                env!("CARGO_MANIFEST_DIR")
            ),
            comma_period: false,
        }
    }

    fn correct(natural: &'static str, typed: &TypedRomaji, yomi: &str) -> Option<String> {
        TypoCorrector::default()
            .correct(
                &FakeEngine(natural),
                typed,
                yomi,
                UNNATURAL,
                &LeftContext::default(),
            )
            .map(|it| it.yomi)
    }

    #[test]
    fn corrects_typos() {
        for table in ["default", "atok"] {
            assert_eq!(
                correct("ありがとう", &typed("arigtaou", table), "ありgたおう").as_deref(),
                Some("ありがとう"),
                "{table}"
            );
        }
        assert_eq!(
            correct(
                "おねがいします",
                &typed("onegiashimasu", "default"),
                "おねぎあします"
            )
            .as_deref(),
            Some("おねがいします")
        );
    }

    #[test]
    fn follows_punctuation_style() {
        let mut typed = typed("arigtaou.", "default");
        typed.comma_period = true;
        assert_eq!(
            correct("ありがとう．", &typed, "ありgたおう．").as_deref(),
            Some("ありがとう．")
        );
    }

    #[test]
    fn ignores_input_not_matching_yomi() {
        // 1 文字消したが、ローマ字には残っている
        assert_eq!(
            correct("ありがとう", &typed("arigtaou", "default"), "ありgたお"),
            None
        );
    }

    #[test]
    fn ignores_kana_tables_and_missing_tables() {
        assert_eq!(
            correct("いろはに", &typed("ekfi", "kana"), "いのはに"),
            None
        );
        assert_eq!(
            correct("ありがとう", &typed("arigtaou", "none"), "ありgたおう"),
            None
        );
    }

    #[test]
    fn switches_tables() {
        let mut corrector = TypoCorrector::default();
        let kana = |corrector: &mut TypoCorrector, table: &str| {
            let table = typed("", table).table;
            corrector.romkan(&table, false).unwrap().to_hiragana("/")
        };
        assert_eq!(kana(&mut corrector, "atok"), "・");
        assert_eq!(kana(&mut corrector, "default"), "/");
    }
}
