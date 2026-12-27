# LiseOS の実装

## 使用するもの

- **Cerune:** `kernel/main.ceru` をコンパイルし、x86-64 ELFオブジェクトを生成する。
- **ld.lld:** オブジェクトを `linker.ld` に従ってリンクし、`liseos.elf` を作る。
- **Limine:** ISOからELFを読み込み、64ビットカーネルの `main` へ処理を渡す。
- **QEMU:** x86-64環境を実行する。
- **GDB:** QEMU上で `main` に到達したか調べる。

## ファイル

| ファイル | 内容 |
| --- | --- |
| `kernel/main.ceru` | カーネルの入口。現状は無限ループのみ |
| `tools/object-builder/` | ホストPC上で動くRust製ツール。CeruneのObject生成APIを呼ぶ |
| `linker.ld` | ELFの配置、エントリアドレス、Limine用のデータを指定する |
| `limine.conf` | Limineが読み込むカーネルファイル名を指定する |
| `scripts/build.sh` | ELFオブジェクト生成、リンク、検査 |
| `scripts/iso.sh` | Limine v11.4.1を取得してISOを生成 |
| `scripts/smoke-qemu.sh` | QEMUとGDBで `main` 到達を確認 |

## Ceruneの現状

ソース検査と ELF64 オブジェクト生成には [Cerune v0.12.0](https://github.com/Cerune-Lang/Cerune/releases/tag/v0.12.0) を使います。生成ツールは [Cargo.toml](../../tools/object-builder/Cargo.toml) に固定したコミット `1cd4dd3a` の `compile_to_native_object` を呼びます。現在の無限ループをこの API でコンパイルすると、オブジェクト内ですべての参照先が決まります。同じ版の通常の `emit-obj` は診断のために `fprintf` や `stderr` などを参照します。起動直後のカーネルで利用できるのはリンク時に用意したコードとデータです。ホスト OS の機能が必要なコードは、リンク前に参照先を表示して止めます。

## カーネルの先頭を確認する

1. [linker.ld](../../linker.ld) の `ENTRY(main)` が、起動時に実行する関数を指定します。
2. [audit_elf.py](../../scripts/audit_elf.py) が ELF の開始アドレスと `main` の値を照合します。そのアドレスに、実行可能な領域のファイルから読み込むバイトが必要です。メモリ上でゼロに初期化する部分だけがあれば、ここで止まります。
3. [test_audit_elf.py](../../scripts/test_audit_elf.py) はビルドした ELF のコピーで、開始位置が 1 バイトずれた場合や、命令が読み込まれない場合を検査します。
4. 起動試験では ISO から取り出した ELF を再検査し、QEMU が実際に `main` に到達したことを GDB で確認します。

## 実験の範囲

カーネルでは Cerune で書いたコードを実行します。Rust、Python、Bash、リンカはホスト側の開発に使います。実行環境は x86-64 の QEMU です。

現在の `print` はホスト OS の出力機能を使います。カーネルからシリアル出力を行うため、[Cerune #244](https://github.com/Cerune-Lang/Cerune/issues/244) で機器への入出力を検討しています。

起動試験の結果は [GitHub Actions](https://github.com/Cerune-Lang/LiseOS/actions) を、ISO からカーネルを呼び出す手順は [Limine の説明](../boot/limine.md) を参照してください。
