# Akaza for Mac

Mac 用の日本語かな漢字変換 IME。

## 動作環境

- macOS Tahoe (26) 以上
- Apple Silicon

## インストール

[Releases](https://github.com/akaza-im/mac-akaza/releases) から `Akaza.zip` をダウンロードして展開し、
`Akaza.app` を `~/Library/Input Methods/` に置く。

ソースからビルドする場合は `make install`。開発ビルドは `~/Library/Input Methods/AkazaDev.app` に
入り、入力ソース「Akaza Dev」として配布版と別に追加される（詳細は HACKING.md）。

初回インストール後はログアウト・ログインが必要。

## キー操作

### 入力中（preedit）

| キー | 動作 |
|------|------|
| Space | かな漢字変換を開始 |
| Enter | ひらがなのまま確定 |
| Escape | 入力をキャンセル |
| Backspace | 1文字削除 |
| F6 / Ctrl+J | ひらがなに変換 |
| F7 / Ctrl+K | カタカナ（全角）に変換 |
| F8 / Ctrl+; | 半角カタカナに変換 |
| F9 / Ctrl+L | 全角英数に変換 |
| F10 / Ctrl+: | 半角英数に変換 |

「おねがいします」のつもりで `onegiashimasu` と打つなど、打ったままでは文として不自然なときは、
ローマ字の打ち間違いを 1 か所直した変換結果を候補の先頭に出す。Space を押すと、直した読みで変換する。
変換したあとに Escape か Backspace を押すと打ったとおりの入力に戻り、もう一度 Space を押すと直さずに変換する。
設定画面の「ローマ字の打ち間違いを直して変換」で切り替えられる（既定はオン）。

「/」キーを押すと「・」（中黒）が入る。設定画面の「記号スタイル」で、「/」「[」「]」キーで入力する文字を変えられる。
`:` を押すと絵文字の一覧が出て、続けて英語のキーワードを打つと絞り込める。Tab か ↑↓ で選び、Enter で確定する。
`:eyes` のようにショートコード（GitHub と同じもの）を最後まで打つと 👀 が先頭に出て、Space で変換できる。
`:eyes:` と閉じると、その場で 👀 になる。選ばずに Enter を押すと、打ったとおりの文字を確定する。
AZIK とかな入力では、`:` のキーにかなが割り当てられているので使えない。

テンキーの記号は、設定にかかわらず「/」や「.」のまま入る。

数字に付けて打った記号や単位は、`3.14`、`1,000`、`12/31`、`03-1234-5678`、`10kg`、`A4` のように、打ったとおりに入る。
`x=10` のような式も同じ。

### 変換中

| キー | 動作 |
|------|------|
| Space / Tab | 次の候補 |
| Shift+Space / Shift+Tab | 前の候補 |
| Enter | 確定 |
| Escape | 変換をキャンセル |
| ←→ | 文節を移動 |
| Shift+← / Shift+→ | 文節の長さを変更 |
| ↑↓ | 文節内の候補を選択 |
| 1〜9 | 番号の候補で確定（変換した直後は、変換結果を確定して数字を入力する） |
| Control+delete | 選んでいる候補について学習した内容を忘れる（学習する前の順位に戻る） |
| 0 | ひらがな・カタカナ・半角カタカナから選ぶ（もう一度押すと戻る） |

## トラブルシューティング

### 設定変更後に反映されない

```bash
killall AkazaIME
```

次にテキスト入力欄にフォーカスすれば macOS が自動で再起動する。

初回インストール時や `Info.plist` の変更後はログアウト・ログインが必要。

### 変換結果が出ない / Space を押しても変換されない

1. ログを確認する

```bash
tail -50 ~/Library/Logs/AkazaIME/akaza.log      # 配布版
tail -50 ~/Library/Logs/AkazaIME-dev/akaza.log  # 開発ビルド (make install)
```

2. `make install` を再実行する（モデルデータが未配置の場合）

```bash
make install && pkill -f AkazaDev.app/Contents/MacOS/AkazaIME
```

## Known Issues

### 突然日本語入力が全アプリで効かなくなる（Secure Event Input）

どこかのアプリが Secure Keyboard Entry（`EnableSecureEventInput`）を有効にしたまま解放しないと、
macOS は**キーイベントを IME に配送しなくなる**（パスワード入力保護のための OS の仕様）。
Akaza のプロセスは生きていてエラーも出ないため、IME が壊れたように見えるが、Akaza 側の問題ではない。

ターミナルアプリ（ghostty 等）は sudo / ssh などのパスワードプロンプトを検出すると
自動で Secure Input を有効化するため、解放漏れが起きるとこの状態に張り付く。
スリープ復帰後に起きやすいが、発症はパスワードプロンプト検出のタイミングなので復帰の数時間後もある。

**確認方法**:

- 入力メニュー（メニューバーの Akaza アイコン）に「⚠️ 「アプリ名」が Secure Input を有効化中 — 日本語入力不可」と表示される
- または保持プロセスを直接調べる:

```bash
ioreg -l -w 0 | grep -o 'kCGSSessionSecureInputPID"=[0-9]*'
ps -p <PID> -o pid,lstart,command
```

**回復方法**（リブート不要）:

1. Secure Input を握っているアプリを再起動する（例: ghostty を Cmd+Q → 再起動）
2. それでも解放されない場合（死んだ PID が保持者として残留することがある）:
   **画面をロック（Ctrl+Cmd+Q）→ パスワードでロック解除**

`killall AkazaIME` や Akaza の再インストールでは回復しない（Akaza 側に問題がないため）。
調査の経緯は `docs/sleep-wake-investigation.md` を参照。

## 関連プロジェクト

- [akaza](https://github.com/akaza-im/akaza) - Rust 製かな漢字変換エンジン (コア)
- [akaza-default-model](https://github.com/akaza-im/akaza-default-model) - デフォルト言語モデル
- [TypoIME](https://github.com/toshi-pono/TypoIME) - Swift 製 macOS IME の参考実装
- [GyaIM](https://masui.github.io/GyaimMotion/)
