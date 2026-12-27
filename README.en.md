# LiseOS

[日本語](README.md) | English

LiseOS (pronounced *Lee-sa OS*) is an experimental operating system with a kernel written in [Cerune](https://github.com/Cerune-Lang/Cerune). It targets x86-64 under QEMU and uses [Limine](https://github.com/Limine-Bootloader/Limine) to boot.

A minimal Cerune kernel and build/boot test tools are available. Serial output and memory management are not implemented yet.

[![CI](https://github.com/Cerune-Lang/LiseOS/actions/workflows/bootstrap.yml/badge.svg)](https://github.com/Cerune-Lang/LiseOS/actions/workflows/bootstrap.yml)
[![License: MIT OR Apache-2.0](https://img.shields.io/badge/license-MIT%20OR%20Apache--2.0-blue)](#license)

## Build and run

On Linux or WSL2, install Rust, Python 3, LLVM lld, Git, Make, xorriso, QEMU, and GDB.

```sh
git clone https://github.com/Cerune-Lang/LiseOS.git
cd LiseOS
bash scripts/iso.sh
bash scripts/smoke-qemu.sh --report
```

`iso.sh` builds an ELF kernel from Cerune and packages a bootable ISO. `smoke-qemu.sh` checks whether QEMU reaches the kernel's `main` using GDB.

Use `cerune project check --manifest Cerune.toml --allow-read . --sources` with Cerune v0.12.0 to check the [registered kernel](Cerune.toml). The builder uses the matching v0.12.0 compiler library. Before boot, the ELF check verifies that the entry address matches `main` and points to bytes in an executable load segment.

The smoke test compares the ELF inside the ISO with the build output. With `--report`, it creates `build/liseos.entry.json` after GDB confirms a stop at `main`. The file contains the machine, entry point, result and SHA-256 of the ELF and ISO. Move the previous report before repeating the test. CI offers the single file as `liseos-entry`.

The guest runs without a virtual NIC. [GDB](https://www.qemu.org/docs/master/system/gdb.html#security-considerations) connects through a Unix socket in a private directory for this run. Use reviewed kernels here. Isolation of arbitrary programs remains future work.

Check results in [GitHub Actions](https://github.com/Cerune-Lang/LiseOS/actions).

## Source and documentation

- [kernel/main.ceru](kernel/main.ceru) — kernel source
- [Implementation notes](docs/design/implementation.md) — tools and files (Japanese)
- [Limine bootloader](docs/boot/limine.md) — boot process (Japanese)

## Repository layout

| Path | Purpose |
| --- | --- |
| `kernel/` | Kernel implementation written in Cerune |
| `tools/object-builder/` | Host-side Rust tool to generate ELF objects from Cerune |
| `scripts/` | Build, ELF audit, ISO packaging, and QEMU smoke checks |
| `docs/` | Implementation design and Limine boot notes |
| `licenses/limine/` | Bundled Limine license and third-party notices |

## Development checks

```sh
python3 scripts/check-source.py
cargo test --manifest-path tools/object-builder/Cargo.toml
bash scripts/build.sh
python3 -B scripts/test_audit_elf.py
bash scripts/iso.sh
bash scripts/smoke-qemu.sh
```

The [CI workflow](.github/workflows/bootstrap.yml) runs these checks too. The boot smoke check only verifies that QEMU reaches the Cerune `main` entry point; it does not establish that display output, memory management, or other OS functionality works.

## Related repositories

[Cerune](https://github.com/Cerune-Lang/Cerune) · [Sashimi](https://github.com/Cerune-Lang/Sashimi) · [Cisa](https://github.com/Cerune-Lang/Cisa)

## License

LiseOS is dual-licensed under either of:

- [MIT License](LICENSE-MIT)
- [Apache License 2.0](LICENSE-APACHE)

at your option.
