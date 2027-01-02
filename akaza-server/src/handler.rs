use std::collections::HashMap;
use std::ops::Range;
use std::sync::atomic::{AtomicBool, Ordering};
use std::sync::{Arc, Mutex};
use std::time::{Duration, Instant};

use libakaza::dict::skk::write::write_skk_dict;
use libakaza::engine::base::HenkanEngine;
use libakaza::engine::bigram_word_viterbi_engine::BigramWordViterbiEngine;
use libakaza::graph::candidate::Candidate;
use libakaza::graph::graph_resolver::KBestPath;
use libakaza::kana_kanji::base::KanaKanjiDict;
use libakaza::left_context::LeftContext;
use libakaza::lm::base::{SystemBigramLM, SystemUnigramLM};
use libakaza::lm::system_bigram::MarisaSystemBigramLM;
use libakaza::lm::system_unigram_lm::MarisaSystemUnigramLM;
use libakaza::user_side_data::user_data::UserData;
use log::{error, info};
use serde_json::Value;

use crate::emoji::{self, EmojiSuggestions};
use crate::jsonrpc::*;
use crate::typo::{Correction, TypoCorrector};

// macOS enforces a disk-write rate limit (~24.86 KB/s over 86400s). Writing on every
// learn call (each keypress confirmation) caused akaza-server to be killed after ~20h of use.
// Flush at most once per 5 minutes; always flush on shutdown.
const FLUSH_INTERVAL: Duration = Duration::from_secs(300);

/// `convert` で比べる分節パターンの数
pub const CONVERT_K: usize = 10;

/// まだファイルに書いていない学習内容の保存。
/// SIGTERM を受けたスレッドからも保存できるように、[`Handler`] と分けてある。
#[derive(Clone)]
pub struct LearnFlusher {
    user_data: Arc<Mutex<UserData>>,
    dirty: Arc<AtomicBool>,
}

impl LearnFlusher {
    fn new(user_data: Arc<Mutex<UserData>>) -> Self {
        Self {
            user_data,
            dirty: Arc::new(AtomicBool::new(false)),
        }
    }

    fn mark_dirty(&self) {
        self.dirty.store(true, Ordering::SeqCst);
    }

    /// 書いていない内容があれば保存する。保存したら `true` を返す。
    pub fn flush(&self) -> bool {
        // 別のスレッドが保存している途中なら、終わるまで待つ
        let mut user_data = match self.user_data.lock() {
            Ok(user_data) => user_data,
            Err(e) => {
                error!("flush_learn: failed to lock user_data: {}", e);
                return false;
            }
        };
        if !self.dirty.load(Ordering::SeqCst) {
            return false;
        }
        if let Err(e) = user_data.write_user_files() {
            error!("flush_learn: failed to save user data: {}", e);
            return false;
        }
        self.dirty.store(false, Ordering::SeqCst);
        true
    }
}

pub struct Handler<U: SystemUnigramLM, B: SystemBigramLM, KD: KanaKanjiDict> {
    engine: BigramWordViterbiEngine<U, B, KD>,
    dict_path: String,
    model_dir: String,
    unigram_lm: MarisaSystemUnigramLM,
    bigram_lm: MarisaSystemBigramLM,
    learn_flusher: LearnFlusher,
    last_flush: Option<Instant>,
    typo_corrector: TypoCorrector,
}

impl<U: SystemUnigramLM, B: SystemBigramLM, KD: KanaKanjiDict> Handler<U, B, KD> {
    pub fn new(
        engine: BigramWordViterbiEngine<U, B, KD>,
        dict_path: String,
        model_dir: String,
        unigram_lm: MarisaSystemUnigramLM,
        bigram_lm: MarisaSystemBigramLM,
    ) -> Self {
        let learn_flusher = LearnFlusher::new(engine.user_data.clone());
        Self {
            engine,
            dict_path,
            model_dir,
            unigram_lm,
            bigram_lm,
            learn_flusher,
            last_flush: None,
            typo_corrector: TypoCorrector::default(),
        }
    }

    pub fn learn_flusher(&self) -> LearnFlusher {
        self.learn_flusher.clone()
    }

