# Changelog

## [v2027.102.2](https://github.com/akaza-im/mac-akaza/compare/v2027.102.1...v2027.102.2) - 2027-01-02

### 依存関係の更新
- chore(deps): bump signal-hook from 0.4.6 to 0.4.7 in the cargo group by @dependabot[bot] in https://github.com/akaza-im/mac-akaza/pull/175

## [v2027.102.1](https://github.com/akaza-im/mac-akaza/compare/v2027.102.0...v2027.102.1) - 2027-01-02

### 新機能・改善
- 「:eyes」のようなショートコードで絵文字を入力できるようにする by @tokuhirom in https://github.com/akaza-im/mac-akaza/pull/173

## [v2027.102.0](https://github.com/akaza-im/mac-akaza/compare/v2026.1229.0...v2027.102.0) - 2027-01-02

### 新機能・改善
- 「/」キーで「・」を入力するようにし、記号の入力スタイルを設定で選べるようにする by @gunyarakun in https://github.com/akaza-im/mac-akaza/pull/162 and @tokuhirom in https://github.com/akaza-im/mac-akaza/pull/163
- 記号をそのまま入力したときも、ローマ字の打ち間違いを直す by @tokuhirom in https://github.com/akaza-im/mac-akaza/pull/164
### 不具合の修正
- akaza-server が続けて落ちるとき、再起動までの待ち時間を延ばす by @tokuhirom in https://github.com/akaza-im/mac-akaza/pull/168
- 変換の取り消しを繰り返したあとも、読みとローマ字をそろえて消す by @tokuhirom in https://github.com/akaza-im/mac-akaza/pull/170
- メニューバーのアイコンが白い四角になるのを直す by @tokuhirom in https://github.com/akaza-im/mac-akaza/pull/172
### 変換精度
- akaza を v2027.101.0 に更新し、数字の入力の規則を入れる by @tokuhirom in https://github.com/akaza-im/mac-akaza/pull/167
- akaza を v2027.101.1 に更新する by @tokuhirom in https://github.com/akaza-im/mac-akaza/pull/171
### 開発・内部の変更
- リリースノートを PR のラベルで分類する by @tokuhirom in https://github.com/akaza-im/mac-akaza/pull/166

## [v2026.1229.0](https://github.com/akaza-im/mac-akaza/compare/v2026.1226.2...v2026.1229.0) - 2026-12-29

- akaza を v2026.1229.0 に更新する by @tokuhirom in https://github.com/akaza-im/mac-akaza/pull/158
- サジェスト中に、かなになる前の文字が消えないようにする by @tokuhirom in https://github.com/akaza-im/mac-akaza/pull/160
- ローマ字の打ち間違いを直して変換する by @tokuhirom in https://github.com/akaza-im/mac-akaza/pull/159

## [v2026.1226.2](https://github.com/akaza-im/mac-akaza/compare/v2026.1226.1...v2026.1226.2) - 2026-12-26

- 変換中に Control+delete で、選んでいる単語の学習内容を忘れる by @tokuhirom in https://github.com/akaza-im/mac-akaza/pull/154
- ユーザー辞書の変更が、起動し直すと元に戻ることがある問題を直す by @tokuhirom in https://github.com/akaza-im/mac-akaza/pull/155
- 登録した単語が、すぐ変換に出るようにする by @tokuhirom in https://github.com/akaza-im/mac-akaza/pull/157

## [v2026.1226.1](https://github.com/akaza-im/mac-akaza/compare/v2026.1226.0...v2026.1226.1) - 2026-12-26

- SwiftLint を CI の Linux ランナーで実行する by @tokuhirom in https://github.com/akaza-im/mac-akaza/pull/151
- akaza を v2026.1226.0 に更新する by @tokuhirom in https://github.com/akaza-im/mac-akaza/pull/153

## [v2026.1226.0](https://github.com/akaza-im/mac-akaza/compare/v2026.1219.0...v2026.1226.0) - 2026-12-26

