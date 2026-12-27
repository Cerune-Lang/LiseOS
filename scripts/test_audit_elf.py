"""Exercise the entry checks on the ELF produced by scripts/build.sh."""
import os
import struct
import unittest
from pathlib import Path

from audit_elf import ET_EXEC, PF_X, PT_LOAD, check

ROOT = Path(__file__).resolve().parents[1]


class KernelEntry(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        path = Path(os.environ.get("BUILD_DIR", ROOT / "build")) / "liseos.elf"
        cls.kernel = path.read_bytes()
        cls.entry = check(cls.kernel, ET_EXEC)
        phoff = struct.unpack_from("<Q", cls.kernel, 32)[0]
        stride, count = struct.unpack_from("<HH", cls.kernel, 54)
        for i in range(count):
            off = phoff + i * stride
            kind, flags, _, addr, _, size = struct.unpack_from("<IIQQQQ", cls.kernel, off)
            if kind == PT_LOAD and flags & PF_X and addr <= cls.entry < addr + size:
                cls.segment = off
                cls.addr = addr
                return
        raise AssertionError("build output has no code at the entry point")

    def test_another_address_in_text_is_not_main(self):
        data = bytearray(self.kernel)
        struct.pack_into("<Q", data, 24, self.entry + 1)
        with self.assertRaisesRegex(ValueError, "does not match main"):
            check(data, ET_EXEC)

    def test_zero_fill_is_not_code(self):
        data = bytearray(self.kernel)
        # End the file-backed part just before main, keeping p_memsz unchanged.
        struct.pack_into("<Q", data, self.segment + 32, self.entry - self.addr)
        with self.assertRaisesRegex(ValueError, "file-backed executable"):
            check(data, ET_EXEC)

    def test_main_needs_execute_permission(self):
        data = bytearray(self.kernel)
        flags = struct.unpack_from("<I", data, self.segment + 4)[0]
        struct.pack_into("<I", data, self.segment + 4, flags & ~PF_X)
        with self.assertRaisesRegex(ValueError, "file-backed executable"):
            check(data, ET_EXEC)

    def test_segment_past_end_of_file(self):
        data = bytearray(self.kernel)
        struct.pack_into("<Q", data, self.segment + 8, len(data))
        with self.assertRaisesRegex(ValueError, "invalid load segment"):
            check(data, ET_EXEC)

    def test_unmapped_code_is_rejected(self):
        data = bytearray(self.kernel)
        struct.pack_into("<Q", data, self.segment + 40, self.entry - self.addr)
        with self.assertRaisesRegex(ValueError, "invalid load segment"):
            check(data, ET_EXEC)


if __name__ == "__main__":
    unittest.main()