    pub fn flush_learn(&mut self) {
        if self.learn_flusher.flush() {
            self.last_flush = Some(Instant::now());
        }
    }

    pub fn handle_request(&mut self, line: &str) -> String {
        let request: Request = match serde_json::from_str(line) {
            Ok(req) => req,
            Err(e) => {
                error!("Failed to parse request: {}", e);
                let resp = Response::error(Value::Null, PARSE_ERROR, format!("Parse error: {}", e));
                return serde_json::to_string(&resp).unwrap();
            }
        };

        if request.jsonrpc != "2.0" {
            let resp = Response::error(
                request.id,
                INVALID_PARAMS,
                format!("Unsupported JSON-RPC version: {}", request.jsonrpc),
            );
            return serde_json::to_string(&resp).unwrap();
        }

        info!("Received request: method={}", request.method);

        let response = match request.method.as_str() {
            // 辞書とモデルを読み込むまでリクエストを読まないので、応答が返れば変換できる
            "ping" => Response::success(request.id, serde_json::json!({})),
            "convert" => self.handle_convert(&request),
            "convert_k_best" => self.handle_convert_k_best(&request),
            "learn" => self.handle_learn(&request),
            "forget" => self.handle_forget(&request),
            "user_dict_list" => self.handle_user_dict_list(&request),
            "user_dict_add" => self.handle_user_dict_add(&request),
            "user_dict_delete" => self.handle_user_dict_delete(&request),
            "model_info" => self.handle_model_info(&request),
            "lookup_unigram" => self.handle_lookup_unigram(&request),
            "lookup_bigram" => self.handle_lookup_bigram(&request),
            _ => Response::error(
                request.id,
                METHOD_NOT_FOUND,
                format!("Method not found: {}", request.method),
            ),
        };

        serde_json::to_string(&response).unwrap()
    }

    fn handle_convert(&self, request: &Request) -> Response {
        let params: ConvertParams = match serde_json::from_value(request.params.clone()) {
            Ok(p) => p,
            Err(e) => {
                return Response::error(
                    request.id.clone(),
                    INVALID_PARAMS,
                    format!("Invalid params: {}", e),
                );
            }
        };

        let force_ranges: Option<Vec<Range<usize>>> = match params.force_ranges {
            None => None,
            Some(ranges) => {
                let mut result = Vec::with_capacity(ranges.len());
                for r in ranges {
                    if r.len() != 2 {
                        return Response::error(
                            request.id.clone(),
                            INVALID_PARAMS,
                            format!(
                                "force_ranges: each range must have exactly 2 elements, got {}",
                                r.len()
                            ),
                        );
                    }
                    result.push(r[0]..r[1]);
                }
                Some(result)
            }
        };

        let char_count = params.yomi.chars().count();
        let t0 = Instant::now();
        let result = self.engine.convert_k_best_with_context(
            &params.yomi,
            force_ranges.as_deref(),
            CONVERT_K,
            &to_left_context(&params.context),
        );
        let elapsed = t0.elapsed();
        if elapsed.as_millis() > 200 {
            error!(
                "convert slow: {}ms, {} chars",
                elapsed.as_millis(),
                char_count
            );
        }

        match result {
            Ok(paths) => {
                let clauses = paths.first().map_or(&[][..], |path| &path.segments);
                let result = Self::clauses_to_json(clauses);
                Response::success(request.id.clone(), result)
            }
            Err(e) => {
                error!("convert failed: {}", e);
                Response::error(
                    request.id.clone(),
                    INTERNAL_ERROR,
                    format!("Conversion failed: {}", e),
                )
            }
        }
    }