- ダウンロードした辞書の内容を確かめてから保存する by @tokuhirom in https://github.com/akaza-im/mac-akaza/pull/134
- 変換候補の一番下に 0 キーの案内を表示する by @tokuhirom in https://github.com/akaza-im/mac-akaza/pull/131
- CI を macOS arm64 のランナーの順番待ちで止まらないようにする by @tokuhirom in https://github.com/akaza-im/mac-akaza/pull/138
- akaza を v2026.1223.0 に更新する by @tokuhirom in https://github.com/akaza-im/mac-akaza/pull/129
- akaza-session を使わない理由を ADR に残す by @tokuhirom in https://github.com/akaza-im/mac-akaza/pull/132
- 直前に確定した語を変換に使う by @tokuhirom in https://github.com/akaza-im/mac-akaza/pull/130
- リリースでは、ビルドが終わってから署名の証明書を読み込む by @tokuhirom in https://github.com/akaza-im/mac-akaza/pull/133
- スリープ復帰の調査用に入れていたログを削除する by @tokuhirom in https://github.com/akaza-im/mac-akaza/pull/135
- Rust の依存を更新し、更新を自動で受け取れるようにする by @tokuhirom in https://github.com/akaza-im/mac-akaza/pull/136
- 同じ PR の古い Swift ビルドを止める by @tokuhirom in https://github.com/akaza-im/mac-akaza/pull/139
- chore(deps): bump the cargo group with 3 updates by @dependabot[bot] in https://github.com/akaza-im/mac-akaza/pull/141
- chore(deps): bump the github-actions group with 2 updates by @dependabot[bot] in https://github.com/akaza-im/mac-akaza/pull/140
- xdg を 3.0 に更新する by @tokuhirom in https://github.com/akaza-im/mac-akaza/pull/143
- 辞書の準備中もひらがなを入力でき、準備ができたら変換する by @tokuhirom in https://github.com/akaza-im/mac-akaza/pull/148
- akaza-server を止めるとき、保存していない学習内容を書き込む by @tokuhirom in https://github.com/akaza-im/mac-akaza/pull/149
- 動いていない Roman モードを入力ソースから外す by @tokuhirom in https://github.com/akaza-im/mac-akaza/pull/147
- CI で Swift のテストを実行する by @tokuhirom in https://github.com/akaza-im/mac-akaza/pull/145
- 入力の途中で入力ソースを切り替えたときに文字列が二重に入る問題を直す by @tokuhirom in https://github.com/akaza-im/mac-akaza/pull/144
- make install の開発ビルドを配布版と別の IME (Akaza Dev) にする by @tokuhirom in https://github.com/akaza-im/mac-akaza/pull/150

## [v2026.1219.0](https://github.com/akaza-im/mac-akaza/compare/v2026.1218.0...v2026.1219.0) - 2026-12-19

- CI のジョブ名を rust-build / swift-build に変更する by @tokuhirom in https://github.com/akaza-im/mac-akaza/pull/125
- CI の互換ジョブ build を削除する by @tokuhirom in https://github.com/akaza-im/mac-akaza/pull/127
- immutable releases 対応: tagpr の release を draft にしてアセット添付後に publish する by @tokuhirom in https://github.com/akaza-im/mac-akaza/pull/128

## [v2026.1218.0](https://github.com/akaza-im/mac-akaza/compare/v2026.604.0...v2026.1218.0) - 2026-12-18

- fix: ユーザー辞書ダイアログでコピー・ペーストが使えない問題を修正 by @tokuhirom in https://github.com/akaza-im/mac-akaza/pull/103
- feat: メニューから直接ユーザー辞書に単語を登録できるようにする by @tokuhirom in https://github.com/akaza-im/mac-akaza/pull/102
- fix: setupApplicationMenu でのクラッシュを修正 by @tokuhirom in https://github.com/akaza-im/mac-akaza/pull/105
- fix: akaza-server のデフォルトログレベルを warn に変更 by @tokuhirom in https://github.com/akaza-im/mac-akaza/pull/107
- debug: スリープ復帰 wedge 調査のため経路A(IMKit)に診断ログを追加 by @tokuhirom in https://github.com/akaza-im/mac-akaza/pull/108
- [codex] Document IMKit review and remove wake server recreation by @tokuhirom in https://github.com/akaza-im/mac-akaza/pull/111
- [codex] Add TISInputSourceID to Info.plist by @tokuhirom in https://github.com/akaza-im/mac-akaza/pull/112
- feat: 変換中に0キーで別表記候補ダイアログを表示する by @tokuhirom in https://github.com/akaza-im/mac-akaza/pull/106
- Secure Event Input の検出・警告を追加 — スリープ復帰 wedge の根本原因確定 by @tokuhirom in https://github.com/akaza-im/mac-akaza/pull/113
- make install 時に out/ 側バンドルの LaunchServices 登録を解除 by @tokuhirom in https://github.com/akaza-im/mac-akaza/pull/114
- Secure Input 検出時のユーザー通知を追加（デフォルトオフ） by @tokuhirom in https://github.com/akaza-im/mac-akaza/pull/115
- akaza.log の起動時ローテーションを追加 by @tokuhirom in https://github.com/akaza-im/mac-akaza/pull/116
- Secure Input 警告の正当性判定を追加（fcitx5 方式） by @tokuhirom in https://github.com/akaza-im/mac-akaza/pull/117
- 死んだプロセスが Secure Input を保持し続ける残留状態の警告を追加 by @tokuhirom in https://github.com/akaza-im/mac-akaza/pull/118
- 他の IMKit IME の Secure Input 対応調査を docs に追加 by @tokuhirom in https://github.com/akaza-im/mac-akaza/pull/119
- docs: /Library 移設が SKE wedge を防がないことを実測 by @tokuhirom in https://github.com/akaza-im/mac-akaza/pull/120
- Actions の SHA ピンを Dependabot で更新する by @tokuhirom in https://github.com/akaza-im/mac-akaza/pull/121
- chore(deps): bump the github-actions group with 4 updates by @dependabot[bot] in https://github.com/akaza-im/mac-akaza/pull/123
- akaza を v2026.1217.0 に更新 by @tokuhirom in https://github.com/akaza-im/mac-akaza/pull/122

