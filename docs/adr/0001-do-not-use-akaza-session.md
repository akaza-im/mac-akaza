# 0001. akaza-session を使わず、入力状態の管理は Swift に置く

- Status: Accepted
- Date: 2026-12-24
- Related: akaza-im/akaza の [ADR 0013](https://github.com/akaza-im/akaza/blob/main/docs/adr/0013-extract-session-crate.md)、[ADR 0014](https://github.com/akaza-im/akaza/blob/main/docs/adr/0014-fcitx5-addon.md)、#82、#130

## Context

キー入力から未確定文字列・候補・確定文字列を決める処理は、akaza 本体で `akaza-session` crate に切り出され、IBus 版と fcitx5 版が使っている。mac-akaza は同じ役割の処理を Swift で持っているので、機能を足すたびに二重に実装することになる。直前に確定した語を変換に使う機能（#130）がその例である。そこで、mac-akaza も `akaza-session` に移すかを検討した。

macOS では、IME のプロセスがクラッシュするとログアウトするまで復帰できない。そのため、次の 2 つを前提にする。

- 変換エンジンは、IME とは別のプロセス (akaza-server) で動かす。
- IME のプロセスには Rust のコードを入れない。

## Decision

`akaza-session` は使わない。入力状態の管理は Swift に置き、akaza-server には変換と学習だけを非同期で依頼する今の構成を続ける。

## Alternatives

### `akaza-session` を IME のプロセスに置き、変換だけを akaza-server に依頼する

IME のプロセスに Rust と C API が入るので、採用しない。panic は C API の境界で止められるが、メモリ不足などによる異常終了は止められず、起きると IME ごと落ちる。

動作の面では成り立つ。実際の akaza-server とパイプでつないだ試作の結果は次のとおり（Linux x86_64、v2026.1223.0 のモデル、学習データと SKK-JISYO.L なし。Swift とのつなぎ込みと Mac 実機は未確認）。

| | 変換結果を 50 ミリ秒まで待つ | 待たない |
|---|---|---|
| 1 キーの処理時間（中央値 / 最大） | 2.0 / 10.4 ミリ秒 | 0.18 / 0.6 ミリ秒 |
| akaza-server の停止中の、1 キーの最大 | 50.3 ミリ秒（2 回目からは待たない） | 0.2 ミリ秒 |
| 停止中や強制終了後の、ひらがなの入力と確定 | できる | できる |

- 今の `Session` は変換の結果を待つ。待たない形にする変更は、試作では 60 行弱だった。
- でたらめなキーを約 295 万回入力しても、`Session` は panic しなかった。

### `akaza-session` を akaza-server に置く

IME に Rust は入らない。しかし、IMKit の `handle(_:client:)` は、キーを処理したかどうかを戻り値ですぐに返す必要があるので、1 キーごとに akaza-server の応答を待つことになる。akaza-server が固まるとキー入力も止まり、落ちると入力中の内容が失われる。起動中や再起動中は、ひらがなの入力もできない。

応答を待たずに返すには、キーを処理するかどうかを Swift で判断する必要があり、入力状態の管理が Swift にも残る。

この形は試作していない。

## Consequences

- akaza-server が落ちたり固まったりしても、ひらがなの入力と確定は続けられる。
- 入力状態に関わる機能は、`akaza-session` と Swift の両方に実装する必要がある。動きの違いも残る。
- 変換結果そのものに関わる処理は、なるべく libakaza に置いて重複を減らす。
- IME のプロセスに Rust を入れてよいことになれば、見直せる。その場合は、`Session` を結果を待たない形に変えたうえで、次の mac-akaza の動きを `akaza-session` に追加する必要がある（2026-12-24 時点）。
  - 変換中の 0 キーによる別表記の選択と、1〜9 キーによる即確定
  - 文の途中の大文字から始まる直接入力
  - 文節ごとの下線
  - 同じ表記の候補をまとめる表示
