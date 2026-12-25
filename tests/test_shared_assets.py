"""Validate the assets bundled into both native apps; no third-party packages."""
import json
from pathlib import Path
import struct
import unittest

ROOT = Path(__file__).resolve().parents[1]


class SharedAssetsTests(unittest.TestCase):
    def test_quotes(self):
        quotes = json.loads((ROOT / "shared/quotes.json").read_text(encoding="utf-8"))
        self.assertEqual(set(quotes), {"english", "hindi", "nepali"})
        for language, entries in quotes.items():
            with self.subTest(language=language):
                self.assertTrue(entries)
                self.assertTrue(all(isinstance(q, str) and q.strip() for q in entries))

    def test_complete_sprite_sequences(self):
        for character, count in (("cat", 9), ("frog", 6), ("fox", 20)):
            for direction in ("left", "right"):
                for frame in range(count):
                    name = f"{character}_{direction}_{frame:02d}.png"
                    with self.subTest(sprite=name):
                        data = (ROOT / "shared/Sprites" / name).read_bytes()
                        self.assertEqual(data[:8], b"\x89PNG\r\n\x1a\n")
                        width, height = struct.unpack(">II", data[16:24])
                        self.assertGreater(width, 0)
                        self.assertGreater(height, 0)


if __name__ == "__main__":
    unittest.main()
