<div align="center">

<p>
  <a href="README.md">English</a> &nbsp;·&nbsp;
  <a href="README.zh-CN.md">简体中文</a> &nbsp;·&nbsp;
  <strong>日本語</strong>
</p>

<img src="docs/assets/social-preview.png" alt="BarClearer — Liquid Glass 対応・画面収録権限不要のネイティブ macOS 27 メニューバー管理アプリ" width="840" />

<h1>BarClearer</h1>

<p>
  <strong>プライバシー重視のミニマルなネイティブ macOS 27+ メニューバー管理ツール。</strong><br />
  システム標準の可視性アサーションによるミリ秒単位のチラつきゼロ収納、120Hz Liquid Glass 設定ポップオーバー、そして<strong>画面収録権限は一切不要</strong>。
</p>

<p>
  <a href="https://github.com/Longwind1984/BarClearer/releases/latest">
    <img src="https://img.shields.io/github/v/release/Longwind1984/BarClearer?style=flat-square&color=38BDF8&label=Release" alt="最新リリース" />
  </a>
  <img src="https://img.shields.io/badge/macOS-27%2B-0B0D12?style=flat-square&logo=apple&logoColor=E8F3FF" alt="macOS 27+" />
  <img src="https://img.shields.io/badge/Arch-Apple%20Silicon-0B0D12?style=flat-square" alt="Apple Silicon" />
  <img src="https://img.shields.io/badge/Swift-6.2%2B-1E232B?style=flat-square&logo=swift&logoColor=F05138" alt="Swift 6.2+" />
  <img src="https://img.shields.io/badge/画面収録権限-一切不要-10A16F?style=flat-square" alt="画面収録権限不要" />
  <a href="LICENSE">
    <img src="https://img.shields.io/badge/License-MIT-0B0D12?style=flat-square" alt="MIT License" />
  </a>
</p>

<p>
  <a href="#インストール">インストール</a> &nbsp;·&nbsp;
  <a href="#barclearer-が選ばれる理由">比較</a> &nbsp;·&nbsp;
  <a href="#主な機能">主な機能</a> &nbsp;·&nbsp;
  <a href="#プライバシーと権限">プライバシー</a> &nbsp;·&nbsp;
  <a href="#よくある質問">FAQ</a>
</p>

</div>

---

## BarClearer が選ばれる理由

従来の macOS メニューバー管理ツール（Bartender、Ice、Hidden Bar など）は、幅広のスペーサーを挿入したり、**「画面収録（Screen Recording）」権限**でメニューバーのスクリーンショットを撮影して別バーに再描画する方式を採用しています。

**BarClearer は macOS 27+ のネイティブ機構を直接活用します。** `MenuBarClientCore` の可視性アサーションを通じて `MenuBarAgent` に常時表示する項目だけを伝えることで、その他のアイコンを **約 1〜10ms でネイティブに非表示化**し、展開・終了時にはすべての本物のアイコンを元の位置にそのまま復元します。

| 比較項目 | **BarClearer** | 従来の画面キャプチャ型ツール |
| :--- | :---: | :---: |
| **画面収録権限** | **一切不要** | 多くの場合必須 |
| **入力監視権限** | **一切不要** | 一部機能で必要 |
| **非表示の仕組み** | ネイティブ `MenuBarAgent` 可視性アサーション | スペーサー挿入・画像キャプチャ再描画 |
| **収納・復元挙動** | ~1〜10ms チラつきゼロ収納・本物を原位置復元 | ウィンドウ移動や合成バー描画 |
| **トリガー位置のズレ** | コントロールセンター左に固定・**0px 移動** | 展開時に横へズレやすい |
| **macOS 27 Liquid Glass** | ネイティブ `NSGlassEffectView` + 120Hz GPU スプリング | 従来のポップオーバー / 独自ブラー |
| **ノッチ & マルチディスプレイ** | ノッチ + 上下配置の外部ディスプレイ対応 | 縦積みディスプレイで座標ズレが発生しやすい |
| **macOS `<<` オーバーフロー保護** | 自動回避＆自動収納を一時停止 | オーバーフロー操作を誤検知しやすい |
| **サイズ・待機時 CPU** | **~1.4 MB · 待機 CPU 0.0%** | 常駐キャプチャによる負荷 |
| **ライセンス** | **無料・オープンソース（MIT）** | 有料またはクローズドソース |

---

## 主な機能

- **ネイティブ瞬間収納とリアルタイム反映**：システム項目（Wi-Fi、バッテリー、Bluetooth、サウンド、ディスプレイ、画面ミラーリング、キーボード輝度）とサードパーティアプリを個別に常時表示設定可能。
- **ロックアウト防止セーフティフロア**：時計・コントロールセンター・BarClearer 自身をブリッジ層で強制保護し、設定破損による操作不能を構造的に防止。
- **0px ジャンプ固定アンカー**：デフォルトでコントロールセンター直左に固定（`Preferred Position = 10.0`）され、展開・収納してもトリガーアイコンが一切動きません。「左端固定」「⌘ドラッグ自由配置」にも対応。
- **120Hz GPU Liquid Glass ポップオーバー**：macOS ネイティブ `NSGlassEffectView`（`.regular`、`cornerRadius: 18`）を WindowServer GPU `CASpringAnimation` で駆動。トリガーアイコン直下から滑らかに展開し、連打時の中断・逆再生もシームレス。
- **ノッチ & 上下配置マルチディスプレイ対応**：MacBook のノッチ左右領域と外部モニター（プライマリ上部に配置された負の Quartz Y 座標を含む）の両方で正確な余白クリック判定と 6pt アンカー配置を実現。
- **スマート一時停止付き自動収納**：`5秒 / 10秒 / 15秒 / 30秒 / 60秒 / 手動` を選択可能。メニューバー上にカーソルがある間、ドロップダウンや macOS `<<` オーバーフローを開いている間、または設定ポップオーバー表示中はカウントダウンを自動一時停止。
- **6 種類のミニマル単色テンプレートアイコン**：シェブロン、コンパクト、ドット、3点リーダー、ダッシュ、ダイヤの 6 種を用意。