    fn handle_convert_k_best(&mut self, request: &Request) -> Response {
        let params: ConvertKBestParams = match serde_json::from_value(request.params.clone()) {
            Ok(p) => p,
            Err(e) => {
                return Response::error(
                    request.id.clone(),
                    INVALID_PARAMS,
                    format!("Invalid params: {}", e),
                );
            }
        };

        let context = to_left_context(&params.context);
        match self
            .engine
            .convert_k_best_with_context(&params.yomi, None, params.k, &context)
        {
            Ok(paths) => {
                let emojis = self.suggest_emojis(&params, &context);
                // 絵文字を探しているときは、`:` のあとが読みとは限らない
                let corrected = match emojis {
                    Some(_) => None,
                    None => self.convert_corrected(&params, &paths, &context),
                };
                let mut result: Vec<Value> = corrected
                    .iter()
                    .map(|(correction, path)| {
                        let mut json = Self::path_to_json(path);
                        json["correction"] = serde_json::json!(correction);
                        json
                    })
                    .chain(paths.iter().map(Self::path_to_json))
                    .collect();
                if let Some(emojis) = emojis {
                    // 途中で先頭に出すと、「:」に続けて打った読みを変換できなくなる
                    let position = if emojis.is_exact {
                        0
                    } else {
                        result.len().min(1)
                    };
                    let emojis = emojis.paths.iter().map(|(emoji, segments)| {
                        serde_json::json!({
                            "segments": Self::clauses_to_json(segments),
                            "cost": 0.0,
                            "emoji": emoji,
                        })
                    });
                    result.splice(position..position, emojis);
                }
                Response::success(request.id.clone(), Value::Array(result))
            }
            Err(e) => {
                error!("convert_k_best failed: {}", e);
                Response::error(
                    request.id.clone(),
                    INTERNAL_ERROR,
                    format!("Conversion failed: {}", e),
                )
            }
        }
    }

    /// 打ったローマ字の末尾の `:eyes` に当てはまる絵文字
    fn suggest_emojis(
        &self,
        params: &ConvertKBestParams,
        context: &LeftContext,
    ) -> Option<EmojiSuggestions> {
        emoji::suggest(params.emoji_romaji.as_ref()?, &params.yomi, |head| {
            self.engine
                .convert_k_best_with_context(head, None, params.k, context)
                .inspect_err(|e| error!("suggest_emojis failed: {}", e))
                .ok()?
                .into_iter()
                .next()
                .map(|path| path.segments)
        })
    }

    /// 打ち間違いを直した読みの変換結果。直すところがなければ `None` を返す。
    fn convert_corrected(
        &mut self,
        params: &ConvertKBestParams,
        paths: &[KBestPath],
        context: &LeftContext,
    ) -> Option<(Correction, KBestPath)> {
        let typed = params.typed.as_ref()?;
        let cost = paths.first()?.rerank_cost;
        let correction =
            self.typo_corrector
                .correct(&self.engine, typed, &params.yomi, cost, context)?;
        let path = self
            .engine
            .convert_k_best_with_context(&correction.yomi, None, params.k, context)
            .inspect_err(|e| error!("convert_corrected failed: {}", e))
            .ok()?
            .into_iter()
            .next()?;
        Some((correction, path))
    }

    fn path_to_json(path: &KBestPath) -> Value {
        serde_json::json!({
            "segments": Self::clauses_to_json(&path.segments),
            "cost": path.cost,
        })
    }

    fn handle_learn(&mut self, request: &Request) -> Response {
        let params: LearnParams = match serde_json::from_value(request.params.clone()) {
            Ok(p) => p,
            Err(e) => {
                return Response::error(
                    request.id.clone(),
                    INVALID_PARAMS,
                    format!("Invalid params: {}", e),
                );
            }
        };

        let candidates = to_candidates(&params.candidates);

        self.engine
            .learn_with_context(&candidates, &to_left_context(&params.context));
        info!("Learned {} candidates", candidates.len());

        self.learn_flusher.mark_dirty();
        let should_flush = self
            .last_flush
            .map(|t| t.elapsed() >= FLUSH_INTERVAL)
            .unwrap_or(true);
        if should_flush {
            self.flush_learn();
        }

        Response::success(request.id.clone(), Value::Bool(true))
    }

    fn handle_forget(&mut self, request: &Request) -> Response {
        let word: WordParam = match serde_json::from_value(request.params.clone()) {
            Ok(p) => p,
            Err(e) => {
                return Response::error(
                    request.id.clone(),
                    INVALID_PARAMS,
                    format!("Invalid params: {}", e),
                );
            }
        };

        let forgotten = match self.engine.user_data.lock() {
            Ok(mut user_data) => forget_learned(&mut user_data, &word),
            Err(e) => {
                error!("forget: failed to lock user_data: {}", e);
                return Response::error(
                    request.id.clone(),
                    INTERNAL_ERROR,
                    "Failed to access user data".to_string(),
                );
            }
        };
        if forgotten {
            // 消したはずの内容がファイルに残らないように、次の保存を待たずに書く
            self.learn_flusher.mark_dirty();
            self.flush_learn();
        }
        Response::success(
            request.id.clone(),
            serde_json::to_value(ForgetResult { forgotten }).unwrap(),
        )
    }

