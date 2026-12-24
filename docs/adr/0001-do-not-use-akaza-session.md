# 0001. akaza-session を使わず、入力状態の管理は Swift に置く

- Status: Accepted
- Date: 2026-12-24
- Related: akaza-im/akaza の [ADR 0013](https://github.com/akaza-im/akaza/blob/main/docs/adr/0013-extract-session-crate.md)、[ADR 0014](https://github.com/akaza-im/akaza/blob/main/docs/adr/0014-fcitx5-addon.md)、#82、#130

## Context

キー入力から未確定文字列・候補・確定文字列を決める処理は、akaza 本体で `akaza-session` crate に切り出され、IBus 版と fcitx5 版が使っている。mac-akaza は同じ役割の処理を Swift で持っているので、機能を足すたびに二重に実装することになる。直前に確定した語を変換に使う機能（#130）がその例である。そこで、mac-akaza も `akaza-session` に移すかを検討した。

macOS では、IME のプロセスがクラッシュするとログアウトするまで復帰できない。そのため、次の 2 つを前提にする。

- 変換エンジンは、IME とは別のプロセス (akaza-server) で動かす。akaza-server が落ちても IME は動き続け、akaza-server だけを再起動できる。
- IME のメインスレッドを、akaza-server の応答待ちで止めない。以前は最大 1 秒止まることがあり、#82 で非同期にした。

一方、`akaza-session` の `Session` は変換エンジンを直接持ち、キー入力の処理の中で変換を呼んで結果を待つ。IMKit の `handle(_:client:)` も、キーを処理したかどうかを戻り値ですぐに返す必要がある。

## Decision

`akaza-session` は使わない。入力状態の管理は Swift に置き、akaza-server には変換と学習だけを非同期で依頼する今の構成を続ける。

## Alternatives

- **`Session` と変換エンジンを IME のプロセスに入れる**: fcitx5 版と同じ構成で、最も単純。しかし、panic は境界で止められても、メモリ不足や不正なメモリアクセスは止められず、起きると IME ごと落ちる。前提に反する。
- **`Session` を akaza-server に置く**: IME はキーを送り、結果を表示するだけになる。しかし、キーを処理したかどうかを返すために、1 キーごとに応答を待つことになる。akaza-server の起動中や再起動中は、ひらがなの入力もできない。落ちると入力中の内容も失われる。
- **`Session` だけを IME のプロセスに入れ、変換は akaza-server に依頼する**: エンジンは分離できる。しかし、`Session` が結果を待つので、akaza-server が固まると時間切れになるまでキー入力が止まる。Rust と C API を IME のプロセスに加えることにもなり、落ちる原因になりうるコードが増える。
- **`Session` を非同期の変換に対応させてから使う**: 前提は満たせるが、`akaza-session` の作りを大きく変えることになり、IBus 版と fcitx5 版にも影響する。今の重複を減らすためだけには見合わない。

## Consequences

- akaza-server が落ちたり固まったりしても、ひらがなの入力と確定は続けられる。
- 入力状態に関わる機能は、`akaza-session` と Swift の両方に実装する必要がある。動きの違いも残る。
- 変換結果そのものに関わる処理は、なるべく libakaza に置いて重複を減らす。
- 変換の速度は、使わない理由ではない。v2026.1223.0 のモデルで 10 文を 1 キーずつ `Session` に入力したとき、1 キーの処理は中央値が約 1 ミリ秒、最大 5.7 ミリ秒だった（Linux x86_64、学習データと SKK-JISYO.L なし。Mac では未計測）。
- `Session` が変換の結果を待たずにキー入力を処理できるようになったら、見直す。その場合も、次の mac-akaza の動きは `akaza-session` にないので、追加が必要になる（2026-12-24 時点）。
  - 変換中の 0 キーによる別表記の選択と、1〜9 キーによる即確定
  - 文の途中の大文字から始まる直接入力
  - 文節ごとの下線
  - 同じ表記の候補をまとめる表示
