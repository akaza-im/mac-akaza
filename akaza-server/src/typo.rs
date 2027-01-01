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

/// 記号スタイルやテンキーによって、ローマ字テーブルの割り当てを使わずにそのまま入ることがある記号
const SYMBOL_KEYS: [char; 6] = ['/', '[', ']', '.', ',', '-'];

/// 読み込んだローマ字テーブルを使い回せるかどうかを決める設定
#[derive(Clone, PartialEq)]
struct RomkanKey {
    table: String,
    comma_period: bool,
    /// かなや全角の記号にせず、そのまま入力する記号
    raw_symbols: Vec<char>,
}

/// 読み込んだまま取っておくローマ字テーブルの数。記号の入れ方によって、交互に使うことがある
const MAX_ROMKANS: usize = 4;

/// 打ち間違いを直す。読み込んだローマ字テーブルは使い回す。
#[derive(Default)]
pub struct TypoCorrector {
    /// 新しく使ったものほど後ろ。読み込めなかったテーブルは `None` にして、何度も読み直さない
    romkans: Vec<(RomkanKey, Option<RomKanConverter>)>,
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
        let key = RomkanKey {
            table: typed.table.clone(),
            comma_period: typed.comma_period,
            raw_symbols: vec![],
        };
        let raw_key = RomkanKey {
            raw_symbols: raw_symbols(&typed.romaji, yomi),
            ..key.clone()
        };
        // 「すーぱー3-5」の「-」は、数字の規則で「-」のまま残ったもの。標準の割り当てのままで合わないときだけ、
        // 記号スタイルやテンキーでそのまま入ったものとみなす。
        // 途中を消したときなど、ローマ字と読みが対応していなければ、何を打ったのか分からない
        let key = [key, raw_key].into_iter().find(|key| {
            self.romkan(key)
                .is_some_and(|romkan| romkan.to_hiragana(&typed.romaji) == yomi)
        })?;
        let romkan = self.romkan(&key)?;
        let romaji = correct_unconverted(engine, romkan, &typed.romaji, cost, context)
            .or_else(|| correct_unnatural(engine, romkan, &typed.romaji, cost, context))?;
        Some(Correction {
            yomi: romkan.to_hiragana(&romaji),
            romaji,
        })
    }

    fn romkan(&mut self, key: &RomkanKey) -> Option<&RomKanConverter> {
        let loaded = match self.romkans.iter().position(|(it, _)| it == key) {
            Some(index) => self.romkans.remove(index),
            None => {
                let converter = load_romkan(key)
                    .inspect_err(|e| error!("Failed to load romkan table {}: {:#}", key.table, e))
                    .ok();
                (key.clone(), converter)
            }
        };
        if self.romkans.len() >= MAX_ROMKANS {
            self.romkans.remove(0);
        }
        self.romkans.push(loaded);
        self.romkans.last()?.1.as_ref()
    }
}

/// 打った記号のうち、読みにもそのまま入っているもの。
///
/// 同じ記号をテンキーと普通のキーの両方で打ったときは、読みと対応しなくなるので直さない。
fn raw_symbols(romaji: &str, yomi: &str) -> Vec<char> {
    SYMBOL_KEYS
        .into_iter()
        .filter(|&key| romaji.contains(key) && yomi.contains(key))
        .collect()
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
fn load_romkan(key: &RomkanKey) -> Result<RomKanConverter> {
    let mut mapping = resolve_mapping(Path::new(&key.table))?;
    if key.comma_period {
        for kana in mapping.values_mut() {
            *kana = kana.replace('。', "．").replace('、', "，");
        }
    }
    for symbol in &key.raw_symbols {
        mapping.insert(symbol.to_string(), symbol.to_string());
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
    fn corrects_input_with_raw_symbols() {
        // 記号スタイルが「[]/」のときの「[」「]」「/」や、テンキーの「.」「-」
        for (romaji, yomi, natural) in [
            ("[arigtaou]", "[ありgたおう]", "[ありがとう]"),
            ("arigtaou/", "ありgたおう/", "ありがとう/"),
            ("3.5arigtaou", "3.5ありgたおう", "3.5ありがとう"),
            ("1-2arigtaou", "1-2ありgたおう", "1-2ありがとう"),
            // 標準の割り当ての記号と混ざっていてもよい
            ("3.5[arigtaou]", "3.5「ありgたおう」", "3.5「ありがとう」"),
            ("3.5arigtaou.", "3.5ありgたおう。", "3.5ありがとう。"),
            (
                "su-pa-3-5arigtaou",
                "すーぱー3-5ありgたおう",
                "すーぱー3-5ありがとう",
            ),
        ] {
            assert_eq!(
                correct(natural, &typed(romaji, "default"), yomi).as_deref(),
                Some(natural),
                "{romaji}"
            );
        }
        // 電話番号や番地の「-」を、打ち間違いとして消さない
        for (yomi, natural) in [
            ("03-1234-5678", "031234-5678"),
            ("14-4", "144"),
            ("2026-12-31", "202612-31"),
        ] {
            assert_eq!(correct(natural, &typed(yomi, "default"), yomi), None);
        }
        // 同じ記号をテンキーと普通のキーの両方で打つと、どちらがどちらか分からない
        assert_eq!(
            correct(
                "ありがとう.です。",
                &typed("arigtaou.desu.", "default"),
                "ありgたおう.です。"
            ),
            None
        );
    }

    /// Swift 側の RomajiConverter も同じファイルを読み、同じ読みになることを確かめる。
    ///
    /// libakaza を更新してここで失敗したら、数字や記号の規則が変わっている。ファイルを直し、
    /// Swift 側 (NumericInput.swift など) にも同じ変更を入れる。
    #[test]
    fn converts_romaji_like_swift() {
        let path = concat!(env!("CARGO_MANIFEST_DIR"), "/../Tests/data/romaji-yomi.tsv");
        let mut corrector = TypoCorrector::default();
        let mut wrong = vec![];
        let lines = fs::read_to_string(path).unwrap();
        for line in lines.lines().filter(|it| !it.starts_with("# ")) {
            let [table, style, romaji, yomi] =
                line.split('\t').collect::<Vec<_>>().try_into().unwrap();
            let key = RomkanKey {
                table: typed("", table).table,
                comma_period: style == "，．",
                raw_symbols: vec![],
            };
            let romkan = corrector.romkan(&key).unwrap();
            // 英字のまま入力するものは、かなにしない
            let actual = if romkan.is_latin_input(romaji) {
                romaji.to_string()
            } else {
                romkan.to_hiragana(romaji)
            };
            if actual != yomi {
                wrong.push(format!("{line}: {actual}"));
            }
        }
        assert!(wrong.is_empty(), "{wrong:#?}");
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
            let key = RomkanKey {
                table: typed("", table).table,
                comma_period: false,
                raw_symbols: vec![],
            };
            corrector.romkan(&key).unwrap().to_hiragana("/")
        };
        assert_eq!(kana(&mut corrector, "default"), "・");
        assert_eq!(kana(&mut corrector, "kana"), "め");
    }
}