    fn handle_user_dict_list(&self, request: &Request) -> Response {
        match self.engine.user_data.lock() {
            Ok(user_data) => {
                let mut entries: Vec<UserDictEntry> = user_data
                    .dict
                    .iter()
                    .map(|(yomi, surfaces)| UserDictEntry {
                        yomi: yomi.clone(),
                        surfaces: surfaces.clone(),
                    })
                    .collect();
                entries.sort_by(|a, b| a.yomi.cmp(&b.yomi));
                Response::success(request.id.clone(), serde_json::to_value(entries).unwrap())
            }
            Err(e) => {
                error!("user_dict_list: failed to lock user_data: {}", e);
                Response::error(
                    request.id.clone(),
                    INTERNAL_ERROR,
                    "Failed to access user data".to_string(),
                )
            }
        }
    }

    fn handle_user_dict_add(&mut self, request: &Request) -> Response {
        let params: UserDictAddParams = match serde_json::from_value(request.params.clone()) {
            Ok(p) => p,
            Err(e) => {
                return Response::error(
                    request.id.clone(),
                    INVALID_PARAMS,
                    format!("Invalid params: {}", e),
                );
            }
        };

        let response = match self.engine.user_data.lock() {
            Ok(mut user_data) => {
                if user_data.add_word(&params.yomi, &params.surface) {
                    self.learn_flusher.mark_dirty();
                }

                // Persist to disk
                let dict: HashMap<String, Vec<String>> =
                    user_data.dict.clone().into_iter().collect();
                if let Err(e) = write_skk_dict(&self.dict_path, vec![dict]) {
                    error!("user_dict_add: failed to write dict: {}", e);
                    return Response::error(
                        request.id.clone(),
                        INTERNAL_ERROR,
                        format!("Failed to save dictionary: {}", e),
                    );
                }

                info!(
                    "Added user dict entry: {} -> {}",
                    params.yomi, params.surface
                );
                Response::success(request.id.clone(), Value::Bool(true))
            }
            Err(e) => {
                error!("user_dict_add: failed to lock user_data: {}", e);
                Response::error(
                    request.id.clone(),
                    INTERNAL_ERROR,
                    "Failed to access user data".to_string(),
                )
            }
        };
        // ロックを返してから、学習データのファイルにも保存する。起動時は学習データの
        // `compound_dict.v2.bin` を `SKK-JISYO.user` より優先して読むので、
        // こちらも更新しないと、起動し直したときに変更が元に戻る。
        self.flush_learn();
        response
    }

    fn handle_user_dict_delete(&mut self, request: &Request) -> Response {
        let params: UserDictDeleteParams = match serde_json::from_value(request.params.clone()) {
            Ok(p) => p,
            Err(e) => {
                return Response::error(
                    request.id.clone(),
                    INVALID_PARAMS,
                    format!("Invalid params: {}", e),
                );
            }
        };

        let response = match self.engine.user_data.lock() {
            Ok(mut user_data) => {
                if user_data.remove_word(&params.yomi, &params.surface) {
                    self.learn_flusher.mark_dirty();
                }

                // Persist to disk
                let dict: HashMap<String, Vec<String>> =
                    user_data.dict.clone().into_iter().collect();
                if let Err(e) = write_skk_dict(&self.dict_path, vec![dict]) {
                    error!("user_dict_delete: failed to write dict: {}", e);
                    return Response::error(
                        request.id.clone(),
                        INTERNAL_ERROR,
                        format!("Failed to save dictionary: {}", e),
                    );
                }

                info!(
                    "Deleted user dict entry: {} / {}",
                    params.yomi, params.surface
                );
                Response::success(request.id.clone(), Value::Bool(true))
            }
            Err(e) => {
                error!("user_dict_delete: failed to lock user_data: {}", e);
                Response::error(
                    request.id.clone(),
                    INTERNAL_ERROR,
                    "Failed to access user data".to_string(),
                )
            }
        };
        // ロックを返してから、学習データのファイルにも保存する。起動時は学習データの
        // `compound_dict.v2.bin` を `SKK-JISYO.user` より優先して読むので、
        // こちらも更新しないと、起動し直したときに変更が元に戻る。
        self.flush_learn();
        response
    }

