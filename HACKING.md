# HACKING

開発者向けドキュメント。

## アーキテクチャ

Swift で書かれた IME フロントエンドと、Rust で書かれた変換エンジン（akaza-server）の 2 プロセス構成。
JSON-RPC over stdin/stdout で通信する。

```
┌──────────────────────────────────────────────────────────┐
│                    Akaza.app Bundle                       │
│           ~/Library/Input Methods/Akaza.app              │
│                                                          │
│  ┌────────────────────┐    ┌──────────────────────────┐  │
│  │  Swift IME Frontend│    │     akaza-server          │  │
│  │  (InputMethodKit)  │◄──►│     (Rust binary)         │  │
│  │                    │    │                           │  │
│  │ • IMKInputController    │ • libakaza               │  │
│  │ • 候補ウィンドウ     │    │ • かな漢字変換           │  │
│  │ • ローマ字→かな     │    │ • ユーザー学習           │  │
│  │ • キー入力処理      │    │ • モデル/辞書ロード      │  │
│  │ • 設定画面          │    │                           │  │
│  └────────┬───────────┘    └──────────┬───────────────┘  │
│           │       JSON-RPC over stdin/stdout              │
│           └──────────────────────────────────────────────┘│
│                                                          │
│  Contents/Resources/model/                               │
│  ├── unigram.model          (MARISA Trie)               │
│  ├── bigram.model           (MARISA Trie)               │
│  ├── skip_bigram.model      (MARISA Trie)               │
│  └── SKK-JISYO.akaza       (MARISA Trie)               │
└──────────────────────────────────────────────────────────┘
```

### 責務分担

| レイヤー | 言語 | 責務 |
|---------|------|------|
| **Swift Frontend** | Swift | InputMethodKit 統合, キー入力処理, ローマ字→かな変換, 候補ウィンドウ UI, 設定画面, preedit/MarkedText 管理, 文節操作, akaza-server プロセス管理 (自動再起動) |
| **akaza-server** | Rust | かな漢字変換, k-best 変換, ユーザー学習, モデル/辞書ロード, JSON-RPC サーバー (stdin/stdout) |

## 通信プロトコル: JSON-RPC over stdin/stdout

Swift プロセスが `akaza-server` を子プロセスとして起動し、stdin/stdout で JSON-RPC 2.0 メッセージを交換する。

- 1 リクエスト = 1 行の JSON (改行区切り)
- akaza-server がクラッシュした場合、Swift 側で自動的に再起動する

### RPC メソッド

**`ping`** - 準備ができたかの確認

akaza-server は、辞書とモデルを読み込んでからリクエストを読み始める。辞書やモデルが変わったあとの起動では、辞書キャッシュの作り直しに数秒かかる。Swift 側は起動直後に `ping` を送り、応答が返るまでは変換を依頼しない。その間もひらがなの入力と確定はでき、Space を押すと「辞書を準備中」と表示して、準備ができたら変換する。

```json
// Request
{"jsonrpc":"2.0","id":1,"method":"ping","params":{}}

// Response
{"jsonrpc":"2.0","id":1,"result":{}}
```

**`convert`** - かな漢字変換

```json
// Request
{"jsonrpc":"2.0","id":1,"method":"convert","params":{"yomi":"わたしのなまえ"}}

// Response
{"jsonrpc":"2.0","id":1,"result":{"clauses":[
  [{"surface":"私","yomi":"わたし","cost":3.2},{"surface":"わたし","yomi":"わたし","cost":5.1}],
  [{"surface":"の","yomi":"の","cost":1.0}],
  [{"surface":"名前","yomi":"なまえ","cost":2.8}]
]}}
```

**`convert_k_best`** - k-best 変換（文節区切りの候補）

```json
{"jsonrpc":"2.0","id":2,"method":"convert_k_best","params":{"yomi":"わたしのなまえ","k":5}}
```

`emoji_romaji` に打ったローマ字を渡すと、末尾の `:eyes` に当てはまる絵文字を最後の文節にした結果も返す。
その結果には `emoji` が付く。絵文字の文節の `yomi` は、ひらがなではなく打った `:eyes` になる。

```json
// Request
{"jsonrpc":"2.0","id":2,"method":"convert_k_best","params":{"yomi":":えいぇ","k":5,"emoji_romaji":":eyes"}}

// Response（一部）
{"segments":[[{"surface":"👀","yomi":":eyes","cost":0.0}]],"cost":0.0,"emoji":{"shortcode":"eyes","closed":false}}
```

**`learn`** - ユーザー学習

```json
{"jsonrpc":"2.0","id":3,"method":"learn","params":{"candidates":[{"surface":"私","yomi":"わたし"}]}}
```

**`forget`** - 単語について学習した内容を忘れる

回数と、その単語を含む前後のつながりを消し、すぐに保存する。ユーザー辞書に登録した単語は残る。
学習した内容がなければ `forgotten` は `false` になる。

```json
// Request
{"jsonrpc":"2.0","id":4,"method":"forget","params":{"surface":"私","yomi":"わたし"}}

// Response
{"jsonrpc":"2.0","id":4,"result":{"forgotten":true}}
```

## バンドル構成