## [v2026.604.0](https://github.com/akaza-im/mac-akaza/compare/v2026.601.0...v2026.604.0) - 2026-06-04
- update: akaza v2026.602.0 へ更新 by @tokuhirom in https://github.com/akaza-im/mac-akaza/pull/96
- Potential fix for code scanning alert no. 2: Workflow does not contain permissions by @tokuhirom in https://github.com/akaza-im/mac-akaza/pull/98
- chore(deps): bump rand from 0.8.5 to 0.8.6 by @dependabot[bot] in https://github.com/akaza-im/mac-akaza/pull/99
- Potential fix for code scanning alert no. 1: Workflow does not contain permissions by @tokuhirom in https://github.com/akaza-im/mac-akaza/pull/100
- fix: スリープ復帰時の akaza-server 二重起動を修正 by @tokuhirom in https://github.com/akaza-im/mac-akaza/pull/101

## [v2026.601.0](https://github.com/akaza-im/mac-akaza/compare/v2026.519.0...v2026.601.0) - 2026-06-01
- fix: スリープ復帰後に変換できなくなる問題を修正 by @tokuhirom in https://github.com/akaza-im/mac-akaza/pull/92
- perf: 変換が200ms超えた場合にログを出力する by @tokuhirom in https://github.com/akaza-im/mac-akaza/pull/94
- update akaza to v2026.530.0 by @tokuhirom in https://github.com/akaza-im/mac-akaza/pull/95

## [v2026.519.0](https://github.com/akaza-im/mac-akaza/compare/v2026.408.0...v2026.519.0) - 2026-05-19
- fix: throttle learn disk writes to avoid macOS resource limit by @tokuhirom in https://github.com/akaza-im/mac-akaza/pull/90
- かなキー押下時にスペースがコミットされてしまう事象の修正 by @piarra in https://github.com/akaza-im/mac-akaza/pull/89
- update akaza to v2026.404.0 by @tokuhirom in https://github.com/akaza-im/mac-akaza/pull/86

## [v2026.407.0](https://github.com/akaza-im/mac-akaza/compare/v2026.331.0...v2026.407.0) - 2026-04-07
- fix: ユーザー辞書追加ダイアログで Tab キーによるフィールド移動を有効化 by @tokuhirom in https://github.com/akaza-im/mac-akaza/pull/84

## [v2026.331.1](https://github.com/akaza-im/mac-akaza/compare/v2026.331.0...v2026.331.1) - 2026-03-31
- fix: ユーザー辞書追加ダイアログで Tab キーによるフィールド移動を有効化 by @tokuhirom in https://github.com/akaza-im/mac-akaza/pull/84

## [v2026.331.0](https://github.com/akaza-im/mac-akaza/compare/v2026.327.0...v2026.331.0) - 2026-03-31
- fix: akaza-server クラッシュ時の SIGPIPE によるIMEプロセス終了を修正 by @tokuhirom in https://github.com/akaza-im/mac-akaza/pull/80
- fix: 変換リクエストを非同期化してメインスレッドのブロックを解消 by @tokuhirom in https://github.com/akaza-im/mac-akaza/pull/82
- fix: akaza-server 再起動バックオフの上限を 60 秒から 15 秒に短縮 by @tokuhirom in https://github.com/akaza-im/mac-akaza/pull/83