    fn handle_lookup_unigram(&self, request: &Request) -> Response {
        let params: LookupUnigramParams = match serde_json::from_value(request.params.clone()) {
            Ok(p) => p,
            Err(e) => {
                return Response::error(
                    request.id.clone(),
                    INVALID_PARAMS,
                    format!("Invalid params: {}", e),
                );
            }
        };

        let result = match self.unigram_lm.lookup(&params.word) {
            Some((word_id, score)) => LookupUnigramResult {
                found: true,
                word_id: Some(word_id),
                score: Some(score),
            },
            None => LookupUnigramResult {
                found: false,
                word_id: None,
                score: None,
            },
        };
        Response::success(request.id.clone(), serde_json::to_value(result).unwrap())
    }

    fn handle_lookup_bigram(&self, request: &Request) -> Response {
        let params: LookupBigramParams = match serde_json::from_value(request.params.clone()) {
            Ok(p) => p,
            Err(e) => {
                return Response::error(
                    request.id.clone(),
                    INVALID_PARAMS,
                    format!("Invalid params: {}", e),
                );
            }
        };

        let (word1_id, word2_id) = match (
            self.unigram_lm.lookup(&params.word1),
            self.unigram_lm.lookup(&params.word2),
        ) {
            (Some((id1, _)), Some((id2, _))) => (id1, id2),
            _ => {
                let result = LookupBigramResult {
                    found: false,
                    word1_id: self.unigram_lm.lookup(&params.word1).map(|(id, _)| id),
                    word2_id: self.unigram_lm.lookup(&params.word2).map(|(id, _)| id),
                    score: None,
                };
                return Response::success(
                    request.id.clone(),
                    serde_json::to_value(result).unwrap(),
                );
            }
        };

        let result = match self.bigram_lm.lookup(word1_id, word2_id) {
            Some(score) => LookupBigramResult {
                found: true,
                word1_id: Some(word1_id),
                word2_id: Some(word2_id),
                score: Some(score),
            },
            None => LookupBigramResult {
                found: false,
                word1_id: Some(word1_id),
                word2_id: Some(word2_id),
                score: None,
            },
        };
        Response::success(request.id.clone(), serde_json::to_value(result).unwrap())
    }

    fn handle_model_info(&self, request: &Request) -> Response {
        let unigram_path = format!("{}/unigram.model", self.model_dir);
        match MarisaSystemUnigramLM::load(&unigram_path) {
            Ok(lm) => {
                let metadata = lm.metadata();
                let result = ModelInfoResult {
                    akaza_data_version: metadata.akaza_data_version,
                    build_timestamp: metadata.build_timestamp,
                };
                Response::success(request.id.clone(), serde_json::to_value(result).unwrap())
            }
            Err(e) => {
                error!("model_info: failed to load unigram model: {}", e);
                Response::error(
                    request.id.clone(),
                    INTERNAL_ERROR,
                    format!("Failed to load model: {}", e),
                )
            }
        }
    }

    fn clauses_to_json(clauses: &[Vec<Candidate>]) -> Value {
        let result: Vec<Vec<CandidateResult>> = clauses
            .iter()
            .map(|clause| {
                clause
                    .iter()
                    .chain(&same_key_symbols(clause))
                    .map(|c| CandidateResult {
                        surface: c.surface.clone(),
                        yomi: c.yomi.clone(),
                        cost: c.cost,
                    })
                    .collect()
            })
            .collect();
        serde_json::to_value(result).unwrap()
    }
}

