"""Guard the release separation without requiring a YAML dependency."""
from fnmatch import fnmatchcase
from pathlib import Path
import re
import unittest

WORKFLOWS = Path(__file__).resolve().parents[1] / ".github/workflows"


def tag_patterns(workflow):
    tags = re.search(r"(?m)^    tags:\n((?:      - .+\n)+)", workflow)
    if tags is None:
        raise AssertionError("Expected an explicit tag-only release trigger")
    return [line.strip()[2:].strip("'\"") for line in tags[1].splitlines()]


class ReleasePlatformTests(unittest.TestCase):
    def test_tags_are_disjoint(self):
        mac = tag_patterns((WORKFLOWS / "release.yml").read_text())
        windows = tag_patterns((WORKFLOWS / "release-windows.yml").read_text())
        for tag, mac_expected, windows_expected in (
            ("v1.0.7", True, False),
            ("windows-v1.0.7", False, True),
            ("main", False, False),
        ):
            with self.subTest(tag=tag):
                self.assertEqual(any(fnmatchcase(tag, p) for p in mac), mac_expected)
                self.assertEqual(any(fnmatchcase(tag, p) for p in windows), windows_expected)

    def test_jobs_stay_platform_specific(self):
        for name, platform in (("release.yml", "macos"), ("release-windows.yml", "windows")):
            source = (WORKFLOWS / name).read_text().split("\njobs:\n", 1)[1]
            self.assertEqual(set(re.findall(r"(?m)^  ([\w-]+):$", source)), {platform, "release"})
            self.assertIn(f"name: {platform}-release", source)

    def test_windows_preserves_existing_latest_release(self):
        source = (WORKFLOWS / "release-windows.yml").read_text()
        self.assertIn("          make_latest: false\n", source)


if __name__ == "__main__":
    unittest.main()