<div align="center">
  <img src="docs/assets/icon-styles.svg" alt="BarClearer 6 種類のモノクロトリガーアイコン" width="760" />
</div>

- **ネストされた Helper プロセス解決**：Electron / Chromium / 各種メッセンジャーの Helper プロセスから最外層の `.app` バンドルを辿り、正しいアプリアイコンとアプリ名を表示。
- **スリープ復帰自己修復＆安全な終了復元**：スリープ復帰や `MenuBarAgent` 再起動時に収納状態を自動復元。終了・`SIGINT`・`SIGTERM`・`SIGHUP` 時は即座にアサーションを解放し全アイコンを復元します。

---

## プライバシーと権限

ネットワーク通信・テレメトリ・アナリティクスは一切行いません。

- **必要な権限（サードパーティ一覧・余白クリック用）**：
  - **アクセシビリティ（`AXIsProcessTrusted`）**：`MenuBarAgent` の AX ツリーから実行中のメニューバーアプリ一覧を取得し、メニュー／`<<` オーバーフロー展開状態と余白座標を判定するためにのみ使用します。未許可でもシステム項目の収納自体は動作します。
- **一切要求しない権限**：
  - **画面収録（Screen Recording）不要**
  - **フルディスクアクセス不要**
  - **入力監視（Input Monitoring）不要**（グローバルホットキーは Carbon `RegisterEventHotKey` を使用）

---

## 動作環境

- **macOS 27.0+**（macOS 27.2.1 Build `26B131` にて動作確認済み）
- **Apple Silicon（`arm64`）**
- ソースビルド時：**Swift 6.2+**（Apple Command Line Tools または Xcode、フル Xcode 不要）

---

## インストール

### 方法 1：ビルド済みリリースをダウンロード

1. [**最新リリース**](https://github.com/Longwind1984/BarClearer/releases/latest) から `BarClearer-1.0.1-arm64.zip` をダウンロードします。
2. 解凍して **`BarClearer.app`** を `/Applications/` へ移動します。
3. ad-hoc 署名版のため、初回起動前に隔離属性を解除して起動します：
   ```bash
   xattr -cr /Applications/BarClearer.app
   open /Applications/BarClearer.app
   ```

### 方法 2：ソースからビルド（推奨・約 10 秒）

キーチェーン内の有効な `Apple Development` またはローカルコード署名証明書を自動検出して再利用するため、再ビルド時にアクセシビリティ権限（TCC）がリセットされません：

```bash
git clone https://github.com/Longwind1984/BarClearer.git
cd BarClearer
./scripts/build-app.sh
open /Applications/BarClearer.app
```

---

## 操作方法

| 操作 | 動作 |
| :--- | :--- |
| トリガーアイコンを **左クリック** | 収納 / 展開を切り替え |
| トリガーアイコンを **右クリック / ⌥+クリック / ⌃+クリック** | Liquid Glass 設定ポップオーバーを開閉 |
| **メニューバーの余白をクリック** | 収納 / 展開を切り替え（アプリメニュー・ノッチ・`<<` を安全に除外） |
| **トリガーまたは余白でスクロール** | 収納 / 展開を切り替え（慣性スクロール誤爆防止付き） |
| **メニューバー外をクリック** | 展開中なら自動収納（メニューやオーバーフロー展開中は無効化） |
| **グローバルホットキー** *（任意・既定オフ）* | `⌃⌥B` / `⌃⌥Space` / `⌘⇧B` / `⌥B` / `⌥Space` で切り替え |

---

## テスト実行

```bash
./scripts/test.sh
```

---

## よくある質問

<details>
<summary><strong>一部のコントロールセンター項目が「展開時に表示」となり個別切り替えできないのはなぜですか？</strong></summary>

`MenuBarClientCore` の `MBSystemItemIdentifier` が個別指定をサポートしているのは 9 項目（`0...8`：バッテリー、Bluetooth、時計、ディスプレイ、キーボード輝度、サウンド、Wi-Fi、画面ミラーリング、コントロールセンター）です。集中モードや Spotlight などの追加モジュールは収納時に非表示となり、展開時に自動で元の位置へ復帰します。
</details>

<details>
<summary><strong>強制終了やクラッシュ時にアイコンが消えたままになりませんか？</strong></summary>

可視性アサーションは XPC 接続ライフサイクルに紐づいているため、通常終了・`SIGTERM`・`SIGKILL` のいずれでも `MenuBarAgent` が即座に制限を解除し、すべてのアイコンをネイティブに復元します。
</details>

---

## コントリビュート & ライセンス

Issue・Pull Request を歓迎します。詳細は [CONTRIBUTING.md](CONTRIBUTING.md) および [SECURITY.md](SECURITY.md) をご覧ください。

[MIT License](LICENSE) の下で公開されています。
