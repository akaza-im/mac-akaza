use serde::{Deserialize, Serialize};
use serde_json::Value;

// JSON-RPC 2.0 error codes
pub const PARSE_ERROR: i64 = -32700;
pub const METHOD_NOT_FOUND: i64 = -32601;
pub const INVALID_PARAMS: i64 = -32602;
pub const INTERNAL_ERROR: i64 = -32603;

#[derive(Debug, Deserialize)]
pub struct Request {
    pub jsonrpc: String,
    pub id: Value,
    pub method: String,
    #[serde(default)]
    pub params: Value,
}

#[derive(Debug, Deserialize)]
pub struct ConvertParams {
    pub yomi: String,
    #[serde(default)]
    pub force_ranges: Option<Vec<Vec<usize>>>,
    /// 直前に確定した語（古い順）。省略すると文頭から始まるものとして扱う
    #[serde(default)]
    pub context: Vec<WordParam>,
}

#[derive(Debug, Deserialize)]
pub struct ConvertKBestParams {
    pub yomi: String,
    pub k: usize,
    /// 直前に確定した語（古い順）。省略すると文頭から始まるものとして扱う
    #[serde(default)]
    pub context: Vec<WordParam>,
    /// 打ったローマ字。指定すると、打ち間違いを直した変換結果も返す
    #[serde(default)]
    pub typed: Option<TypedRomaji>,
    /// 打ったローマ字。指定すると、末尾の `:eyes` に当てはまる絵文字も返す
    #[serde(default)]
    pub emoji_romaji: Option<String>,
}

#[derive(Debug, Deserialize)]
pub struct TypedRomaji {
    pub romaji: String,
    /// ローマ字テーブルの JSON ファイルのパス
    pub table: String,
    /// 句読点を「，．」にしているか
    #[serde(default)]
    pub comma_period: bool,
}

#[derive(Debug, Deserialize)]
pub struct LearnParams {
    pub candidates: Vec<WordParam>,
    /// 直前に確定した語（古い順）。省略すると文頭から始まるものとして扱う
    #[serde(default)]
    pub context: Vec<WordParam>,
}

#[derive(Debug, Deserialize)]
pub struct WordParam {
    pub surface: String,
    pub yomi: String,
}

#[derive(Debug, Serialize)]
pub struct ForgetResult {
    /// 学習した内容がなければ `false`
    pub forgotten: bool,
}

#[derive(Debug, Deserialize)]
pub struct UserDictAddParams {
    pub yomi: String,
    pub surface: String,
}

#[derive(Debug, Deserialize)]
pub struct UserDictDeleteParams {
    pub yomi: String,
    pub surface: String,
}

#[derive(Debug, Serialize)]
pub struct UserDictEntry {
    pub yomi: String,
    pub surfaces: Vec<String>,
}

#[derive(Debug, Serialize)]
pub struct ModelInfoResult {
    pub akaza_data_version: Option<String>,
    pub build_timestamp: Option<String>,
}

#[derive(Debug, Deserialize)]
pub struct LookupUnigramParams {
    pub word: String,
}

#[derive(Debug, Serialize)]
pub struct LookupUnigramResult {
    pub found: bool,
    pub word_id: Option<i32>,
    pub score: Option<f32>,
}

#[derive(Debug, Deserialize)]
pub struct LookupBigramParams {
    pub word1: String,
    pub word2: String,
}

#[derive(Debug, Serialize)]
pub struct LookupBigramResult {
    pub found: bool,
    pub word1_id: Option<i32>,
    pub word2_id: Option<i32>,
    pub score: Option<f32>,
}

#[derive(Debug, Serialize)]
pub struct CandidateResult {
    pub surface: String,
    pub yomi: String,
    pub cost: f32,
}

#[derive(Debug, Serialize)]
pub struct Response {
    pub jsonrpc: String,
    pub id: Value,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub result: Option<Value>,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub error: Option<RpcError>,
}

#[derive(Debug, Serialize)]
pub struct RpcError {
    pub code: i64,
    pub message: String,
}

impl Response {
    pub fn success(id: Value, result: Value) -> Self {
        Self {
            jsonrpc: "2.0".to_string(),
            id,
            result: Some(result),
            error: None,
        }
    }

    pub fn error(id: Value, code: i64, message: String) -> Self {
        Self {
            jsonrpc: "2.0".to_string(),
            id,
            result: None,
            error: Some(RpcError { code, message }),
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn test_context_is_optional() {
        let params: ConvertParams = serde_json::from_str(r#"{"yomi":"きる"}"#).unwrap();
        assert!(params.context.is_empty());

        let params: ConvertKBestParams = serde_json::from_str(r#"{"yomi":"きる","k":5}"#).unwrap();
        assert!(params.context.is_empty());
        assert!(params.typed.is_none());
        assert!(params.emoji_romaji.is_none());

        let params: LearnParams = serde_json::from_str(r#"{"candidates":[]}"#).unwrap();
        assert!(params.context.is_empty());
    }

    #[test]
    fn test_context_words() {
        let params: ConvertParams = serde_json::from_str(
            r#"{"yomi":"きる","context":[{"surface":"服","yomi":"ふく"},{"surface":"を","yomi":"を"}]}"#,
        )
        .unwrap();
        let words: Vec<_> = params
            .context
            .iter()
            .map(|w| (w.surface.as_str(), w.yomi.as_str()))
            .collect();
        assert_eq!(words, [("服", "ふく"), ("を", "を")]);
    }
}