```
Akaza.app/
├── Contents/
│   ├── Info.plist
│   ├── MacOS/
│   │   ├── AkazaIME              # Swift メインバイナリ
│   │   └── akaza-server          # Rust 変換エンジン
│   ├── Resources/
│   │   ├── model/                # ~151MB モデルデータ
│   │   │   ├── unigram.model
│   │   │   ├── bigram.model
│   │   │   ├── skip_bigram.model
│   │   │   └── SKK-JISYO.akaza
│   │   ├── romkan/
│   │   │   └── default.json
│   │   ├── akaza.tiff
│   │   └── akaza.icns
│   └── Frameworks/
└──
```

## ビルド・インストール

```bash
make install    # ~/Library/Input Methods/AkazaDev.app にインストール
make uninstall  # AkazaDev.app を削除
```

### 開発ビルドと配布版

`make install` で入るのは **開発ビルド (AkazaDev.app)** で、配布版 (Akaza.app) とは別の IME として扱われる。
両方を同時にインストールしても衝突しない。

| | 配布版 | 開発ビルド |
|---|---|---|
| インストール先 | `~/Library/Input Methods/Akaza.app` | `~/Library/Input Methods/AkazaDev.app` |
| bundle ID | `com.github.tokuhirom.inputmethod.Japanese.Akaza` | `com.github.tokuhirom.inputmethod.Japanese.AkazaDev` |
| 入力ソース名 | Akaza (日本語) | Akaza Dev (日本語) |
| 学習データ・ユーザー辞書 | `~/.local/share/akaza/` | `~/.local/share/akaza-dev/akaza/` |
| 辞書キャッシュ | `~/.cache/akaza/` | `~/.cache/akaza-dev/akaza/` |
| ログ | `~/Library/Logs/AkazaIME/` | `~/Library/Logs/AkazaIME-dev/` |
| 設定 (UserDefaults) | bundle ID ごとに別 | 〃 |

どちらが動いているかは、入力メニューの一番下に出るバージョン表示（例: `Akaza Dev v2026.1219.0-3-gabcdef-dirty`）と設定画面のタイトルでわかる。
バージョンは release ではタグ名、開発ビルドでは `git describe` の結果が `CFBundleShortVersionString` に入る。

開発ビルドの学習データは空から始まる。配布版のデータで試したい場合はコピーする（暗号化キーごとコピーすること）。
動いている akaza-server は終了時や次の保存時に手元の学習データで上書きするので、先に開発ビルドを止めてからコピーする。

```bash
pkill -f AkazaDev.app/Contents/MacOS/AkazaIME
rm -rf ~/.local/share/akaza-dev/akaza
mkdir -p ~/.local/share/akaza-dev && cp -a ~/.local/share/akaza ~/.local/share/akaza-dev/
```

### コード変更後の反映

`make install` 後、以下のコマンドで IME を再起動すれば反映される。ログアウト・ログインは不要。

```bash
pkill -f AkazaDev.app/Contents/MacOS/AkazaIME
```

（`killall AkazaIME` だと配布版も止まる。）

次にテキスト入力欄にフォーカスすると、macOS が新しいバイナリで自動的に再起動する。

> **注意**: Info.plist の `InputMethodConnectionName` を変更した場合や、初回インストール時はログアウト・ログインが必要。

## 誤変換の調査手順

詳細は `CLAUDE.md` の「誤変換の調査手順」セクションを参照。

### akaza-server に直接変換リクエストを送る

```bash
MODEL="/Users/$(whoami)/Library/Input Methods/AkazaDev.app/Contents/Resources/model"
SERVER="$(pwd)/target/release/akaza-server"

printf '{"jsonrpc":"2.0","id":1,"method":"convert","params":{"yomi":"あらいだそう"}}\n' \
  | "$SERVER" "$MODEL" 2>/dev/null
```

## ローマ字→かな変換

Swift 側に実装。理由:
- キー入力ごとにリアルタイムでプリエディット表示が必要
- RPC 往復のレイテンシを避ける
- akaza の `romkan/default.json` テーブルを読み込み、前方一致マッチで変換

## akaza-server の自動再起動

Swift 側で `Process` (NSTask) の終了を監視し、異常終了時は自動的に再起動する。
- 短時間に連続クラッシュした場合はバックオフ（指数的に待機時間を増やす）
- 再起動後、モデルの再ロードが完了してからリクエストを送信

## モデルデータ

[akaza-default-model](https://github.com/akaza-im/akaza-default-model/releases) の GitHub Releases から取得。
ビルド時にダウンロードして .app バンドルの `Contents/Resources/model/` に同梱する。

## Glossary

- **preedit** - InputMethodKit では MarkedText と呼ばれる。変換確定前のテキスト
- **文節 (bunsetsu/clause)** - かな漢字変換の変換単位
- **MARISA Trie** - 言語モデルと辞書のデータ構造

## 関連リポジトリ

- [akaza](https://github.com/akaza-im/akaza) - Rust 製かな漢字変換エンジン (コアライブラリ libakaza)
- [akaza-default-model](https://github.com/akaza-im/akaza-default-model) - デフォルト言語モデル (~151MB)
- [TypoIME](https://github.com/toshi-pono/TypoIME) - Swift 製 macOS IME の参考実装
