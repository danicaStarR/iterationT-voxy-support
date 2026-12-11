"""Offline boat entity mapping regression; not an in-game test."""

import pathlib
import re
import unittest


ROOT = pathlib.Path(__file__).resolve().parents[1]


class BoatMappingTests(unittest.TestCase):
    def test_legacy_and_modern_boats_keep_the_non_emissive_id(self):
        text = (ROOT / "shaders/entity.properties").read_text()
        text = text.replace("\\\n", " ")
        mappings = {}
        for line in text.splitlines():
            match = re.match(r"entity\.(\d+)\s*=\s*(.*)", line)
            if match:
                for entity in match[2].split():
                    self.assertNotIn(entity, mappings, entity)
                    mappings[entity] = int(match[1])
        expected = {"boat", "chest_boat", "biomesoplenty:boat"}
        for wood in ("oak", "spruce", "birch", "jungle", "acacia", "dark_oak",
                     "mangrove", "cherry", "pale_oak"):
            expected.update((f"{wood}_boat", f"{wood}_chest_boat"))
        expected.update(("bamboo_raft", "bamboo_chest_raft"))
        self.assertEqual({name for name, value in mappings.items() if value == 41}, expected)
        self.assertEqual(mappings["end_crystal"], 200)
        self.assertEqual(mappings["lightning_bolt"], 7000)
        self.assertEqual(mappings["player"], 7003)


if __name__ == "__main__":
    unittest.main()