## [v2026.325.0](https://github.com/akaza-im/mac-akaza/compare/v2026.308.0...v2026.325.0) - 2026-03-25
- chore: upgrade libakaza to v2026.310.0 by @tokuhirom in https://github.com/akaza-im/mac-akaza/pull/71
- feat: 複数のSKK辞書をダウンロード可能にする設定UIを追加 by @tokuhirom in https://github.com/akaza-im/mac-akaza/pull/73
- fix: レビュー指摘対応 - 強制アンラップ除去とアクセス修飾子を修正 by @tokuhirom in https://github.com/akaza-im/mac-akaza/pull/75
- feat: macOS標準IME互換のファンクションキー・ショートカットキーに対応 by @gunyarakun in https://github.com/akaza-im/mac-akaza/pull/72
- fix: ファンクションキー状態でのBackspace修正・USキーボード対応 by @tokuhirom in https://github.com/akaza-im/mac-akaza/pull/76
- docs: split README into user-facing README and developer HACKING.md by @tokuhirom in https://github.com/akaza-im/mac-akaza/pull/77
- chore: upgrade libakaza to v2026.313.0 by @tokuhirom in https://github.com/akaza-im/mac-akaza/pull/78
- feat: 設定画面からローマ字テーブルを切り替えられるようにする by @tokuhirom in https://github.com/akaza-im/mac-akaza/pull/79

