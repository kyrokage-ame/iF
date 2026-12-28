[English](README.md) | 日本語

# iF v0.1a1

iFは、Zigだけでゼロから作っているブラウザエンジンです。illcaとFinの2つでできています。

既存のブラウザエンジンや外部ライブラリは使っていません。HTML、CSS、JavaScript、描画、通信など、必要なものは全部自分で実装しています。

これはalpha1です。完成品ではありません。普段使いできる段階でもありません。

## 今の状態

実サイト100件と機能サイト100件でテストしています。合格条件は、5秒以内に開けて、メモリが150MB以内で、本文が実際に見えることです。

- 実サイト: 合格1/100（Hacker News）
- 機能サイト: 合格77/100
- 静的サイト30件: 合格5/30
- WPT: 24.49%
- test262（抽出）: 93.35%

いけるのは、本文が素のHTMLで上から流れるサイトです。ブログ一覧、検索結果、政府やOS公式の軽いページなどです。

いけないのは、画像が多いサイト、表や長い文書、現代的なCSSフレームワークの公式サイト、YouTubeやGoogleのような重いサイトです。見た目が崩れるサイトも多いです。速度もメモリもまだ重いです。

## iFCMの起動

Zig 0.17.1が必要です。以下は全部、リポジトリのルートにいる前提です。iFCMのバイナリは配布していないので、Zigソースからその場で起動します。

使い方を見る:

```sh
zig run -lc iF/ifcm.zig -- help
```

ゲームの選択画面みたいな画面を出す:

```sh
zig run -lc iF/ifcm.zig -- gui
```

iFCMは、部品を選んで組み合わせてコアを作るためのツールです。

## ビルド

ビルドもiFCM経由でやります。

```sh
zig run -lc -j1 iF/ifcm.zig -- build --all --os linux --arch x86_64 --src src/zig --jobs 1 --out iFTester
```

## 構成

- `iF/illca/` と `iF/Fin/` がコアです。それぞれ単体でもビルドできます。
- `iF/` の中に、全体のビルド、つなぎ、検証用ミニブラウザiFTester、iFCM、template.zigがあります。
- フォルダ単位でもファイル単位でも部品を付け外しできます。

## テスト方法

サイトテストは固定のサイト一覧でやります。URLを入れ替えないで
ください。同じサイトを同じ条件で測って初めて比べられます。

- `tests/sites/test-sites.yml` が固定一覧です（実サイト100件、
  機能サイト100件、外部機能サイト25件）。
- `tests/sites/real-sites.txt`、`function-sites.txt`、
  `function-external-sites.txt` は同じURLを1行に1つずつ書いた
  ものです。
- 合格は、5秒以内に開けて、メモリが150MB以内で、本文が実際に
  見える場合だけです。欠けているもの・未確認のものは不合格です。

サイトを開かずに設定だけ確認する:

```sh
python3 tests/sites/run_sites.py --check --bin ./iFTester
```

100+100のサイトテストを実行する（長くかかります）。他の重い
作業と並行せず直列で回してください。並行すると時間が意味を
持ちません。結果・ログ・スクリーンショットは `out/` に入り、
シートが `out/sheet-real.png` と `out/sheet-func.png` に出ます。
シートは自分の目で見てください。本文が見えていないのに合格に
なっていたら誤合格です。

```sh
python3 tests/sites/run_sites.py all --bin ./iFTester --out-dir out
```

既存の結果からシートだけ作り直す（Pillowが必要です）:

```sh
python3 tests/sites/make_sheet.py --from-dir out
```

test262とWPTは、固定した取得済みサブセットを取得して、その中の
全テストを実行します。取得するデータはサブセットで、test262/WPT
全体ではありません。そのように報告してください。これも長く
かかるので直列で回してください。

```sh
python3 tests/compat/fetch_and_run_all.py --bin ./iFTester
python3 tests/compat/fetch_and_run_all.py --fetch-only
python3 tests/compat/fetch_and_run_all.py --check
```

`--sample N` はN件だけの動作確認用です。抽出実行はスコアでは
ありません。

## 今後直さないといけないこと

- 実サイトがほぼ開けない。合格は1/100だけです。
- 速度が遅い。実サイトの中央値は9.43秒です。Chromeで開く時間より速くするのが目標です。
- メモリが重い。実サイトの中央値は197.7MBで、YouTubeは991.2MB使います。
- 見た目が崩れるサイトが多いです。画像が多いサイト、表、長い文書が特にだめです。
- 外部機能サイトが0/22です。
- クラッシュが残っています。Google Mapsで間欠的に落ち、ぐるなび、アニメイト、PlayStationで異常終了します。
- WPTが24.49%、test262が93.35%で、まだ互換性が足りません。
- Chrome実物との比較がまだです。
- Tor、FTP、PDFの実回路確認がまだです。
- Linux aarch64の実行確認とAppImageがまだです。
- iFCMの並列ビルド、キャッシュ、任意の部品組み合わせがまだ証明できていません。
- template.zigの各言語連携が、実際に呼んで結果が返る所までまだ検証できていません。

## ライセンス

MITです。好きに使ってください。