/// 記号だけの文節に足す候補。同じキーで入力する記号のうち、まだ候補にないものを返す。
fn same_key_symbols(clause: &[Candidate]) -> Vec<Candidate> {
    let Some(first) = clause.first() else {
        return vec![];
    };
    ["・/／", "「[［", "」]］"]
        .iter()
        .filter(|symbols| first.yomi.chars().count() == 1 && symbols.contains(&first.yomi))
        .flat_map(|symbols| symbols.chars().map(String::from))
        .filter(|symbol| clause.iter().all(|c| c.surface != *symbol))
        .map(|symbol| Candidate::new(&first.yomi, &symbol, first.cost))
        .collect()
}

/// 単語について学習した内容を忘れる。学習した内容がなければ `false` を返す。
///
/// `UserData::forget` は `dict` からも単語を消すが、ここでは `dict` に入っているのは
/// 利用者が登録した単語なので残す。
fn forget_learned(user_data: &mut UserData, word: &WordParam) -> bool {
    let candidate = Candidate::new(&word.yomi, &word.surface, 0.0);
    let Some(registered) = user_data.dict.remove(&word.yomi) else {
        return user_data.forget(&candidate);
    };
    // 登録した単語の読みで区切れなくならないように、読みは使われていることにしておく
    user_data
        .dict
        .insert(word.yomi.clone(), vec![String::new()]);
    let forgotten = user_data.forget(&candidate);
    user_data.dict.insert(word.yomi.clone(), registered);
    forgotten
}

fn to_candidates(words: &[WordParam]) -> Vec<Candidate> {
    words
        .iter()
        .map(|word| Candidate::new(&word.yomi, &word.surface, 0.0))
        .collect()
}

fn to_left_context(words: &[WordParam]) -> LeftContext {
    LeftContext::new(&to_candidates(words))
}

#[cfg(test)]
mod tests {
    use libakaza::graph::word_node::WordNode;

    use super::*;

    #[test]
    fn adds_symbols_on_same_key() {
        let added = |yomi: &str| -> String {
            let symbols = same_key_symbols(&[Candidate::new(yomi, yomi, 0.0)]);
            symbols.into_iter().map(|c| c.surface).collect()
        };
        assert_eq!(added("・"), "/／");
        assert_eq!(added("/"), "・／");
        assert_eq!(added("「"), "[［");
        assert_eq!(added("てん"), "");
    }

    fn word(surface: &str, yomi: &str) -> WordParam {
        WordParam {
            surface: surface.to_string(),
            yomi: yomi.to_string(),
        }
    }

    fn is_learned(user_data: &UserData, word: &WordParam) -> bool {
        let node = WordNode::new(0, &word.surface, &word.yomi, None, false);
        let bos = WordNode::new(0, "__BOS__", "__BOS__", None, false);
        user_data.get_unigram_cost(&node).is_some()
            || user_data.get_bigram_cost(&bos, &node).is_some()
    }

    #[test]
    fn forgets_only_the_word() {
        let (gokan, other) = (word("五感", "ごかん"), word("互換", "ごかん"));
        let mut user_data = UserData::default();
        for it in [&gokan, &other] {
            user_data.record_entries(&[Candidate::new(&it.yomi, &it.surface, 0.0)]);
        }
        assert!(is_learned(&user_data, &gokan));

        assert!(forget_learned(&mut user_data, &gokan));
        assert!(!is_learned(&user_data, &gokan));
        assert!(is_learned(&user_data, &other));
        assert!(user_data.dict.is_empty());
        assert!(!forget_learned(&mut user_data, &gokan));
    }

    #[test]
    fn keeps_registered_words() {
        let akaza = word("藜", "あかざ");
        let registered = vec!["藜".to_string(), "赤座".to_string()];
        let mut user_data = UserData::default();
        user_data
            .dict
            .insert(akaza.yomi.clone(), registered.clone());

        // 登録しただけなら、学習していない
        assert!(!forget_learned(&mut user_data, &akaza));
        assert_eq!(user_data.dict[&akaza.yomi], registered);

        user_data.record_entries(&[Candidate::new(&akaza.yomi, &akaza.surface, 0.0)]);
        assert!(forget_learned(&mut user_data, &akaza));
        assert!(!is_learned(&user_data, &akaza));
        assert_eq!(user_data.dict[&akaza.yomi], registered);
    }
}