## [v2026.308.0](https://github.com/akaza-im/mac-akaza/compare/v2026.304.0...v2026.308.0) - 2026-03-08
- Add predictive candidate visibility setting by @nyuichi in https://github.com/akaza-im/mac-akaza/pull/63
- fix: remove redundant sources list from test target in Package.swift by @tokuhirom in https://github.com/akaza-im/mac-akaza/pull/69
- fix: duplicate candidate navigation jump (#64) by @tokuhirom in https://github.com/akaza-im/mac-akaza/pull/70

## [v2026.304.0](https://github.com/akaza-im/mac-akaza/compare/v2026.303.0...v2026.304.0) - 2026-03-04
- fix: converting 状態で Backspace を押すと空文字がコミットされるバグを修正 by @tokuhirom in https://github.com/akaza-im/mac-akaza/pull/61

## [v2026.303.0](https://github.com/akaza-im/mac-akaza/commits/v2026.303.0) - 2026-03-03
- Rewrite IME frontend in Swift (Phase 1) by @tokuhirom in https://github.com/akaza-im/mac-akaza/pull/2
- Add akaza-server (Rust JSON-RPC kana-kanji conversion server) by @tokuhirom in https://github.com/akaza-im/mac-akaza/pull/3
- Add clippy and fmt checks to CI and lefthook by @tokuhirom in https://github.com/akaza-im/mac-akaza/pull/4
- Connect Swift frontend to akaza-server for kana-kanji conversion by @tokuhirom in https://github.com/akaza-im/mac-akaza/pull/5
- Add candidate selection UI with clause navigation by @tokuhirom in https://github.com/akaza-im/mac-akaza/pull/6
- Fix character input handling and candidate window mouse events by @tokuhirom in https://github.com/akaza-im/mac-akaza/pull/7
- Let akaza-server stderr inherit parent's log file by @tokuhirom in https://github.com/akaza-im/mac-akaza/pull/8
- Add clause boundary resize with Shift+arrow keys by @tokuhirom in https://github.com/akaza-im/mac-akaza/pull/9
- Add CLAUDE.md with project overview and guidelines by @tokuhirom in https://github.com/akaza-im/mac-akaza/pull/10
- Add mise.toml for tool version management by @tokuhirom in https://github.com/akaza-im/mac-akaza/pull/11
- Add CLI test scripts for akaza-server by @tokuhirom in https://github.com/akaza-im/mac-akaza/pull/12
- Add learn RPC call on conversion commit by @tokuhirom in https://github.com/akaza-im/mac-akaza/pull/13
- Add paging support to candidate window by @tokuhirom in https://github.com/akaza-im/mac-akaza/pull/14
- Fix number keys not entering preedit in composing state by @tokuhirom in https://github.com/akaza-im/mac-akaza/pull/15
- Add settings UI with punctuation style and user dictionary by @tokuhirom in https://github.com/akaza-im/mac-akaza/pull/18
- Allow symbols to enter preedit by @tokuhirom in https://github.com/akaza-im/mac-akaza/pull/19
- use libakaza a5454ce by @tokuhirom in https://github.com/akaza-im/mac-akaza/pull/20
- Change romkan mapping format from YAML to JSON by @tokuhirom in https://github.com/akaza-im/mac-akaza/pull/21
- libakaza, that includes #455 https://github.com/akaza-im/akaza/commit/540c64f387f8f7cb348ccb5e85238af545c67cfb by @tokuhirom in https://github.com/akaza-im/mac-akaza/pull/22
- Fix control characters appearing in preedit by @tokuhirom in https://github.com/akaza-im/mac-akaza/pull/23
- Support Ctrl+H as backspace in composing state by @tokuhirom in https://github.com/akaza-im/mac-akaza/pull/24
- Fix arrow keys causing tofu characters in composing state by @tokuhirom in https://github.com/akaza-im/mac-akaza/pull/26
- Persist learned user data to disk by @tokuhirom in https://github.com/akaza-im/mac-akaza/pull/27
- Fix backspace behavior with input history by @tokuhirom in https://github.com/akaza-im/mac-akaza/pull/28
- Update libakaza to v2026.218.0 by @tokuhirom in https://github.com/akaza-im/mac-akaza/pull/29
- Update akaza-default-model to v2026.218.0 from akaza-im/akaza by @tokuhirom in https://github.com/akaza-im/mac-akaza/pull/30
- Fix preedit caret position by @tokuhirom in https://github.com/akaza-im/mac-akaza/pull/31
- Add k-best suggest candidates during composing by @tokuhirom in https://github.com/akaza-im/mac-akaza/pull/25
- Fix duplicate entries in k-best suggestion candidates by @tokuhirom in https://github.com/akaza-im/mac-akaza/pull/32
- Fix duplicate entries in conversion candidate window by @tokuhirom in https://github.com/akaza-im/mac-akaza/pull/33
- Fix arrow keys inserting tofu characters in suggesting state by @tokuhirom in https://github.com/akaza-im/mac-akaza/pull/34
- Fix Up/Down arrow key navigation in suggesting state by @tokuhirom in https://github.com/akaza-im/mac-akaza/pull/35
- Bump akaza library and model to v2026.220.0 by @tokuhirom in https://github.com/akaza-im/mac-akaza/pull/36
- Show model version info in preferences by @tokuhirom in https://github.com/akaza-im/mac-akaza/pull/37
- Fix Enter in suggesting state to commit original hiragana by @tokuhirom in https://github.com/akaza-im/mac-akaza/pull/38
- Fix backspace to delete romaji sequence as single character by @tokuhirom in https://github.com/akaza-im/mac-akaza/pull/39
- Download SKK-JISYO.L on first launch and load it as dictionary by @tokuhirom in https://github.com/akaza-im/mac-akaza/pull/41
- Add user dictionary management and misconversion investigation guide by @tokuhirom in https://github.com/akaza-im/mac-akaza/pull/42
- Add lookup_unigram and lookup_bigram JSON-RPC methods by @tokuhirom in https://github.com/akaza-im/mac-akaza/pull/40
- Update akaza to v2026.220.3 by @tokuhirom in https://github.com/akaza-im/mac-akaza/pull/43
- Update akaza to v2026.224.0 by @tokuhirom in https://github.com/akaza-im/mac-akaza/pull/44
- Update akaza to v2026.225.0 by @tokuhirom in https://github.com/akaza-im/mac-akaza/pull/45
- Update akaza to v2026.225.2 by @tokuhirom in https://github.com/akaza-im/mac-akaza/pull/46
- fix: install *.model.scores files for bigram/skip-bigram by @tokuhirom in https://github.com/akaza-im/mac-akaza/pull/47
- perf: make suggestMaxPaths configurable, default to 5 by @tokuhirom in https://github.com/akaza-im/mac-akaza/pull/48
- fix: 子音で終わる入力後のSpace+Enterで候補ウィンドウが消えない問題を修正 by @tokuhirom in https://github.com/akaza-im/mac-akaza/pull/49
- chore: setup tagpr for automated releases by @tokuhirom in https://github.com/akaza-im/mac-akaza/pull/50
- chore: update akaza to v2026.227.0 by @tokuhirom in https://github.com/akaza-im/mac-akaza/pull/51
- feat: add "she" and "sshe" romaji mappings by @gunyarakun in https://github.com/akaza-im/mac-akaza/pull/52
- chore: update akaza to v2026.303.0 by @tokuhirom in https://github.com/akaza-im/mac-akaza/pull/54
- fix: address code review issues across Swift and Rust components by @tokuhirom in https://github.com/akaza-im/mac-akaza/pull/55
- feat: treat uppercase ASCII as direct input mode by @tokuhirom in https://github.com/akaza-im/mac-akaza/pull/56
- fix: suppress suggest in direct input mode by @tokuhirom in https://github.com/akaza-im/mac-akaza/pull/58
- chore: add release workflow and universal binary build support by @tokuhirom in https://github.com/akaza-im/mac-akaza/pull/59
